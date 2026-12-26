---
name: usage-review
description: >-
  This skill should be used when the user asks to "review my usage", "rerun the usage review",
  "check whether the usage rules worked", "audit my usage rules", "set up usage rules", "optimize
  my Claude Code limit usage", "find out why the usage limit runs out" or "analyze my session
  transcripts for usage". Measures Claude Code usage from the local session transcripts, compares
  the time before and after the last change to the usage rules in the global CLAUDE.md, and
  proposes rule edits that it applies only after the user approves the diff. A first run takes a
  baseline and offers starter rules. When a new model shows up or the last check is a month old,
  it also compares the model table in the rules with Anthropic's current model pages. Needs
  Python 3.11 or newer.
---

# Usage Review

Measure how the usage limit is spent, judge whether the last rule change helped, and improve the
usage rules in the user's global `CLAUDE.md` when the numbers support it. Every number comes from
the transcripts on this machine, and nothing from them is sent anywhere. The only network use is
the release check in Step 4, which reads public Anthropic pages.

The script lives in this skill's base directory (shown when the skill loads), called `<skill>`
below:

```
python <skill>/scripts/usage_report.py --history
python <skill>/scripts/usage_report.py --days 30
python <skill>/scripts/usage_report.py --cut auto
python <skill>/scripts/usage_report.py --cut 2026-12-03 [--from 2026-11-07]
python <skill>/scripts/usage_report.py --record-change "<what changed>" [--at <when>]
python <skill>/scripts/usage_report.py <same period flags> --quiet --record-review "<verdict>"
python <skill>/scripts/usage_report.py --days 30 --quiet --record-release-check "<what it found>" --models "<id,id>"
```

- Use `python3` where `python` is missing, or `uv run --python 3.11 <script>`.
- Dates passed in are local time. The report prints its period in UTC.
- `--match "<glob>"` limits the scan to the project folders under `~/.claude/projects` whose name
  matches (repeatable). `--projects <dir>` reads another transcript folder. `--json` prints the
  same numbers as JSON.
- The running session is left out. The report is about 60 lines: read all of it.

Never open a transcript with `Read`: one file can hold hundreds of megabytes. For a question the
report does not answer, write a throwaway script in the scratchpad that reuses `read_transcript`
from `usage_report.py`, and print totals only.

## Step 1: Decide Which Run This Is

1. Run `--history`. Only `change` lines count below; a history that holds only reviews or
   release checks counts as no recorded change.
2. Find the rules file, the one that really holds the rules. Start at `~/.claude/CLAUDE.md`,
   resolve a symlink (`(Get-Item <file>).Target` in PowerShell, `readlink -f <file>` elsewhere)
   and open each file it imports with `@path`, doing the same there. A relative import path starts
   at the importing file's folder, `~` is the home folder, and an `@path` in backticks or a code
   block imports nothing. The rules file is the one that holds the rules this skill reviews. When
   none does, it is the one with text of its own, not one that only imports. Ask the user when
   several files fit. Work on it from here on.
3. Look in it for usage rules: a section about delegation, subagent models or parallel agents.

| Recorded change | Usage rules | Go to |
|---|---|---|
| none | none | Step 2A, first run |
| none | present | Step 2A, existing rules |
| present | any | Step 2B, rerun |

When the user names a date ("since last Monday"), pass it as `--cut` and continue at Step 2B.

## Step 2A: First Run

1. Run `--days 30`. With fewer than 5 active days, say that the baseline is thin and go on.
2. Read the report with `references/metrics.md`. Name the three largest costs in plain words,
   each with its number.
3. Record the baseline. The order against a later `--record-change` does not matter here,
   because this review has no cut:

   ```
   python <skill>/scripts/usage_report.py --days 30 --quiet --record-review "baseline"
   ```

4. Then, by what Step 1 found:
   - **No usage rules.** Read `references/rules-template.md`. Keep the parts that the baseline
     supports (the last column of "From Finding to Change" in `references/metrics.md` names
     them). Use the model families that the report's `main_units_m_by_model` and
     `subagent_units_m_by_model` list. Run Step 4 first, and fit the model table to what it
     finds. Show the whole text, to be added at the end of the rules file unless the user names
     another place. When the file does not exist, creating it is part of the same diff. Wait for
     approval, apply it as in Step 5 items 4 and 6, and tell the user to rerun the skill after
     about a week of normal work.
   - **Existing rules.** Do not replace them. Find out when they were last changed: ask the
     user, or read the file's git history when it has one. Record that with
     `--record-change "existing usage rules" --at <date>`, then continue at Step 2B. With no
     date to be had, record no change and go to Step 3 with the baseline alone.

When the user declines the starter rules, stop after the baseline. The next run is a first run
again, and `--history` shows this baseline to compare by hand.

## Step 2B: Rerun

1. Run `--cut auto`. "after" starts at the last recorded change. "before" starts at the change
   before that one, or 30 days before the cut when there is none.
2. Check the evidence first. With fewer than 5 active days or 15 sessions in "after", report the
   numbers, say that it is too early to judge, record nothing, and stop.
3. Read the report with `references/metrics.md`.

## Step 3: Give the Verdict

Lead with one sentence: did usage per unit of work fall, and is the limit still reached. Then one
table of the rows that moved or that matter. Then:

- **What worked**, with the row that shows it.
- **What did not**, with the row that shows it. A rule that is followed and moved nothing counts.
- **What the numbers cannot show.** Apply every caution in `references/metrics.md` that fits,
  and say so in the verdict.

Do not claim a saving that the report does not show.

## Step 4: Check Model Releases, Only When Due

The report ends with a `release check` block. When its `due` line says `no`, skip this step.

`due` says `yes` for one of three reasons: no check is recorded, the transcripts hold a model
that the last check did not know, or the last check is 30 or more days old. The model table in
the rules follows Anthropic's prices and guidance, and a release can change both.

1. Dispatch one subagent, on the model that the rules name for fetching a doc, or on the
   cheapest one when there are no rules. It reads public pages and sends nothing about the user:
   - `https://platform.claude.com/docs/en/about-claude/models/overview.md`: the current models,
     their IDs and prices.
   - `https://code.claude.com/docs/en/model-config.md`: the aliases and effort levels in Claude
     Code.
   - Anthropic's release post for each model on the block's `not known` line, found by web
     search.

   Ask for, per current model: the ID and alias, the price per million tokens in and out, the
   work that Anthropic recommends it for, the effort that it recommends, and any model it
   retires. At most 40 lines, with the URL of each fact.
2. Compare the result with the model table in the rules file. Look for a model that is new or
   retired, a price change that reorders the tiers, guidance that moves a kind of work to
   another tier, and a changed effort recommendation.
3. A difference becomes one of the changes of Step 5 and passes the same diff and approval. Say
   that it rests on Anthropic's claims, and that only the next review shows whether it holds for
   this user's work.
4. Record the check, also when it found nothing to change:

   ```
   python <skill>/scripts/usage_report.py --days 30 --quiet --record-release-check "<what it found>" --models "<current model IDs, comma-separated>"
   ```

When the pages cannot be reached, say so, record nothing, and go on to Step 5.

## Step 5: Recommend, Show, Wait, Apply

1. Recommend at most three changes, largest cost first, and say plainly when nothing should
   change. A difference from Step 4 counts as one of the three. One change per review is best:
   the next review can then tell what it did.
2. State what each change may cost in quality. Moving work to a cheaper model is a trade.
3. Show the exact diff of the rules file. Wait for the user to approve it. An approval covers
   that diff only.
4. Apply it to the rules file found in Step 1. Follow that folder's own rules (a git repository
   may ask for a worktree). Do not commit unless asked.
5. Settings are not rules. For a change in `settings.json` (an auto-compact window, a default
   subagent model or effort), confirm the key in the Claude Code docs first, name the file and
   the value, and wait for a separate approval.
6. Record what was done, the review first and the change second:

   ```
   python <skill>/scripts/usage_report.py --cut auto --quiet --record-review "<verdict>"
   python <skill>/scripts/usage_report.py --record-change "<what changed>"
   ```

   `--cut auto` reads the last recorded change, so a review recorded after the new change would
   compare around the wrong date. With no change, record the review only.

## Rules

- Never edit `CLAUDE.md` or `settings.json` before the user approves the shown diff.
- Never loosen the quality gate without saying so: final review, root-cause debugging and design
  stay on the strongest model unless the user decides otherwise.
- Show totals and the wording of limit messages. Never show prompts, code or other transcript
  text.
- The release check reads public pages only. Never put the user's name, a project name, a path
  or a number from the report into a search or a fetch.
- A rule that the numbers do not support comes out. Rules cost context in every session.

## Additional Resources

- **`references/metrics.md`**: what each row of the report means, which way is better, the
  cautions, and the rule or setting that answers each finding.
- **`references/rules-template.md`**: starter usage rules for a first run.
- **`scripts/usage_report.py`**: the report, the history, the release check state, and
  `read_transcript` for one-off questions.
