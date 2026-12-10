# Reading the Usage Report

## Units

A unit is one token weighted by its cost inside one model: input 1, cache write 1.25 (5-minute
cache) or 2 (1-hour cache), cache read 0.1, output 5. The weights are constants at the top of
`usage_report.py`.

Units are **not** weighted across models. A unit on a top-tier model counts more toward a usage
limit than a unit on Sonnet or Haiku, by a factor this report does not know. For that reason the
report shows the top-tier share apart. "Top tier" means every model above Sonnet (Opus, and Fable
or Mythos where the account has them).

Each main-thread call re-reads the whole conversation. With a large context, cache reads are most
of the main thread's units, so the number of main-thread calls and the context size matter more
than the output.

## Rows

The labels are the ones the report prints.

| Row | Shows | Better | What moves it |
|---|---|---|---|
| `active days` | Days with at least one call in a session a person drives | - | Nothing. The size of the sample. |
| `sessions started` | Sessions a person drives that began in the period | - | Nothing. The size of the sample. |
| `user prompts` | Prompts typed in those sessions | - | Nothing. |
| `units per day (M)` | Load per active day, in millions | lower | Everything below. Compare with `edits per day` before reading it as a saving. |
| `top-tier units per day (M)` | Load on the models that count most | lower | Model routing of subagents; a lighter session model for routine work. |
| `top-tier share of units %` | The same, as a share | lower | As above. |
| `main-thread share of units %` | How much the main thread spends itself | lower | Delegation rule: send bulk work to subagents. |
| `automated sessions (SDK, headless)` | Sessions that a tool started with one prompt through an SDK or a headless run (a memory plugin's observer, a script that calls `claude -p`) | - | Not the usage rules. These sessions are left out of every session, context and behaviour row. |
| `automated sessions share of units %` | What those sessions spend | low | The tool's own settings choose its model. Name the likely tool to the user when the share is more than a few percent. |
| `edits per day`, `commits per day` | Work done; a rough size of the workload | same | Nothing. They tell whether two periods are comparable. |
| `units per edit (k)`, `top-tier units per edit (k)` | Load per unit of work, in thousands | lower | The fairest "did it help" rows when the workload differs. |
| `avg main context per call (k)` | Size of what each main call re-reads | lower | Delegation; reading with `offset`/`limit`; capped command output; `/compact` at task boundaries. |
| `main units above 400k context %` | Spend in very long sessions | lower | Auto-compact window (a setting); a new session for unrelated work. |
| `session peak context, median (k)`, `session peak context, max (k)`, `sessions peaking above 450k` | The same, per session | lower | As above. |
| `compactions` | How often history was summarized | stable | A lower auto-compact window raises it. Each compaction costs a full-context call. |
| `main units on shell-only calls %` | Main thread running commands one at a time | lower | Delegate build, test, git and release steps; batch commands. |
| `main units on search/read calls %` | Main thread exploring by itself | lower | Delegate exploration to an `Explore` agent on Sonnet or Haiku. |
| `main messages with 2+ tools %` | Batching of independent calls | higher | Rule: batch independent reads, searches and commands in one message. |
| `image reads in main per day` | Screenshots pulled into the main context | lower | Delegate screenshot checks; take the verdict. |
| `repeat file reads per session` | The same file read again | lower | Rule against re-reading unchanged files. |
| `whole-file reads %` | Reads without `offset`/`limit` | lower | Rule: read a range when the target is known. |
| `agent launches per day` | How much is delegated | - | Read it with `main-thread share of units %`: more launches should mean a smaller share. |
| `launches with model passed %` | Agent calls that name a model | 100 % | Rule: pass `model` on every Agent call. An omitted model inherits an expensive one. |
| `launches with effort passed %` | Agent calls that name an effort | depends | Needed only on top-tier subagents, to keep them off the highest effort. |
| `launches in background %` | Background agents | low | Each background completion wakes the main thread once more. Foreground batches are cheaper. |
| `launches alone in their message %` | Serial dispatch | lower | Parallel rule: launch every agent of a wave in one message. |
| `top-tier subagents per day` | Subagents on expensive models | lower | Routing table: which work needs the top tier. The details block shows what they did. |
| `subagents on Haiku %` | Use of the cheapest tier | higher, within reason | Only mechanical one-step work belongs there; cheap models take more turns on multi-step work. |
| `agent-minutes / wall-minutes` | Real overlap of subagents | higher | Parallel rule. It counts idle time of resumed agents, so read it with the row above. |
| `days with a usage-limit message`, `usage-limit messages` | The limit was reached | lower | The goal itself. See the cautions. |

## Details Block

- `main_units_m_by_model`, `subagent_units_m_by_model`, `automated_units_m_by_model`: where the
  units went, in millions. These lists also tell which model families the account uses.
- `subagent_units_m_by_model_effort`: finds top-tier subagents that run at the highest effort.
- `subagents_by_type_model`: agent type, the model it really ran on, count, units. A read-only
  type such as `Explore` on a top-tier model is the clearest waste.
- `launches_by_type_model_effort`: what the main thread asked for. `-` means not passed.
- `limit_messages`: the wording of the limit messages. A "N-hour limit" is the short rolling
  window; a limit named after a model is that model's own weekly limit.

## Release Check Block

The report ends with a block of four lines. It does not depend on the periods. It is printed
also when there is one period only. `--json` carries the same facts under `release_check`.

- `last check`: the date of the newest recorded release check and how long ago it was, or `never`.
  "Newest" means the greatest recorded time, not the last line of the history file.
- `models in scan`: every model ID seen on a call in the scanned window. It covers main sessions,
  subagents and automated sessions. IDs are shown as the transcripts hold them.
- `not known`: IDs seen on calls made after the last check that the check did not list. `none`
  when there are no such IDs, and `-` when there is no check.
- `due`: `yes` or `no`, with the reason after `yes`. The first reason that applies wins:
  - `no check recorded`: there is no release check in the history.
  - `model not known at the last check: <ids>`: a model appeared that the last check did not know.
  - `last check <N> days ago`: the last check is 30 days old or older. The limit is
    `RELEASE_CHECK_DAYS` in `usage_report.py`.

Record a check with `--record-release-check NOTE`. The record keeps the IDs of the scan, plus any
IDs passed with `--models "id1,id2"`. A release check is not a rule change. `--cut auto` ignores it.

## Cautions

- **Workload.** Two periods never hold the same work. A fall in `units per day (M)` with a fall
  in `edits per day` is less work, not a saving. Prefer the per-edit rows.
- **Short periods.** A few days or a handful of sessions is noise. The skill's Step 2B sets the
  floor.
- **Limit wording.** A proxy or a client update can change how a limit is reported and how often
  the message repeats. When `limit_messages` differs between the periods, do not compare the
  counts.
- **Which limit.** When the message does not name the limit, ask the user to look at their usage
  page. If a single top-tier model's limit runs out and the main thread runs on that model,
  subagent routing helps little; the session model is the lever, and that is the user's choice.
- **Carryover.** Sessions that started before the change loaded the old rules. The report shows
  their later calls on a "carryover" line, outside "after"; they are not evidence about the new
  rules.
- **Release check.** The block knows only the models that appear in the local transcripts. A model
  that was released and never used here stays invisible. This is why the 30-day rule exists. A
  release check also reports what Anthropic claims, not what holds for this user's work. Test a
  claim against the report rows before a rule follows it.

## From Finding to Change

The last column names the part of `rules-template.md` that answers the finding on a first run.

| Finding | Change to propose | Starter-rules part |
|---|---|---|
| `model` missing on launches | Add or strengthen "pass `model` on every Agent call" | Delegate: the line above the table |
| Read-only agents on a top-tier model | Route `Explore`, research and doc fetches to Sonnet or Haiku | Delegate: the routing table |
| Top-tier implementers | Implement on Sonnet; keep the top tier for review of risky work | Delegate: the routing table |
| Top-tier subagents at the highest effort | Name a lower effort for routine top-tier subagents | Delegate: the `effort` column |
| High main-thread share with long shell or search runs | Lower the delegation threshold; name the work to delegate | Delegate: the first paragraph |
| Launches mostly alone in their message | Strengthen the wave rule; name the skills that run tasks one at a time | Parallelize |
| Many image reads, repeat reads or whole-file reads | Name the habit in the main-thread rules | Main-thread context |
| Sessions far above 400k context | Suggest `/compact` at task boundaries; offer a lower auto-compact window as a setting | Main-thread context: the last line |
| The release check finds a new or retired model, a price change that reorders the tiers, or changed guidance | Edit the affected rows of the model table in the rules | The model table |
| A rule is followed and nothing moved | Remove the rule | - |
