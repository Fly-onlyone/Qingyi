#!/usr/bin/env python3
"""Read Claude Code session transcripts and guest-test report folders for the
release review. Prints to stdout and writes no file.

  find      which sessions called a skill, with the dates of their messages
  prompts   what the user typed, as a timeline
  summaries the summaries written when a session's context was compacted
  said      what the assistant wrote, filtered by a pattern
  asked     the decisions put to the user, and the answers
  reports   what each guest-test report folder of a project holds

A transcript is one JSON object per line and can be 100 MB: these commands read
it line by line. Never open one with a file reader.
"""
import argparse
import datetime
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path.home() / ".claude" / "projects"


def entries(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            if not raw.strip():
                continue
            try:
                yield json.loads(raw)
            except json.JSONDecodeError:
                continue


def blocks(entry):
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        return [{"type": "text", "text": content}]
    return [block for block in (content or []) if isinstance(block, dict)]


def typed(entry):
    """The text of a prompt the user typed, or None for everything else."""
    # A prompt sent while the assistant was working is stored as an attachment.
    if entry.get("type") == "attachment":
        queued = entry.get("attachment") or {}
        if queued.get("type") == "queued_command" and (queued.get("origin") or {}).get("kind") == "human":
            prompt = queued.get("prompt") or ""
            # With a picture attached, the prompt is a list of blocks, not a text.
            if isinstance(prompt, list):
                parts = [block for block in prompt if isinstance(block, dict)]
                images = sum(1 for block in parts if block.get("type") == "image")
                prompt = "\n".join(block.get("text", "") for block in parts if block.get("type") == "text")
                prompt = prompt.strip() + (f" [+{images} image]" if images else "")
            return str(prompt).strip() or None
        return None
    if entry.get("type") != "user":
        return None
    if entry.get("isMeta") or entry.get("isSidechain") or entry.get("isCompactSummary"):
        return None
    parts = blocks(entry)
    if any(block.get("type") == "tool_result" for block in parts):
        return None
    text = "\n".join(block.get("text", "") for block in parts if block.get("type") == "text").strip()
    if not text:
        return None
    command = re.search(r"<command-name>(.*?)</command-name>", text)
    if command:
        args = re.search(r"<command-args>(.*?)</command-args>", text, re.S)
        return (command.group(1) + " " + (args.group(1).strip() if args else "")).strip()
    if text.startswith(("<", "This session is being continued", "[Request interrupted")):
        return None
    images = sum(1 for block in parts if block.get("type") == "image")
    return text + (f" [+{images} image]" if images else "")


def one_line(text, width):
    text = re.sub(r"\s+", " ", text).strip()
    return text if len(text) <= width else text[:width] + " ..."


def stamp(entry):
    return (entry.get("timestamp") or "")[:16].replace("T", " ")


def in_window(entry, args):
    when = (entry.get("timestamp") or "")[:10]
    if getattr(args, "since", None) and when < args.since:
        return False
    if getattr(args, "until", None) and when > args.until:
        return False
    return True


def sessions(args):
    """The transcripts to read: the paths given, or every session of the
    project folders that match --project. Subagent transcripts are left out."""
    found = [Path(path) for path in getattr(args, "paths", [])]
    for pattern in getattr(args, "project", None) or []:
        for folder in sorted(ROOT.glob(pattern)):
            found += sorted(folder.glob("*.jsonl"))
    if not found:
        sys.exit("give transcript paths, or --project with a folder pattern such as D--CodeWiki*")
    missing = [str(path) for path in found if not path.exists()]
    if missing:
        sys.exit("no such transcript: " + ", ".join(missing))
    return found


def label(path):
    return f"{path.parent.name} | {path.stem[:8]}"


def cmd_find(args):
    names = args.skill or ["ship-release", "clean-vm-test"]
    since = datetime.date.fromisoformat(args.since) if args.since else None
    rows = []
    for folder in sorted(ROOT.glob(args.project[0] if args.project else "*")):
        for path in sorted(folder.glob("*.jsonl")):
            # A file last written before --since holds nothing after it.
            if since and datetime.date.fromtimestamp(path.stat().st_mtime) < since:
                continue
            first = last = ""
            calls = []
            with open(path, encoding="utf-8", errors="replace") as handle:
                for raw in handle:
                    at = raw.find('"timestamp":"')
                    if at >= 0:
                        last = raw[at + 13:at + 29]
                        first = first or last
                    if not any(name in raw for name in names):
                        continue
                    try:
                        entry = json.loads(raw)
                    except json.JSONDecodeError:
                        continue
                    # The same message is stored again in lines of other types.
                    if entry.get("type") not in ("assistant", "user", "attachment"):
                        continue
                    called = None
                    for block in blocks(entry):
                        if block.get("type") == "tool_use" and block.get("name") == "Skill":
                            called = (block.get("input") or {}).get("skill", "")
                    text = typed(entry)
                    if text and text.startswith("/"):
                        called = text.split()[0].lstrip("/")
                    if called and called.split(":")[-1] in names:
                        calls.append(f"{stamp(entry)} {called.split(':')[-1]}")
            if calls:
                rows.append((first, last, path, calls))
    for first, last, path, calls in sorted(rows, key=lambda row: row[0]):
        size = path.stat().st_size / 1e6
        print(f"{first.replace('T', ' ')} .. {last.replace('T', ' ')} | {size:6.1f} MB | {path.parent.name} | {path.name}")
        for call in calls:
            print(f"    {call}")
    print(f"{len(rows)} sessions. Dates are those of the messages, in UTC; a file's own date says when it was last touched.")


def cmd_prompts(args):
    pattern = re.compile(args.match, re.I) if args.match else None
    rows = []
    for path in sessions(args):
        for entry in entries(path):
            text = typed(entry)
            if text and in_window(entry, args) and (not pattern or pattern.search(text)):
                rows.append((entry.get("timestamp") or "", label(path), text))
    for when, where, text in sorted(rows):
        print(f"{when[:16].replace('T', ' ')} | {where} | {one_line(text, args.width)}")
    print(f"{len(rows)} prompts")


def cmd_summaries(args):
    for path in sessions(args):
        for entry in entries(path):
            if entry.get("isCompactSummary"):
                text = "\n".join(block.get("text", "") for block in blocks(entry) if block.get("type") == "text")
                print(f"=== {stamp(entry)} | {label(path)}")
                print(text[:args.width])
                print()


def cmd_said(args):
    pattern = re.compile(args.match, re.I)
    shown = 0
    for path in sessions(args):
        for entry in entries(path):
            if entry.get("type") != "assistant" or entry.get("isSidechain") or not in_window(entry, args):
                continue
            for block in blocks(entry):
                text = block.get("text", "") if block.get("type") == "text" else ""
                if text and pattern.search(text):
                    print(f"--- {stamp(entry)} | {label(path)}")
                    print(text[:args.width])
                    shown += 1
                    if shown >= args.limit:
                        print(f"stopped at --limit {args.limit}")
                        return
    print(f"{shown} blocks")


def cmd_asked(args):
    for path in sessions(args):
        for entry in entries(path):
            if not in_window(entry, args):
                continue
            for block in blocks(entry):
                if block.get("type") == "tool_use" and block.get("name") == "AskUserQuestion":
                    for question in (block.get("input") or {}).get("questions", []):
                        options = "; ".join(option.get("label", "") for option in question.get("options", []))
                        print(f"{stamp(entry)} | {label(path)} | ASKED {one_line(question.get('question', ''), args.width)} [{options}]")
                if block.get("type") == "tool_result":
                    content = block.get("content")
                    if isinstance(content, list):
                        content = " ".join(part.get("text", "") for part in content if isinstance(part, dict))
                    if isinstance(content, str) and "have been answered" in content:
                        print(f"{stamp(entry)} | {label(path)} | ANSWER {one_line(content, args.width)}")


def cmd_reports(args):
    """One line per report folder: what the run left behind. The rules the
    last review added show up here as files, so this says whether a run
    followed them."""
    root = Path(args.repo) / args.folder
    if not root.is_dir():
        sys.exit(f"no folder {root}")
    print("folder | results pass/note/fail/error | -errors results | review rows (open) | hunt steps | shots-diff")
    count = 0
    for folder in sorted(path for path in root.iterdir() if path.is_dir()):
        results = folder / "logs" / "results.json"
        if not results.exists():
            continue
        # The date in the folder's name, or else the day the results were written.
        named = re.search(r"\d{4}-\d{2}-\d{2}", folder.name)
        date = named.group(0) if named else datetime.date.fromtimestamp(results.stat().st_mtime).isoformat()
        if args.since and date < args.since:
            continue
        try:
            data = json.loads(results.read_text(encoding="utf-8-sig"))
        except (json.JSONDecodeError, OSError):
            data = []
        data = data if isinstance(data, list) else [data]
        by_status = {status: sum(1 for row in data if row.get("status") == status) for status in ("pass", "note", "fail", "error")}
        error_checks = sum(1 for row in data if str(row.get("id", "")).endswith("-errors"))
        review = folder / "logs" / "review.md"
        rows = open_rows = None
        if review.exists():
            table = [line for line in review.read_text(encoding="utf-8-sig", errors="replace").splitlines()
                     if line.startswith("|") and not re.match(r"\|\s*(#|-)", line)]
            rows = len(table)
            # Columns: #, from, where, seen, state, closed by. An empty last cell is open.
            open_rows = sum(1 for line in table if not [cell.strip() for cell in line.strip().strip("|").split("|")][-1])
        steps = folder / "hunt" / "steps.jsonl"
        hunt = sum(1 for line in steps.read_text(encoding="utf-8", errors="replace").splitlines() if line.strip()) if steps.exists() else None
        diff = (folder / "logs" / "shots-diff.md").exists()
        print(f"{folder.name} | {by_status['pass']}/{by_status['note']}/{by_status['fail']}/{by_status['error']} | {error_checks} | "
              f"{'none' if rows is None else f'{rows} ({open_rows})'} | {'none' if hunt is None else hunt} | {'yes' if diff else 'no'}")
        count += 1
    print(f"{count} report folders with results")


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)

    def reader(name, function, help_text, width):
        sub = commands.add_parser(name, help=help_text)
        sub.add_argument("paths", nargs="*", help="transcript files")
        sub.add_argument("--project", action="append", help="project folder pattern under ~/.claude/projects, e.g. D--CodeWiki*")
        sub.add_argument("--since", help="YYYY-MM-DD, date of the message (UTC)")
        sub.add_argument("--until", help="YYYY-MM-DD, date of the message (UTC)")
        sub.add_argument("--width", type=int, default=width, help="characters printed per item")
        sub.set_defaults(function=function)
        return sub

    find = commands.add_parser("find", help="sessions that called a skill")
    find.add_argument("--skill", action="append", help="skill name without the plugin prefix; default ship-release and clean-vm-test")
    find.add_argument("--project", action="append", help="project folder pattern; default every project")
    find.add_argument("--since", help="YYYY-MM-DD: skip transcripts last written before it")
    find.set_defaults(function=cmd_find)

    prompts = reader("prompts", cmd_prompts, "what the user typed", 500)
    prompts.add_argument("--match", help="keep prompts that match this pattern (case is ignored)")
    reader("summaries", cmd_summaries, "compaction summaries", 6000)
    said = reader("said", cmd_said, "assistant text that matches a pattern", 700)
    said.add_argument("--match", required=True, help="pattern (case is ignored)")
    said.add_argument("--limit", type=int, default=40)
    reader("asked", cmd_asked, "questions put to the user, and the answers", 400)

    reports = commands.add_parser("reports", help="what each guest-test report folder holds")
    reports.add_argument("--repo", required=True, help="the project's repository")
    reports.add_argument("--folder", default="report", help="report folder inside it")
    reports.add_argument("--since", help="YYYY-MM-DD in the folder's name")
    reports.set_defaults(function=cmd_reports)

    args = parser.parse_args()
    args.function(args)


if __name__ == "__main__":
    try:
        main()
        sys.stdout.flush()
    except OSError:
        # The reader of the output stopped early (a "first 20 lines" filter).
        try:
            sys.stdout.close()
        except OSError:
            pass
        os._exit(0)
