"""Measure Claude Code usage from the local session transcripts, before and after a rule change.

Reads the transcripts under ~/.claude/projects (main sessions and their subagents), never the
network, and prints one table of numbers per period: usage units, model mix, main-thread context,
delegation, parallelism, and usage-limit messages. The usage-review skill reads that table.

A "unit" is a token weighted by what it costs inside one model: input 1, cache write 1.25 (5 min)
or 2 (1 h), cache read 0.1, output 5. Units are not weighted across models, so the report also
splits them by model family.

Periods: "before" runs from --from to --cut and "after" from --cut to now. Calls made after the
cut in a session that started before it are counted apart as "carryover", because that session
loaded the old rules. Without a cut there is one period, "all".

Sessions that a tool started (entrypoint "sdk..." and at most one prompt: an SDK client or a
headless run, such as a memory plugin's observer) count by their units only. The session, context and behaviour rows
describe the sessions a person drives.

History lives in ~/.qingyi/usage-review/history.jsonl: one line per recorded rule change, per
recorded review and per recorded release check. A release check never counts as a change: --cut auto
ignores it. On a first run there is no history, and --cut auto reports one period.

The report ends with a "release check" block: the last recorded check, the model IDs seen on calls
in the scanned window, the IDs that appeared after that check and were not known then, and whether a
new check is due (no check yet, an unknown model, or RELEASE_CHECK_DAYS days since the last one).

Needs Python 3.11 or newer; no packages.

Usage:
  usage_report.py --cut auto                  compare around the last recorded change
  usage_report.py --cut 2026-12-03            compare around a date (local time)
  usage_report.py --days 14                   one period: the last 14 days
  usage_report.py --record-change "note" [--at WHEN]
  usage_report.py --cut auto --quiet --record-review "note"
  usage_report.py --days 7 --quiet --record-release-check "note" [--models "id1,id2"] [--at WHEN]
  usage_report.py --history
Options: --from WHEN, --days N (default 30), --match GLOB (project folder name, repeatable),
         --projects DIR, --json, --quiet (no report, for recording)
"""

import argparse
import collections
import datetime as dt
import fnmatch
import json
import os
import re
import sys
from pathlib import Path

HOME = Path.home() / ".qingyi" / "usage-review"
HISTORY = HOME / "history.jsonl"
RELEASE_CHECK_DAYS = 30

W_INPUT, W_WRITE_5M, W_WRITE_1H, W_READ, W_OUTPUT = 1.0, 1.25, 2.0, 0.1, 5.0
TOP_TIER = {"fable", "mythos", "opus"}
FAMILIES = ("fable", "mythos", "opus", "sonnet", "haiku")
BUCKETS = ((200_000, "<200k"), (400_000, "200-400k"), (500_000, "400-500k"))
IMAGE_EXT = (".png", ".jpg", ".jpeg", ".gif", ".webp")
LIMIT_RE = re.compile(
    r"hit your .{0,40}limit|usage limit|spend limit|rate limit|Credit balance is too low",
    re.IGNORECASE,
)
COMMIT_RE = re.compile(r"\bgit\b[^|;&\n]*\bcommit\b")
TYPE_ASSISTANT = ('"type":"assistant"', '"type": "assistant"')
TYPE_USER = ('"type":"user"', '"type": "user"')
TYPE_REQUEST = ('"type":"api-request', '"type": "api-request')


def to_utc(when):
    """Turn a local date or date-time (or one with an offset) into a UTC string."""
    moment = dt.datetime.fromisoformat(when)
    if moment.tzinfo is None:
        moment = moment.astimezone()
    return moment.astimezone(dt.UTC).strftime("%Y-%m-%dT%H:%M:%S")


def now_utc():
    return dt.datetime.now(dt.UTC).strftime("%Y-%m-%dT%H:%M:%S")


def load_history():
    if not HISTORY.exists():
        return []
    entries = []
    for line in HISTORY.read_text(encoding="utf-8").splitlines():
        try:
            entries.append(json.loads(line))
        except ValueError:
            pass
    return entries


def append_history(entry):
    HOME.mkdir(parents=True, exist_ok=True)
    with HISTORY.open("a", encoding="utf-8") as out:
        out.write(json.dumps(entry) + "\n")


def units(usage):
    writes = usage.get("cache_creation") or {}
    write_1h = writes.get("ephemeral_1h_input_tokens") or 0
    write_5m = writes.get("ephemeral_5m_input_tokens") or 0
    if not writes:
        write_5m = usage.get("cache_creation_input_tokens") or 0
    return (
        (usage.get("input_tokens") or 0) * W_INPUT
        + write_5m * W_WRITE_5M
        + write_1h * W_WRITE_1H
        + (usage.get("cache_read_input_tokens") or 0) * W_READ
        + (usage.get("output_tokens") or 0) * W_OUTPUT
    )


def context_size(usage):
    return (
        (usage.get("input_tokens") or 0)
        + (usage.get("cache_creation_input_tokens") or 0)
        + (usage.get("cache_read_input_tokens") or 0)
    )


def family(model):
    name = (model or "").lower()
    for known in FAMILIES:
        if known in name:
            return known
    return "other"


def bucket(size):
    for limit, label in BUCKETS:
        if size < limit:
            return label
    return ">500k"


def tool_kind(name):
    if name in ("Read", "Grep", "Glob", "LSP"):
        return "explore"
    if name in ("Bash", "PowerShell"):
        return "shell"
    if name in ("Edit", "Write", "NotebookEdit", "MultiEdit"):
        return "edit"
    if name in ("Agent", "Task"):
        return "agent"
    return "other"


def is_prompt(message):
    content = (message or {}).get("content")
    text = None
    if isinstance(content, str):
        text = content
    elif isinstance(content, list):
        for block in content:
            if isinstance(block, dict) and block.get("type") == "text":
                text = block.get("text") or ""
    if text is None:
        return False
    text = text.lstrip()
    return not text.startswith("<") and not text.startswith("This session is being continued")


def read_transcript(path, main):
    """Return the model calls, prompts, compactions and limit messages of one transcript."""
    calls, order, prompts, compactions, limits = {}, [], [], [], []
    entrypoint = None
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if any(mark in line for mark in TYPE_REQUEST):
                continue
            wanted = (
                any(mark in line for mark in TYPE_ASSISTANT)
                or (main and any(mark in line for mark in TYPE_USER))
                or "compact_boundary" in line
            )
            if not wanted:
                continue
            try:
                record = json.loads(line)
            except ValueError:
                continue
            kind = record.get("type")
            stamp = record.get("timestamp") or ""
            entrypoint = entrypoint or record.get("entrypoint")
            if kind == "system":
                if record.get("subtype") == "compact_boundary":
                    compactions.append(stamp)
            elif kind == "user":
                if main and not record.get("isMeta") and is_prompt(record.get("message")):
                    prompts.append(stamp)
            elif kind == "assistant":
                message = record.get("message") or {}
                content = message.get("content") or []
                if message.get("model") == "<synthetic>":
                    text = " ".join(b.get("text", "") for b in content if isinstance(b, dict))
                    if LIMIT_RE.search(text):
                        limits.append((stamp, re.sub(r"\d+", "N", text)[:48]))
                    continue
                call_id = message.get("id")
                if not call_id:
                    continue
                usage = message.get("usage") or {}
                call = calls.get(call_id)
                if call is None:
                    call = calls[call_id] = {
                        "ts": stamp,
                        "model": message.get("model") or "?",
                        "effort": str(record.get("effort") or "-"),
                        "usage": usage,
                        "tools": [],
                    }
                    order.append(call_id)
                elif (usage.get("output_tokens") or 0) >= (call["usage"].get("output_tokens") or 0):
                    call["usage"] = usage
                for block in content:
                    if isinstance(block, dict) and block.get("type") == "tool_use":
                        call["tools"].append((block.get("name") or "?", block.get("input") or {}))
    return {
        "calls": [calls[i] for i in order],
        "prompts": prompts,
        "compactions": compactions,
        "limits": limits,
        "automated": str(entrypoint or "").startswith("sdk") and len(prompts) <= 1,
    }


def load(path, main):
    """Read one transcript; a file that cannot be opened counts as empty."""
    try:
        return read_transcript(path, main)
    except OSError:
        return None


class Stats:
    def __init__(self):
        self.n = collections.Counter()
        self.main_family = collections.Counter()
        self.sub_family = collections.Counter()
        self.auto_family = collections.Counter()
        self.bucket = collections.Counter()
        self.call_kind = collections.Counter()
        self.launch = collections.Counter()
        self.agents = collections.Counter()
        self.agent_units = collections.Counter()
        self.sub_effort = collections.Counter()
        self.limit_text = collections.Counter()
        self.days = set()
        self.limit_days = set()
        self.peaks = []
        self.agent_seconds = 0.0
        self.wall_seconds = 0.0


def count_work(stats, tools):
    for name, args in tools:
        if name in ("Edit", "Write", "NotebookEdit", "MultiEdit"):
            stats.n["edits"] += 1
        elif name in ("Bash", "PowerShell") and COMMIT_RE.search(str(args.get("command") or "")):
            stats.n["commits"] += 1


class Report:
    def __init__(self, start, cut):
        self.start = start
        self.cut = cut
        self.stats = collections.defaultdict(Stats)
        self.models = {}

    def see_models(self, calls):
        """Remember each model ID of the calls in the window, with the time of its latest call."""
        for call in calls:
            model, moment = call["model"], call["ts"]
            if model in ("?", "<synthetic>") or not moment[:19]:
                continue
            if self.start and moment[:19] < self.start:
                continue
            if moment > self.models.get(model, ""):
                self.models[model] = moment

    def period(self, stamp, session_start):
        moment = stamp[:19]
        if not moment or (self.start and moment < self.start):
            return None
        if not self.cut:
            return "all"
        if moment < self.cut:
            return "before"
        return "after" if session_start[:19] >= self.cut else "carryover"

    def add_limits(self, transcript, session_start):
        for stamp, text in transcript["limits"]:
            name = self.period(stamp, session_start)
            if name:
                stats = self.stats[name]
                stats.n["limit_messages"] += 1
                stats.limit_days.add(stamp[:10])
                stats.limit_text[text] += 1

    def add_automated(self, calls, session_start):
        """Count a session that a tool started (an SDK or headless run) by its units only."""
        for call in calls:
            name = self.period(call["ts"], session_start)
            if not name:
                continue
            stats = self.stats[name]
            cost = units(call["usage"])
            stats.n["auto_units"] += cost
            stats.auto_family[family(call["model"])] += cost
            count_work(stats, call["tools"])
        name = self.period(session_start, session_start)
        if name:
            self.stats[name].n["auto_sessions"] += 1

    def add_main(self, transcript):
        calls = transcript["calls"]
        self.see_models(calls)
        session_start = calls[0]["ts"]
        if transcript["automated"]:
            self.add_automated(calls, session_start)
            return session_start
        reads = collections.Counter()
        peak = 0
        for call in calls:
            name = self.period(call["ts"], session_start)
            if not name:
                continue
            stats = self.stats[name]
            usage = call["usage"]
            cost = units(usage)
            size = context_size(usage)
            peak = max(peak, size)
            tools = call["tools"]
            stats.n["main_calls"] += 1
            stats.n["main_units"] += cost
            stats.n["context_sum"] += size
            stats.main_family[family(call["model"])] += cost
            stats.bucket[bucket(size)] += cost
            stats.days.add(call["ts"][:10])
            kinds = {tool_kind(tool) for tool, _ in tools}
            kind = "text" if not kinds else kinds.pop() if len(kinds) == 1 else "mixed"
            stats.call_kind[kind] += cost
            if len(tools) == 1:
                stats.n["one_tool"] += 1
            elif tools:
                stats.n["multi_tool"] += 1
            launched = [args for tool, args in tools if tool in ("Agent", "Task")]
            if len(launched) == 1:
                stats.n["launch_single"] += 1
            for args in launched:
                stats.n["launches"] += 1
                stats.n["model_given"] += "model" in args
                stats.n["effort_given"] += "effort" in args
                stats.n["background"] += bool(args.get("run_in_background"))
                key = (
                    str(args.get("subagent_type") or "general-purpose")[:24],
                    str(args.get("model") or "-"),
                    str(args.get("effort") or "-"),
                )
                stats.launch[key] += 1
            for tool, args in tools:
                if tool != "Read":
                    continue
                target = str(args.get("file_path") or "")
                reads[target] += 1
                if target.lower().endswith(IMAGE_EXT):
                    stats.n["image_reads"] += 1
                whole = not (args.get("limit") or args.get("offset"))
                stats.n["read_whole" if whole else "read_part"] += 1
            count_work(stats, tools)
        for stamp in transcript["prompts"]:
            name = self.period(stamp, session_start)
            if name:
                self.stats[name].n["prompts"] += 1
        for stamp in transcript["compactions"]:
            name = self.period(stamp, session_start)
            if name:
                self.stats[name].n["compactions"] += 1
        self.add_limits(transcript, session_start)
        name = self.period(session_start, session_start)
        if name:
            stats = self.stats[name]
            stats.n["sessions"] += 1
            stats.n["rereads"] += sum(times - 1 for times in reads.values() if times > 1)
            stats.peaks.append(peak)
        return session_start

    def add_agent(self, transcript, agent_type, parent_start):
        calls = transcript["calls"]
        self.see_models(calls)
        first = calls[0]["ts"]
        name = self.period(first, parent_start or first)
        self.add_limits(transcript, parent_start or first)
        if not name:
            return None
        stats = self.stats[name]
        by_family = collections.Counter()
        for call in calls:
            cost = units(call["usage"])
            kin = family(call["model"])
            by_family[kin] += cost
            stats.n["sub_calls"] += 1
            stats.n["sub_units"] += cost
            stats.sub_family[kin] += cost
            stats.sub_effort[(kin, call["effort"])] += cost
            stats.days.add(call["ts"][:10])
            count_work(stats, call["tools"])
        kin = by_family.most_common(1)[0][0]
        stats.n["agents"] += 1
        stats.n["top_tier_agents"] += kin in TOP_TIER
        stats.n["haiku_agents"] += kin == "haiku"
        stats.agents[(agent_type[:24], kin)] += 1
        stats.agent_units[(agent_type[:24], kin)] += sum(by_family.values())
        try:
            begin = dt.datetime.fromisoformat(first[:19])
            end = dt.datetime.fromisoformat(calls[-1]["ts"][:19])
        except ValueError:
            return None
        return (name, begin, end) if end > begin else None

    def add_overlap(self, intervals):
        """Add the summed and the merged run time of one session's subagents."""
        by_period = collections.defaultdict(list)
        for name, begin, end in intervals:
            by_period[name].append((begin, end))
        for name, spans in by_period.items():
            spans.sort()
            stats = self.stats[name]
            stats.agent_seconds += sum((end - begin).total_seconds() for begin, end in spans)
            begin, end = spans[0]
            for next_begin, next_end in spans[1:]:
                if next_begin > end:
                    stats.wall_seconds += (end - begin).total_seconds()
                    begin, end = next_begin, next_end
                else:
                    end = max(end, next_end)
            stats.wall_seconds += (end - begin).total_seconds()


def scan(projects, patterns, start, cut):
    report = Report(start, cut)
    skip_session = os.environ.get("CLAUDE_CODE_SESSION_ID") or ""
    oldest = 0.0
    if start:
        oldest = dt.datetime.fromisoformat(start).replace(tzinfo=dt.UTC).timestamp()
    for folder in sorted(projects.iterdir()):
        if not folder.is_dir() or not any(fnmatch.fnmatch(folder.name, p) for p in patterns):
            continue
        starts = {}
        for path in folder.glob("*.jsonl"):
            if path.stem == skip_session or path.stat().st_mtime < oldest:
                continue
            transcript = load(path, main=True)
            if transcript and transcript["calls"]:
                starts[path.stem] = report.add_main(transcript)
        for agents_dir in folder.glob("*/subagents"):
            session = agents_dir.parent.name
            if session == skip_session:
                continue
            intervals = []
            for path in agents_dir.rglob("*.jsonl"):
                if path.stat().st_mtime < oldest:
                    continue
                transcript = load(path, main=False)
                if not transcript or not transcript["calls"]:
                    continue
                agent_type = "?"
                try:
                    meta = json.loads(path.with_suffix(".meta.json").read_text(encoding="utf-8"))
                    agent_type = meta.get("agentType") or "?"
                except (OSError, ValueError):
                    pass
                interval = report.add_agent(transcript, agent_type, starts.get(session, ""))
                if interval:
                    intervals.append(interval)
            if intervals:
                report.add_overlap(intervals)
    return report


def div(top, bottom):
    return top / bottom if bottom else 0.0


def pct(part, whole):
    return 100.0 * part / whole if whole else 0.0


ROWS = (
    ("active days", "active_days", "{:.0f}"),
    ("sessions started", "sessions", "{:.0f}"),
    ("user prompts", "prompts", "{:.0f}"),
    ("units per day (M)", "units_per_day", "{:.1f}"),
    ("top-tier units per day (M)", "top_tier_units_per_day", "{:.1f}"),
    ("top-tier share of units %", "top_tier_share", "{:.0f}"),
    ("main-thread share of units %", "main_share", "{:.0f}"),
    ("automated sessions (SDK, headless)", "auto_sessions", "{:.0f}"),
    ("automated sessions share of units %", "auto_share", "{:.1f}"),
    ("edits per day", "edits_per_day", "{:.0f}"),
    ("commits per day", "commits_per_day", "{:.0f}"),
    ("units per edit (k)", "units_per_edit", "{:.0f}"),
    ("top-tier units per edit (k)", "top_tier_units_per_edit", "{:.0f}"),
    ("avg main context per call (k)", "avg_context", "{:.0f}"),
    ("main units above 400k context %", "over_400k", "{:.0f}"),
    ("session peak context, median (k)", "peak_median", "{:.0f}"),
    ("session peak context, max (k)", "peak_max", "{:.0f}"),
    ("sessions peaking above 450k", "sessions_over_450k", "{:.0f}"),
    ("compactions", "compactions", "{:.0f}"),
    ("main units on shell-only calls %", "main_shell", "{:.0f}"),
    ("main units on search/read calls %", "main_explore", "{:.0f}"),
    ("main messages with 2+ tools %", "multi_tool", "{:.0f}"),
    ("image reads in main per day", "image_reads_per_day", "{:.1f}"),
    ("repeat file reads per session", "rereads_per_session", "{:.1f}"),
    ("whole-file reads %", "whole_reads", "{:.0f}"),
    ("agent launches per day", "launches_per_day", "{:.1f}"),
    ("launches with model passed %", "model_given", "{:.0f}"),
    ("launches with effort passed %", "effort_given", "{:.0f}"),
    ("launches in background %", "background", "{:.0f}"),
    ("launches alone in their message %", "single_launch", "{:.0f}"),
    ("top-tier subagents per day", "top_tier_agents_per_day", "{:.1f}"),
    ("subagents on Haiku %", "haiku_agents", "{:.0f}"),
    ("agent-minutes / wall-minutes", "parallel_factor", "{:.2f}"),
    ("days with a usage-limit message", "limit_days", "{:.0f}"),
    ("usage-limit messages", "limit_messages", "{:.0f}"),
)


def headline(stats):
    n = stats.n
    days = len(stats.days)
    main, sub, auto = n["main_units"], n["sub_units"], n["auto_units"]
    total = main + sub + auto
    top = 0.0
    for by_family in (stats.main_family, stats.sub_family, stats.auto_family):
        top += sum(v for k, v in by_family.items() if k in TOP_TIER)
    peaks = sorted(stats.peaks)
    return {
        "active_days": days,
        "sessions": n["sessions"],
        "prompts": n["prompts"],
        "units_per_day": div(total / 1e6, days),
        "top_tier_units_per_day": div(top / 1e6, days),
        "top_tier_share": pct(top, total),
        "main_share": pct(main, total),
        "auto_share": pct(auto, total),
        "auto_sessions": n["auto_sessions"],
        "edits_per_day": div(n["edits"], days),
        "commits_per_day": div(n["commits"], days),
        "units_per_edit": div(total / 1e3, n["edits"]),
        "top_tier_units_per_edit": div(top / 1e3, n["edits"]),
        "avg_context": div(n["context_sum"] / 1e3, n["main_calls"]),
        "over_400k": pct(stats.bucket["400-500k"] + stats.bucket[">500k"], main),
        "peak_median": peaks[len(peaks) // 2] / 1e3 if peaks else 0.0,
        "peak_max": peaks[-1] / 1e3 if peaks else 0.0,
        "sessions_over_450k": sum(peak > 450_000 for peak in peaks),
        "compactions": n["compactions"],
        "main_shell": pct(stats.call_kind["shell"], main),
        "main_explore": pct(stats.call_kind["explore"], main),
        "multi_tool": pct(n["multi_tool"], n["one_tool"] + n["multi_tool"]),
        "image_reads_per_day": div(n["image_reads"], days),
        "rereads_per_session": div(n["rereads"], n["sessions"]),
        "whole_reads": pct(n["read_whole"], n["read_whole"] + n["read_part"]),
        "launches_per_day": div(n["launches"], days),
        "model_given": pct(n["model_given"], n["launches"]),
        "effort_given": pct(n["effort_given"], n["launches"]),
        "background": pct(n["background"], n["launches"]),
        "single_launch": pct(n["launch_single"], n["launches"]),
        "top_tier_agents_per_day": div(n["top_tier_agents"], days),
        "haiku_agents": pct(n["haiku_agents"], n["agents"]),
        "parallel_factor": div(stats.agent_seconds, stats.wall_seconds),
        "limit_days": len(stats.limit_days),
        "limit_messages": n["limit_messages"],
    }


def details(stats):
    def rounded(counter, top=8):
        return [[list(k) if isinstance(k, tuple) else k, round(v / 1e6, 1)] for k, v in counter.most_common(top)]

    return {
        "main_units_m_by_model": rounded(stats.main_family),
        "subagent_units_m_by_model": rounded(stats.sub_family),
        "automated_units_m_by_model": rounded(stats.auto_family),
        "subagent_units_m_by_model_effort": rounded(stats.sub_effort),
        "subagents_by_type_model": [
            [kind, kin, stats.agents[(kind, kin)], round(cost / 1e6, 1)]
            for (kind, kin), cost in stats.agent_units.most_common(12)
        ],
        "launches_by_type_model_effort": [[*key, count] for key, count in stats.launch.most_common(12)],
        "limit_messages": stats.limit_text.most_common(4),
    }


def release_check(report, history):
    """Compare the model IDs of the scan with the last recorded release check."""
    seen = report.models
    result = {
        "last_check": None,
        "days_since": None,
        "models_seen": sorted(seen),
        "unknown_models": [],
        "due": True,
        "reason": "no check recorded",
    }
    checks = [e for e in history if e.get("kind") == "release-check" and e.get("time")]
    if not checks:
        return result
    last = max(checks, key=lambda e: e["time"][:19])
    at = last["time"][:19]
    known = set(last.get("models") or [])
    unknown = sorted(m for m, stamp in seen.items() if stamp[:19] > at and m not in known)
    days = (dt.datetime.fromisoformat(now_utc()) - dt.datetime.fromisoformat(at)).days
    reason = ""
    if unknown:
        reason = "model not known at the last check: " + ", ".join(unknown)
    elif days >= RELEASE_CHECK_DAYS:
        reason = f"last check {days} days ago"
    result.update(
        last_check=last["time"], days_since=days, unknown_models=unknown, due=bool(reason), reason=reason
    )
    return result


def print_release_check(check):
    last = "never"
    if check["last_check"]:
        days = check["days_since"]
        last = f"{check['last_check'][:10]} ({days} day{'' if days == 1 else 's'} ago)"
    if not check["last_check"]:
        unknown = "-"
    else:
        unknown = ", ".join(check["unknown_models"]) or "none"
    rows = (
        ("last check", last),
        ("models in scan", ", ".join(check["models_seen"]) or "none"),
        ("not known", unknown),
        ("due", f"yes: {check['reason']}" if check["due"] else "no"),
    )
    print("\nrelease check")
    for label, value in rows:
        print(f"  {label:17}{value}")


def print_text(report, names, check):
    lines = {name: headline(report.stats[name]) for name in names}
    print(f"{'':36}" + "".join(f"{name:>12}" for name in names) + ("      change" if len(names) == 2 else ""))
    for label, key, fmt in ROWS:
        cells = "".join(f"{fmt.format(lines[name][key]):>12}" for name in names)
        change = ""
        if len(names) == 2:
            old, new = lines[names[0]][key], lines[names[1]][key]
            change = f"{(new - old) / old * 100:>+11.0f}%" if old else f"{'-':>12}"
        print(f"{label:36}{cells}{change}")
    carry = report.stats.get("carryover")
    if carry and carry.n["main_calls"]:
        carried = (carry.n["main_units"] + carry.n["sub_units"]) / 1e6
        print(f"\ncarryover (old sessions after the cut, not in 'after'): {carried:.1f} M units")
    for name in names:
        print(f"\n--- {name} ---")
        for title, value in details(report.stats[name]).items():
            print(f"{title}: {json.dumps(value)}")
    print_release_check(check)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--cut", help="local date or date-time of the change, or 'auto'")
    parser.add_argument("--from", dest="start", help="start of the 'before' period")
    parser.add_argument("--days", type=int, default=30, help="length of the first period")
    parser.add_argument("--match", action="append", help="project folder name pattern")
    parser.add_argument("--projects", default=str(Path.home() / ".claude" / "projects"))
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--quiet", action="store_true", help="print no report")
    parser.add_argument("--history", action="store_true", help="print the recorded history")
    parser.add_argument("--record-change", metavar="NOTE")
    parser.add_argument("--record-review", metavar="NOTE")
    parser.add_argument("--record-release-check", metavar="NOTE")
    parser.add_argument("--models", help="comma-separated model IDs known at a release check")
    parser.add_argument("--at", help="time of the recorded change or release check (default: now)")
    args = parser.parse_args()

    history = load_history()
    if args.history:
        for entry in history:
            numbers = entry.get("metrics", {}).get("after") or entry.get("metrics", {}).get("all")
            extra = ""
            if numbers:
                extra = (
                    f" | units/day {numbers['units_per_day']:.1f}M, top-tier "
                    f"{numbers['top_tier_units_per_day']:.1f}M, main {numbers['main_share']:.0f}%"
                )
            if entry.get("kind") == "release-check":
                extra = " | models: " + (", ".join(entry.get("models") or []) or "none")
            print(f"{entry['time']} {entry['kind']:6} {entry.get('note', '')}{extra}")
        if not history:
            print(f"no history yet ({HISTORY})")
        return 0
    if args.record_change:
        moment = to_utc(args.at) if args.at else now_utc()
        append_history({"time": moment + "Z", "kind": "change", "note": args.record_change})
        print(f"recorded change at {moment}Z")
        return 0

    cut = start = None
    if args.cut == "auto":
        changes = sorted(e["time"][:19] for e in history if e.get("kind") == "change")
        if changes:
            cut = changes[-1]
            if len(changes) > 1:
                start = changes[-2]
        else:
            print(f"first run: no recorded change, so one period of {args.days} days\n")
    elif args.cut:
        cut = to_utc(args.cut)
    if args.start:
        start = to_utc(args.start)
    if not start:
        anchor = dt.datetime.fromisoformat(cut) if cut else dt.datetime.fromisoformat(now_utc())
        start = (anchor - dt.timedelta(days=args.days)).strftime("%Y-%m-%dT%H:%M:%S")

    projects = Path(args.projects)
    if not projects.is_dir():
        print(f"no transcript folder: {projects}", file=sys.stderr)
        return 2
    report = scan(projects, args.match or ["*"], start, cut)
    names = ["before", "after"] if cut else ["all"]
    check = release_check(report, history)
    metrics = {name: headline(report.stats[name]) for name in names}
    if args.quiet:
        pass
    elif args.json:
        print(json.dumps({
            "from": start + "Z",
            "cut": cut + "Z" if cut else None,
            "metrics": metrics,
            "details": {name: details(report.stats[name]) for name in names},
            "release_check": check,
        }, indent=1))
    else:
        print(f"from {start}Z" + (f"  cut {cut}Z" if cut else "") + "  (times in UTC)\n")
        print_text(report, names, check)
    if args.record_review:
        append_history({
            "time": now_utc() + "Z",
            "kind": "review",
            "note": args.record_review,
            "from": start + "Z",
            "cut": cut + "Z" if cut else None,
            "metrics": metrics,
        })
        print("recorded review")
    if args.record_release_check:
        given = {m.strip() for m in (args.models or "").split(",") if m.strip()}
        moment = to_utc(args.at) if args.at else now_utc()
        models = sorted(set(report.models) | given)
        append_history({
            "time": moment + "Z",
            "kind": "release-check",
            "note": args.record_release_check,
            "from": start + "Z",
            "cut": cut + "Z" if cut else None,
            "models": models,
        })
        print(f"recorded release check at {moment}Z with {len(models)} models")
    return 0


if __name__ == "__main__":
    sys.exit(main())
