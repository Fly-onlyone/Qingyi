---
name: tool-review
description: >-
  This skill should be used when the user asks to "review my tool rules", "audit the tool routing",
  "improve the tool instructions in CLAUDE.md", "check whether Claude uses my MCP tools", "find out
  why Claude ignores my MCP tools", "rerun the tool review", "check whether the tool rules worked"
  or "is there a better approach than tool search". Measures from the local session transcripts how
  Claude Code picks and calls its tools (ToolSearch, MCP servers, IDE commands, web search, GitHub,
  subagent briefs), checks the tool rules in the global CLAUDE.md against those numbers and against
  the live tools, compares the time before and after the last rule change, and proposes rule edits
  that it applies only after the user approves the diff. Needs Python 3.11 or newer.
---

# Tool Review

Find out whether the tool rules in the user's global `CLAUDE.md` are true, visible and followed,
and correct them when the numbers support it. Every number comes from the transcripts on this
machine. Nothing is sent anywhere.

A tool rule earns its place only when it says something the model cannot see elsewhere: which
tool to prefer when two fit, or how to call a tool whose details are hidden. The session already
lists every tool name and each MCP server's own instructions.

The script lives in this skill's base directory (shown when the skill loads), called `<skill>`
below:

```
python <skill>/scripts/tool_report.py --history
python <skill>/scripts/tool_report.py --days 30
python <skill>/scripts/tool_report.py --cut auto
python <skill>/scripts/tool_report.py --cut 2026-12-09 [--from 2026-11-07]
python <skill>/scripts/tool_report.py --days 30 --samples
python <skill>/scripts/tool_report.py --record-change "<what changed>" [--at <when>]
python <skill>/scripts/tool_report.py <same period flags> --quiet --record-review "<verdict>"
```

- Use `python3` where `python` is missing, or `uv run --python 3.11 <script>`.
- Dates passed in are local time. The report prints its period in UTC.
- `--match "<glob>"` limits the scan to the project folders under `~/.claude/projects` whose name
  matches (repeatable). `--projects <dir>` reads another transcript folder. `--json` prints the
  same numbers as JSON.
- The running session is left out. The report is about 50 lines, 65 with two periods: read all
  of it.

Never open a transcript with `Read`: one file can hold hundreds of megabytes. For a question the
report does not answer, write a throwaway script in the scratchpad that reuses `read_tools` from
`tool_report.py`, and print totals only.

## Step 1: Decide Which Run This Is

1. Run `--history`. Only `change` lines count below.
2. Find the rules file, the one that really holds the rules. Start at `~/.claude/CLAUDE.md`,
   resolve a symlink (`(Get-Item <file>).Target` in PowerShell, `readlink -f <file>` elsewhere)
   and open each file it imports with `@path`, doing the same there. A relative import path starts
   at the importing file's folder, `~` is the home folder, and an `@path` in backticks or a code
   block imports nothing. The rules file is the one that holds the rules this skill reviews. When
   none does, it is the one with text of its own, not one that only imports. Ask the user when
   several files fit. Work on it from here on.
3. List every tool rule in it: each sentence or table row that names a tool, an MCP server, a
   skill or a command, or says which one to use.

| Recorded change | Go to |
|---|---|
| none | Step 2, with `--days 30` |
| present | Step 2, with `--cut auto` |

When the user names a date ("since last Monday"), pass it as `--cut`.

On a rerun where the "after" column shows fewer than 5 active days or 15 sessions, report the
numbers, say that it is too early to judge, record nothing, and stop.

## Step 2: Measure

1. Run the report for the period from Step 1. Read it with `references/metrics.md`.
2. Run `--samples` for the same period when the rules file names IDE commands or their
   arguments. It prints the argument shapes that worked and the ones that failed, values masked.
3. Compare the tools of this session with the rules: the deferred tool names, the "MCP Server
   Instructions" block, the skill list, and the servers that failed to connect. Note every rule
   that names a server, tool or skill that is absent, and every rule that repeats what a
   server's own instructions already say.
4. Compare the first version in the report's "claude code versions, newest first" line with the
   "verified with" version in `references/mechanics.md`. When the report's version is newer, read the two docs pages that
   file names and correct any fact below that changed, before relying on it.

## Step 3: Check the Rules Against the Live Tools

A rule about a hidden command is only as good as its last check. For each IDE server that is
connected and has the project open:

1. Call every read-only command the rules file names, with the arguments the rules file gives.
   A command is read-only when its name starts with `get_`, `search_`, `find_` or `list_`.
   `references/mechanics.md` says how to learn the parameter names. A command that answers
   "not found" is dead: the rule is wrong.
2. Never probe any other command (`reformat_file`, `rename_refactoring`, a build), not even
   without arguments. Take its argument form from the `OK` lines of `--samples`.
3. With no IDE connected, check against `--samples` alone and say that nothing was probed live.

## Step 4: Give the Verdict

Lead with one sentence: are the tool rules followed, and do the calls they describe succeed.
Then one table with one row per tool rule:

| Verdict | Meaning | Usual action |
|---|---|---|
| followed | the numbers show the preferred route in use | keep |
| ignored | the other route is used although the rule was loaded | remove, or enforce (Step 5) |
| unseen | the other route is used mostly by subagents ("share made by subagents", "WebSearch by agent type") of a type that does not load the rules file | move the rule into briefs |
| wrong | it names a dead tool, a dead server, or arguments that fail | correct from Step 3 |
| redundant | a server's own instructions or a skill description say the same | remove |
| not measurable | the report has no row for it | keep, and say so |

Then say what the numbers cannot show. Apply every caution in `references/metrics.md` that fits.
On a rerun, add the "before" and "after" columns for the rows a changed rule was meant to move.

Do not claim an effect that the report does not show.

## Step 5: Recommend, Show, Wait, Apply

1. Recommend the smallest set of changes, largest failure first, and say plainly when nothing
   should change. Prefer removing a rule to adding one: rules cost context in every session.
2. For an ignored rule, pick the weakest mechanism that can work, in the order of the ladder in
   `references/mechanics.md`: rule text, a line in subagent briefs, a hook, a setting. Ask the
   user before choosing a hook or a setting; each is a preference only the user can state.
3. Show the exact diff of the rules file. Wait for the user to approve it. An approval covers
   that diff only.
4. Apply it to the rules file found in Step 1. Follow that folder's own rules (a git repository
   may ask for a worktree). Do not commit unless asked.
5. Settings and hooks are not rules. For a change in `settings.json` or `~/.claude.json`,
   confirm the key in the Claude Code docs first, name the file and the value, and wait for a
   separate approval.
6. Check the result: the rules file no longer names a dead tool, and each corrected read-only
   command succeeds on its first call when written exactly as the new text gives it.
7. Record what was done, the review first and the change second:

   ```
   python <skill>/scripts/tool_report.py <same period flags> --quiet --record-review "<verdict>"
   python <skill>/scripts/tool_report.py --record-change "<what changed>"
   ```

   `--cut auto` reads the last recorded change, so a review recorded after the new change would
   compare around the wrong date. Record the review whenever a verdict was given, also when the
   user declines every change. Record a change only after it is applied, once per approved
   change; a setting or hook that is approved and applied later gets its own `--record-change`
   then.
8. Tell the user to rerun the skill after about a week of normal work.

## Rules

- Never edit `CLAUDE.md`, `settings.json` or `~/.claude.json` before the user approves the shown
  diff.
- Never print a header, token or key from a config file. Server names and flags are enough.
- Show totals, tool names and masked argument shapes. Never show prompts, code or other
  transcript text.
- Do not turn tool search off, and do not set a whole server to load upfront, to fix a routing
  problem. `references/mechanics.md` says what each costs.
- Do not write a rule for a server that is used correctly without one.

## Additional Resources

- **`references/metrics.md`**: what each row of the report means, which way is better, the
  cautions, and the change that answers each finding.
- **`references/mechanics.md`**: how tool search and subagents treat tools and rules, the ladder
  of mechanisms stronger than rule text, and how to probe an IDE server safely.
- **`scripts/tool_report.py`**: the report, the samples, the history, and `read_tools` for
  one-off questions.
