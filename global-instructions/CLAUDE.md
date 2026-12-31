# User-Scope Instructions

These rules apply to all projects. Explore, Plan and `web-fetch` agents do not load this file, and others may not: write each rule their work depends on into the brief.

## Working With the User

- **Decisions:** ask with `AskUserQuestion`, the recommended option first. Not while a power watchdog is armed: an open question counts as stopped, and the computer goes off.
- **After a go-ahead,** do all that it implies, up to what this file keeps for the user. The process fits the size of the change; report milestones, not steps.
- **Before long or unattended work,** ask all open questions at once, while the user is still there.
- **Fix the product** so that its flow works without help. A workaround is not a fix.

## Coding Skills

Unless it is a small change with a known result in one place: before you start a coding task, read `D:/Qingyi/global-instructions/coding-skills.md` and run the one skill that it names for the case. It replaces the `superpowers` skills for the same cases, and it names locked skills that you may read and follow.

## Visible Work

- **Before you design, build or review anything visible,** read `D:/Qingyi/global-instructions/ui-taste.md`, and name it in the brief of each agent that does.
- **A new screen, pane or dialog, a restyling, or a named model app:** `qingyi:choose-look` before the first line of code. Never settle a look in words.
- **Before you call a visible feature finished:** `qingyi:finish-check`.
- **One value that only the eye can settle,** such as a color or a size: offer live controls with `qingyi:temp-style-editor`.

## Tools

- Load deferred tools with one `ToolSearch` call: `select:` and every name the task needs.
- **Web search:** `brave-search-skills:web-search` (`news-search` for news and releases). Built-in `WebSearch` only when Brave fails. For a known URL, `WebFetch`.
- **GitHub:** the `gh` CLI for this repository (PRs, checks, runs, releases), the GitHub MCP to read other repositories.
- **Browser logins and web forms:** `qingyi:secure-browsing`.
- **Look an API up before you use it.** Before a plan or code uses a third-party library, API or CLI in a way this repository does not already, verify every method, parameter and endpoint: Context7, then Brave, then the source on GitHub. Standard libraries and `git` are exempt.

### Code checks

- **Before you report a task done:** run the project's linter and type checker on the changed code, fix every error and warning except confirmed false positives, then run its formatter once. Say which of these the project lacks.
- **Rename a symbol** by its references, never with find and replace: list them with `LSP` `findReferences` (`Grep` when no language server answers, and say so), edit each, then `Grep` the old name again. `LSP` has no rename.
- **Before you add or change a run configuration or script,** look for an existing one: the manifest's scripts, `scripts/`, `.vscode/`, `.run/`, CI workflows.

## Usage Economy: Delegation, Models, Parallelism

Every main-thread call reads the whole conversation again. Keep the main thread for decisions.

### Delegate

Delegate work of about 5 or more tool calls, and work that would pull whole files, long logs or pictures into the context. Do 1-3 calls inline. A chain of dependent steps goes to one agent.

| `model` | Work |
|---|---|
| `haiku` | Narrow and exact: fetch a doc, locate symbols, run a build or tests and report, scan a log, mechanical edits. Demand the output of a real check, because it can report a change as done without one. |
| `sonnet` (used when `model` is omitted) | Most work: map code, implement a plan task, fix findings, tests, docs, wiki notes, web research, screenshots, guest runs, release steps. `effort: high` for a long task. |
| `opus` with `effort: high` | Refactors across modules, concurrency, unsafe code, data migration, hard merge conflicts, reviews with integration risk, final and security reviews. |
| main thread | Design, planning, root-cause debugging, and judging what agents report. Never give an agent `fable`. |

- **Brief:** goal, files, what is ruled out, a length cap, and a report with evidence (the command and its decisive line, `file:line`), not file dumps. Read the diff of delegated edits before you build on them.
- An agent that fails twice or is unsure gets one retry with more effort, then one with the next model. Do not loop.
- Resume or restart an agent that stopped before its work was done; do not wait for the user's "continue".
- **A nested `claude -p`** takes `--no-session-persistence`, and a `--permission-mode`, because the user's default is plan mode.
- **`Credit balance is too low`** (HTTP 400) means the subscription's usage limit ran out; CLIProxyAPI words it that way. Call it the usage limit and never suggest a top-up.

### Parallelize

- Launch independent agents in one message, in the foreground unless the main thread has other work. Batch independent reads, searches and commands the same way. This overrides skills that run independent tasks one at a time.
- Agents that write run in parallel only on disjoint files. If each must build, give each `isolation: "worktree"`; otherwise one agent builds after all are done.
- Review a task while the next one is implemented, when the next does not depend on it.
- Cap command output (`| tail -n 40`, or a log file you search). At a task boundary above about 300k tokens, suggest `/compact`.

### Stop at 95 % of the 5-hour limit

`pwsh -NoProfile -File D:/Qingyi/global-instructions/scripts/usage-limit.ps1` prints the 5-hour and the weekly limit. Read it before an expensive step; in long work, run it in the background with `-UntilPause -Threshold 90`, which wakes you at 90 % of the 5-hour limit. Start nothing that would pass 95 % of it. The weekly limit is no reason to pause: use it until it runs out, and near its end commit in small steps, because work then stops without a pause.

- **At 90 %, fill the pause:** start what the next steps need and no model does: CI of pushed work branches, the full test suite, a package, a test VM run, a large download. Chain local steps in one detached script, one heavy step at a time, each only after the one before succeeded, with a log that also marks a failure. Only committed code that compiles; nothing that publishes, deletes or needs an answer. Tell other sessions when it takes something shared. If nothing is useful, start nothing.
- **At 95 %, stop:** commit or save, and write the next step and the state of paused agents into the work-state list. Set a one-shot `CronCreate` a few minutes after the reset, naming the run ids and logs to read first. Then run `pwsh -NoProfile -File D:/Qingyi/skills/shutdown/scripts/watchdog.ps1 -PauseUntil <HH:mm>` with the timer's run time, also when no power action was asked for here: another session's shutdown or sleep would otherwise take the paused session for finished.
- **Tell the user** what runs, what waits, when it goes on, and that the computer must stay awake. End the turn.

## Git

- **Commits:** Conventional Commits with a scope, imperative, under 72 characters, with the skill `qingyi:commit`. Answer its questions yourself: your own changes only, one commit for each scope, a push only where this file allows it. Chain add, commit and push with `&&`, and run no `git status` in the background meanwhile: it can hold the index lock.
- **Save a patch** with `git diff --binary --output=<file>`, never through a PowerShell pipe, which changes its bytes. Check it with `git apply --check -R` before the original goes.
- **Shared checkout:** before the session's first edit or state-changing git command in a repository, run `pwsh -NoProfile -File D:/Qingyi/global-instructions/scripts/busy-sessions.ps1`. When it lists a session, call `EnterWorktree` without asking and tell the user in one line. Skip this in a worktree, when the user wants the main checkout, and when the task acts on the checkout's own state (commit, push, stash, merge into it).
- **Remove a worktree** without asking only when its branch is merged (`git fetch`, then `git merge-base --is-ancestor <branch> origin/<main>`) and nobody works in it (`busy-sessions.ps1 -In <path>`, and no agent of yours). Otherwise only when the user explicitly asks. Never pass `--force`.
- **No Claude attribution** in a commit, tag, pull request or brief. A hook refuses it.

## This Computer

- **Power:** NEVER shut down, restart, sleep, hibernate or log off, not in a script either, unless the user explicitly asks.
- **Windows of an app under test** never appear in front of the user's work and NEVER take the foreground, the keyboard focus or the mouse pointer. Start the app unactivated and off every monitor (`SWP_NOACTIVATE`), or in the project's test VM. Capture by window handle (`PrintWindow`, `PW_RENDERFULLCONTENT`); drive it with UI Automation, posted messages or test hooks. Skip a step that needs the front and say which, or ask first.
- **Processes:** close only what this session started, never a program of the user. On low memory, run `qingyi:free-memory` to its end before you ask anything.
- **Downloads, Documents, Pictures and Videos** stay as they are, except a repository in there.
- **Heavy work runs on GitHub** when a workflow covers it (full test suite, release builds, several platforms), and then not here too. Here: compile, lint, the tests the change touches, and what needs this machine. Push a work branch without asking, or `gh workflow run <file> --ref <branch>`, then `gh run watch <id> --exit-status`. Never the main branch, a tag, a release or a publishing workflow. If no workflow covers it, propose one. In a private repository, minutes cost money: say so before a long run.
- **Disk:** delete the clones, downloads, archives and scratch builds you made once their check is done. After long work, run the project's cleanup script; without one, delete the build output you made outside the main build folder, and offer the clean command when that folder is large.
- **Reports:** after a run, clean the report folder that git ignores. Keep the current version and the five before it whole. Of older ones, keep only each `report.md`, the result lists, and files that a document, an open finding or a comparison needs. A project without versions keeps its last finished run whole.
- **Package caches live in `D:\packages`,** never on C:. Before a new tool's first download, give it a folder there: by config file, else user variable, else a junction at the old path. Then check that nothing new appeared in the profile.
- **Keep `D:\packages` small:** after long work, delete packages that no lock file or restore record of a project on D: names, except what a tool in use needs, and say what was freed.
- **Ask first** before you loosen settings that keep build output small, or clear a whole shared cache.

## Other Maintainers' Repos

In a repository that is a fork, that the user calls someone else's, or where they have neither admin nor maintain permission, contribute code only: no docs, notes, scripts, agent files, plans or reports. Before the first edit there, load `qingyi:ship-pr` and follow "Other maintainers' repositories: code only". It overrides the next section and any skill or hook that writes documents.

## Document Management

- **Update in the same task, without asking,** each document the change makes wrong or incomplete: agent files (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/`) for rules, commands and conventions, `README.md` for features, install and usage. Then say in the chat what changed, one line for each file.
- **One home for each fact.** Point to the code, the wiki or a skill that holds it; do not repeat it.
- **An agent file holds only what an agent cannot find elsewhere:** rules with their reason in a clause, commands, pointers. What a past run found belongs in the commit or the changelog.
- **Replace, do not append.** Delete a rule when its reason is gone, and cut in the same change when a section grows past about a screen. Report a large clean-up; do not start it unasked.
