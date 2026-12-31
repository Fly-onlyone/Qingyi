"""Measure how Claude Code picks and calls its tools, from the local session transcripts.

Reads the transcripts under ~/.claude/projects (main sessions and their subagents), never the
network, and prints one table of numbers per period: ToolSearch overhead, MCP servers and their
failures, IDE commands, the search, web and GitHub routes, checks after edits, and subagent briefs.
The tool-review skill reads that table.

Periods: "before" runs from --from to --cut and "after" from --cut to now. A session belongs to
the period in which it started, because it loaded the rules of that moment; its subagents follow
it. Without a cut there is one period, "all". The running session is left out.

History lives in ~/.qingyi/tool-review/history.jsonl: one line per recorded rule change and per
recorded review. On a first run there is none, and --cut auto reports one period.

Needs Python 3.11 or newer; no packages.

Usage:
  tool_report.py --cut auto                   compare around the last recorded change
  tool_report.py --cut 2026-12-09             compare around a date (local time)
  tool_report.py --days 30                    one period: the last 30 days
  tool_report.py --days 30 --samples          argument shapes of the IDE commands, values masked
  tool_report.py --record-change "note" [--at WHEN]
  tool_report.py --cut auto --quiet --record-review "note"
  tool_report.py --history
Options: --from WHEN, --days N (default 30), --match GLOB (project folder name, repeatable),
         --projects DIR, --config FILE (default ~/.claude.json), --json, --quiet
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

HOME = Path.home() / ".qingyi" / "tool-review"
HISTORY = HOME / "history.jsonl"

IDE_SERVERS = {
    "idea", "intellij", "jetbrains", "rider", "rustrover", "pycharm", "webstorm", "clion",
    "goland", "phpstorm", "rubymine", "datagrip", "android-studio",
}
EDIT_TOOLS = {"Edit", "Write", "NotebookEdit", "MultiEdit"}
SEARCH_TOOLS = {"Grep", "Glob"}
SHELL_TOOLS = {"Bash", "PowerShell"}
AGENT_TOOLS = {"Agent", "Task"}
GH_PAIRS = {"pr", "run", "release", "issue", "repo", "workflow", "secret", "variable", "cache"}

DECLINED_RE = re.compile(
    r"doesn't want to proceed|tool use was rejected|denied by the Claude Code auto mode|auto mode cannot",
    re.IGNORECASE,
)
NOT_FOUND_RE = re.compile(r"No such tool|Tool '[^']*' not found|unknown tool", re.IGNORECASE)
INVALID_RE = re.compile(r"InputValidationError")
GH_RE = re.compile(r"(?:^|[\s;&|(`'\"])gh\s+([a-z-]+)(?:\s+([a-z-]+))?")
SHELL_READ_RE = re.compile(
    r"^\s*(cat|head|tail|grep|rg|findstr|sed\s+-n|Get-Content|Select-String)\b", re.IGNORECASE
)
BRIEF_TOOL_RE = re.compile(r"mcp__[\w-]+|[`'\"](?!file:line)[a-z][\w-]*:[a-z][\w-]*[`'\"]")
TOKEN_RE = re.compile(r"'[^']*'|\"[^\"]*\"|\S+")
QUOTED_RE = re.compile(r"'[^']*'|\"[^\"]*\"|`[^`]*`")
PATH_RE = re.compile(r"https?://\S+|[A-Za-z]:[\\/]\S+|(?:[\w.@-]+[\\/]){2,}\S*|\S{28,}")
NAME_RE = re.compile(r"^[A-Za-z_][\w-]*$")
PARAM_RE = re.compile(r"^--[\w-]+$")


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


def result_text(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return " ".join(part.get("text", "") for part in content if isinstance(part, dict))
    return ""


def read_tools(path):
    """Return the tool calls of one transcript, with the result of each, and where it started."""
    calls, order = {}, []
    first, version = "", ""
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if first and "tool_use" not in line and "tool_result" not in line:
                continue
            try:
                record = json.loads(line)
            except ValueError:
                continue
            first = first or record.get("timestamp") or ""
            version = version or record.get("version") or ""
            content = (record.get("message") or {}).get("content")
            if not isinstance(content, list):
                continue
            for block in content:
                if not isinstance(block, dict):
                    continue
                if block.get("type") == "tool_use" and block.get("id") not in calls:
                    calls[block.get("id")] = {
                        "name": block.get("name") or "?",
                        "input": block.get("input") or {},
                        "ts": record.get("timestamp") or "",
                        "error": False,
                        "text": "",
                    }
                    order.append(block.get("id"))
                elif block.get("type") == "tool_result":
                    call = calls.get(block.get("tool_use_id"))
                    if call:
                        call["error"] = bool(block.get("is_error"))
                        call["text"] = result_text(block.get("content"))[:400]
    return {"calls": [calls[i] for i in order], "start": first, "version": version}


def command_name(arguments):
    """The IDE command inside an execute_tool call, or "?" when it is not a plain name."""
    first = (str(arguments.get("command") or "").split() or ["?"])[0]
    return first if NAME_RE.match(first) else "?"


def shape(tool, arguments):
    """The argument shape of an IDE call, with every value masked."""
    if tool != "execute_tool":
        return "{" + ", ".join(sorted(arguments)) + "}"
    tokens = TOKEN_RE.findall(str(arguments.get("command") or ""))
    parts, index = [command_name(arguments)], 1
    while index < len(tokens):
        token = tokens[index]
        index += 1
        if "=" in token and PARAM_RE.match(token.split("=", 1)[0]):
            parts.append(token.split("=", 1)[0] + "=<v>")
        elif not PARAM_RE.match(token):
            parts.append("<positional>")
        elif index < len(tokens) and not tokens[index].startswith("--"):
            value = tokens[index].strip("'\"")
            index += 1
            kind = "'[...]'" if value.startswith("[") else "'{...}'" if value.startswith("{") else "<v>"
            parts.append(f"{token} {kind}")
        else:
            parts.append(token)
    parts.append("[projectPath]" if arguments.get("projectPath") else "[no projectPath]")
    return " ".join(parts)


def error_head(text):
    text = PATH_RE.sub("...", QUOTED_RE.sub("'...'", text))
    return " ".join(text.split())[:80]


class Stats:
    """The counts of one period."""

    def __init__(self):
        self.n = collections.Counter()
        self.sub = collections.Counter()
        self.sessions = set()
        self.days = set()
        self.edit_sessions = set()
        self.checked_sessions = set()
        self.servers = collections.defaultdict(collections.Counter)
        self.server_sessions = collections.defaultdict(set)
        self.server_last = {}
        self.selects = collections.Counter()
        self.ide = collections.defaultdict(collections.Counter)
        self.ide_errors = collections.Counter()
        self.samples = collections.defaultdict(collections.Counter)
        self.skills = collections.Counter()
        self.gh = collections.Counter()
        self.github = collections.Counter()
        self.github_errors = collections.Counter()
        self.websearch_agents = collections.Counter()
        self.agents = collections.Counter()
        self.not_found = collections.Counter()
        self.versions = collections.Counter()

    def add(self, transcript, side, session, agent_type):
        if transcript["version"]:
            self.versions[transcript["version"]] += 1
        seen_queries = set()
        for call in transcript["calls"]:
            self.sessions.add(session)
            self.days.add(call["ts"][:10])
            self.n[side + "_calls"] += 1
            name, arguments, text = call["name"], call["input"], call["text"]
            if not isinstance(arguments, dict):
                arguments = {}
            declined = call["error"] and bool(DECLINED_RE.search(text))
            failed = call["error"] and not declined
            self.n["declined"] += declined
            sub = side == "sub"
            label = name
            if name.startswith("mcp__"):
                label = self.add_mcp(call, name, arguments, failed, session, sub)
            elif name == "ToolSearch":
                self.add_search(str(arguments.get("query") or ""), seen_queries)
            elif name == "Skill":
                skill = str(arguments.get("skill") or "?")
                self.skills[skill] += 1
                if "search" in skill:
                    self.n[side + "_search_skill"] += 1
            elif name in SHELL_TOOLS:
                command = str(arguments.get("command") or "")
                self.n["shell"] += 1
                if SHELL_READ_RE.search(command):
                    self.n["shell_reads"] += 1
                for first, second in GH_RE.findall(command):
                    self.n["gh"] += 1
                    self.sub["gh"] += sub
                    self.gh[f"gh {first} {second}" if first in GH_PAIRS and second else f"gh {first}"] += 1
            elif name in AGENT_TOOLS:
                self.n["briefs"] += 1
                self.agents[str(arguments.get("subagent_type") or "general-purpose")] += 1
                if BRIEF_TOOL_RE.search(str(arguments.get("prompt") or "")):
                    self.n["briefs_naming_tool"] += 1
            elif name in EDIT_TOOLS:
                self.n["edits"] += 1
                self.sub["edits"] += sub
                self.edit_sessions.add(session)
            elif name in SEARCH_TOOLS:
                self.n["grep_glob"] += 1
                self.sub["grep_glob"] += sub
            elif name == "WebSearch":
                self.n[side + "_websearch"] += 1
                if side == "sub":
                    self.websearch_agents[agent_type] += 1
            elif name == "WebFetch":
                self.n["webfetch"] += 1
            if failed and NOT_FOUND_RE.search(text):
                self.n["not_found"] += 1
                self.not_found[label] += 1
            if failed and INVALID_RE.search(text):
                self.n["invalid"] += 1

    def add_mcp(self, call, name, arguments, failed, session, sub):
        parts = name.split("__", 2)
        server, tool = parts[1], parts[2] if len(parts) > 2 else "?"
        self.n["mcp_calls"] += 1
        self.n["mcp_errors"] += failed
        self.servers[server]["calls"] += 1
        self.servers[server]["errors"] += failed
        self.server_sessions[server].add(session)
        self.server_last[server] = max(self.server_last.get(server, ""), call["ts"][:10])
        if server == "github":
            self.github[tool] += 1
            self.sub["github"] += sub
            if failed:
                self.github_errors[tool] += 1
        if server not in IDE_SERVERS and tool != "execute_tool":
            return name
        command = command_name(arguments) if tool == "execute_tool" else tool
        key = f"{server} {command}"
        self.n["ide_calls"] += 1
        self.sub["ide_calls"] += sub
        self.n["ide_errors"] += failed
        self.ide[key]["calls"] += 1
        self.ide[key]["errors"] += failed
        self.samples[key][("ERR " if failed else "OK  ") + shape(tool, arguments)] += 1
        if failed:
            self.ide_errors[f"{command}: {error_head(call['text'])}"] += 1
        if command == "get_file_problems":
            self.n["checks"] += 1
            self.checked_sessions.add(session)
        elif command == "reformat_file":
            self.n["reformat"] += 1
        elif command.startswith(("search_", "find_")):
            self.n["ide_search"] += 1
        return key

    def add_search(self, query, seen_queries):
        self.n["toolsearch"] += 1
        if query in seen_queries:
            self.n["select_repeats"] += 1
        seen_queries.add(query)
        if not query.startswith("select:"):
            self.n["keyword"] += 1
            return
        for target in query[7:].split(","):
            target = target.strip()
            if target.startswith("mcp__"):
                target = "mcp " + target.split("__")[1]
            self.selects[target] += 1


def div(top, bottom):
    return top / bottom if bottom else 0.0


def pct(part, whole):
    return 100.0 * part / whole if whole else 0.0


ROWS = (
    ("sessions with tool calls", "sessions", "{:.0f}"),
    ("active days", "days", "{:.0f}"),
    ("tool calls, main thread", "main_calls", "{:.0f}"),
    ("tool calls, subagents", "sub_calls", "{:.0f}"),
    ("ToolSearch calls per session", "toolsearch_per_session", "{:.1f}"),
    ("ToolSearch keyword queries", "keyword", "{:.0f}"),
    ("ToolSearch repeated queries", "select_repeats", "{:.0f}"),
    ("'tool not found' results", "not_found", "{:.0f}"),
    ("input validation errors", "invalid", "{:.0f}"),
    ("calls declined by user or auto mode", "declined", "{:.0f}"),
    ("MCP calls", "mcp_calls", "{:.0f}"),
    ("MCP calls that failed", "mcp_error_pct", "{:.1f}%"),
    ("IDE calls", "ide_calls", "{:.0f}"),
    ("IDE calls that failed", "ide_error_pct", "{:.1f}%"),
    ("IDE search calls", "ide_search", "{:.0f}"),
    ("Grep and Glob calls", "grep_glob", "{:.0f}"),
    ("file edits", "edits", "{:.0f}"),
    ("IDE file checks per 100 edits", "checks_per_100_edits", "{:.1f}"),
    ("editing sessions with an IDE file check", "checked_session_pct", "{:.0f}%"),
    ("IDE format calls", "reformat", "{:.0f}"),
    ("WebSearch, main thread", "main_websearch", "{:.0f}"),
    ("WebSearch, subagents", "sub_websearch", "{:.0f}"),
    ("search skill calls, main thread", "main_search_skill", "{:.0f}"),
    ("search skill calls, subagents", "sub_search_skill", "{:.0f}"),
    ("WebFetch calls", "webfetch", "{:.0f}"),
    ("gh CLI invocations", "gh", "{:.0f}"),
    ("GitHub MCP calls", "github_calls", "{:.0f}"),
    ("GitHub MCP calls that failed", "github_errors", "{:.0f}"),
    ("subagent briefs", "briefs", "{:.0f}"),
    ("briefs that name a tool or skill", "brief_tool_pct", "{:.0f}%"),
    ("shell calls that start with a read", "shell_read_pct", "{:.1f}%"),
)


def headline(stats):
    n = stats.n
    line = {key: float(n[key]) for _, key, _ in ROWS}
    line.update(
        sessions=float(len(stats.sessions)),
        days=float(len(stats.days)),
        toolsearch_per_session=div(n["toolsearch"], len(stats.sessions)),
        mcp_error_pct=pct(n["mcp_errors"], n["mcp_calls"]),
        ide_error_pct=pct(n["ide_errors"], n["ide_calls"]),
        checks_per_100_edits=100 * div(n["checks"], n["edits"]),
        checked_session_pct=pct(len(stats.checked_sessions & stats.edit_sessions), len(stats.edit_sessions)),
        github_calls=float(sum(stats.github.values())),
        github_errors=float(sum(stats.github_errors.values())),
        brief_tool_pct=pct(n["briefs_naming_tool"], n["briefs"]),
        shell_read_pct=pct(n["shell_reads"], n["shell"]),
    )
    return line


def details(stats):
    servers = {
        name: [c["calls"], c["errors"], len(stats.server_sessions[name]), stats.server_last[name]]
        for name, c in sorted(stats.servers.items(), key=lambda item: -item[1]["calls"])
    }
    commands = {
        key: [c["calls"], c["errors"]]
        for key, c in sorted(stats.ide.items(), key=lambda item: -item[1]["calls"])[:14]
    }
    newest = sorted(stats.versions, key=lambda v: [int(p) if p.isdigit() else 0 for p in v.split(".")])
    n, sub = stats.n, stats.sub
    shares = {
        "Grep and Glob": round(pct(sub["grep_glob"], n["grep_glob"])),
        "IDE calls": round(pct(sub["ide_calls"], n["ide_calls"])),
        "gh": round(pct(sub["gh"], n["gh"])),
        "GitHub MCP": round(pct(sub["github"], sum(stats.github.values()))),
        "file edits": round(pct(sub["edits"], n["edits"])),
    }
    return {
        "claude code versions, newest first [transcripts]": {v: stats.versions[v] for v in newest[:-5:-1]},
        "share made by subagents, %": shares,
        "mcp servers [calls, failed, sessions, last use]": servers,
        "ToolSearch selects by target": dict(stats.selects.most_common(12)),
        "ide commands [calls, failed]": commands,
        "ide errors": dict(stats.ide_errors.most_common(6)),
        "'tool not found' by tool": dict(stats.not_found.most_common(6)),
        "skills": dict(stats.skills.most_common(10)),
        "gh commands": dict(stats.gh.most_common(8)),
        "github mcp tools": dict(stats.github.most_common(6)),
        "github mcp failures": dict(stats.github_errors.most_common(4)),
        "WebSearch by agent type": dict(stats.websearch_agents.most_common(6)),
        "agent types": dict(stats.agents.most_common(8)),
    }


def period_of(start, begin, cut):
    """The period of a session that started at `start`, or None when it is too old."""
    if not start or start < begin:
        return None
    if not cut:
        return "all"
    return "after" if start >= cut else "before"


def scan(projects, patterns, begin, cut):
    stats = collections.defaultdict(Stats)
    skip_session = os.environ.get("CLAUDE_CODE_SESSION_ID") or ""
    oldest = dt.datetime.fromisoformat(begin).replace(tzinfo=dt.UTC).timestamp()
    for folder in sorted(projects.iterdir()):
        if not folder.is_dir() or not any(fnmatch.fnmatch(folder.name, p) for p in patterns):
            continue
        periods = {}
        for path in folder.glob("*.jsonl"):
            if path.stem == skip_session or path.stat().st_mtime < oldest:
                continue
            try:
                transcript = read_tools(path)
            except OSError:
                continue
            period = period_of(transcript["start"], begin, cut)
            if period:
                periods[path.stem] = period
                stats[period].add(transcript, "main", path.stem, "main")
        for agents_dir in folder.glob("*/subagents"):
            session = agents_dir.parent.name
            period = periods.get(session)
            if not period:
                continue
            for path in agents_dir.rglob("*.jsonl"):
                if path.stat().st_mtime < oldest:
                    continue
                try:
                    transcript = read_tools(path)
                except OSError:
                    continue
                agent_type = "?"
                try:
                    meta = json.loads(path.with_suffix(".meta.json").read_text(encoding="utf-8"))
                    agent_type = meta.get("agentType") or "?"
                except (OSError, ValueError):
                    pass
                stats[period].add(transcript, "sub", session, agent_type)
    return stats


def configured_servers(config, stats):
    """User-level MCP servers by name, with their calls in the newest period. Names only."""
    try:
        servers = json.loads(Path(config).read_text(encoding="utf-8")).get("mcpServers") or {}
    except (OSError, ValueError):
        return {}
    listed = {}
    for name, entry in servers.items():
        calls = stats.servers[name]["calls"] if name in stats.servers else 0
        flag = entry.get("alwaysLoad") if isinstance(entry, dict) else None
        listed[name] = f"{calls} calls" + ("" if flag is None else f", alwaysLoad {str(flag).lower()}")
    return listed


def print_text(stats, names, config):
    lines = {name: headline(stats[name]) for name in names}
    print(f"{'':38}" + "".join(f"{name:>10}" for name in names) + ("    change" if len(names) == 2 else ""))
    for label, key, fmt in ROWS:
        cells = "".join(f"{fmt.format(lines[name][key]):>10}" for name in names)
        change = ""
        if len(names) == 2:
            old, new = lines[names[0]][key], lines[names[1]][key]
            change = f"{(new - old) / old * 100:>+9.0f}%" if old else f"{'-':>10}"
        print(f"{label:38}{cells}{change}")
    for name in names:
        print(f"\n--- {name} ---")
        for title, value in details(stats[name]).items():
            print(f"{title}: {json.dumps(value)}")
    print(f"\nconfigured servers (user level): {json.dumps(configured_servers(config, stats[names[-1]]))}")


def print_samples(stats, names):
    for name in names:
        print(f"--- {name} ---")
        for key in sorted(stats[name].samples):
            print(key)
            for sample, count in stats[name].samples[key].most_common(6):
                print(f"  {count:>4}  {sample}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--cut", help="local date or date-time of the change, or 'auto'")
    parser.add_argument("--from", dest="start", help="start of the 'before' period")
    parser.add_argument("--days", type=int, default=30, help="length of the first period")
    parser.add_argument("--match", action="append", help="project folder name pattern")
    parser.add_argument("--projects", default=str(Path.home() / ".claude" / "projects"))
    parser.add_argument("--config", default=str(Path.home() / ".claude.json"))
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--quiet", action="store_true", help="print no report")
    parser.add_argument("--samples", action="store_true", help="print IDE argument shapes")
    parser.add_argument("--history", action="store_true", help="print the recorded history")
    parser.add_argument("--record-change", metavar="NOTE")
    parser.add_argument("--record-review", metavar="NOTE")
    parser.add_argument("--at", help="time of the recorded change (default: now)")
    args = parser.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")

    history = load_history()
    if args.history:
        for entry in history:
            print(json.dumps(entry))
        if not history:
            print("no history")
        return
    if args.record_change:
        entry = {"kind": "change", "at": to_utc(args.at) if args.at else now_utc(), "note": args.record_change}
        append_history(entry)
        print(f"recorded change at {entry['at']} UTC")
        return

    changes = sorted(entry["at"] for entry in history if entry.get("kind") == "change")
    cut = None
    if args.cut == "auto":
        cut = changes[-1] if changes else None
    elif args.cut:
        cut = to_utc(args.cut)
    if args.start:
        begin = to_utc(args.start)
    else:
        earlier = [at for at in changes if cut and at < cut]
        anchor = dt.datetime.fromisoformat(cut or now_utc()) - dt.timedelta(days=args.days)
        begin = earlier[-1] if earlier else anchor.strftime("%Y-%m-%dT%H:%M:%S")

    stats = scan(Path(args.projects), args.match or ["*"], begin, cut)
    names = ["before", "after"] if cut else ["all"]
    period = {"from": begin, "cut": cut, "to": now_utc()}
    if args.record_review:
        append_history({
            "kind": "review",
            "at": now_utc(),
            "note": args.record_review,
            "period": period,
            "headline": {name: headline(stats[name]) for name in names},
        })
        print("recorded review")
    if args.quiet:
        return
    if args.samples:
        print_samples(stats, names)
    elif args.json:
        report = {name: {"headline": headline(stats[name]), "details": details(stats[name])} for name in names}
        print(json.dumps({"period": period, "report": report}, indent=1))
    else:
        print(f"period (UTC): {json.dumps(period)}\n")
        print_text(stats, names, args.config)


if __name__ == "__main__":
    main()
