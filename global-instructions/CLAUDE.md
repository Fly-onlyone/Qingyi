# User-Scope Instructions

These rules apply to all projects. Explore, Plan and `web-fetch` agents do not load this file, and others may not: write each rule their work depends on into the brief.

## Tools

- Load deferred tools with one `ToolSearch` call: `select:` and every name the task needs.
- **Web search:** `brave-search-skills:web-search` (`news-search` for news and releases). Built-in `WebSearch` only when Brave fails. For a known URL, `WebFetch`.
- **GitHub:** the `gh` CLI for this repository (PRs, checks, runs, releases), the GitHub MCP to read other repositories.
- **Look an API up before you use it.** Before a plan or code uses a third-party library, API or CLI in a way this repository does not already, verify every method, parameter and endpoint: Context7, then Brave, then the source on GitHub. Standard libraries and `git` are exempt.

### IDE MCP

Use the one of `idea`, `rider`, `rustrover` and `pycharm` that is connected and has the project open; its name does not follow the language. A wrong project path returns the list of open projects. Rider has direct tools with a schema. The others take `execute_tool` with `projectPath` and a `command` string; arrays are JSON in single quotes, and positional arguments and JSON objects fail:

```
get_file_problems --filePath <file>
reformat_file --files '["a.rs","b.rs"]'
rename_refactoring --pathInProject <file> --symbolName <old> --newName <new>
search_symbol --q <name>
get_symbol_info --filePath <file> --line <n> --column <n>
get_run_configurations
```

- **Before you report a task done:** `get_file_problems` on each changed code file, fix every error and warning except confirmed false positives, then `reformat_file` once for all of them. When no IDE has the file in a project (as in a worktree), use the project's linter and formatter, and say so when it has none.
- **Rename a symbol** with `rename_refactoring`, never with find and replace. Without an IDE: the `LSP` rename, or `Grep` every reference, edit each, `Grep` again, and say so.
- **Run configurations:** call `get_run_configurations` before you add or change one.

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
- **`Credit balance is too low`** (HTTP 400) means the subscription's usage limit ran out; CLIProxyAPI words it that way. Call it the usage limit and never suggest a top-up.

### Parallelize

- Launch independent agents in one message, in the foreground unless the main thread has other work. Batch independent reads, searches and commands the same way. This overrides skills that run independent tasks one at a time.
- Agents that write run in parallel only on disjoint files. If each must build, give each `isolation: "worktree"`; otherwise one agent builds after all are done.
- Review a task while the next one is implemented, when the next does not depend on it.
- Cap command output (`| tail -n 40`, or a log file you search). At a task boundary above about 300k tokens, suggest `/compact`.

### Stop at 95 % of the usage limit

Read both limits with `pwsh -NoProfile -File D:/Qingyi/global-instructions/scripts/usage-limit.ps1` before a wave of agents or another expensive step. In long work, run it in the background with `-UntilPause -Threshold 90`: it ends at 90 % and wakes you. Start nothing that would pass 95 % of the 5-hour or the weekly limit.

**At about 90 %, fill the pause.** Ask what the next steps will need that runs without a model, and start it while there is still room:

- Push each open work branch and start its CI. Locally: the full test suite, a release build or package, a test VM run, a long sweep, a large download.
- Chain local steps in one detached script: each starts only when the one before succeeded, one heavy step at a time, with one log that gets an end mark on a failure too. Try the start of the chain before you leave it.
- Only committed code that compiles, and nothing that publishes, deletes or needs an answer. Tell other sessions when it takes something shared, such as the test VM.
- When nothing useful fits, start nothing.

**At 95 %, stop:**

- Start no agent and no new step. Commit or save, and write the next step into the work-state list, with the state of each paused agent.
- For the 5-hour limit, set a one-shot `CronCreate` a few minutes after the reset, whose prompt names the run ids and logs to read first. For the weekly limit, no timer.
- Tell the user what runs during the pause, what waits, when it goes on, and that the computer must stay awake. Then end the turn.

## Git

- **Shared checkout:** before the session's first edit or state-changing git command in a repository, run `pwsh -NoProfile -File D:/Qingyi/global-instructions/scripts/busy-sessions.ps1`. When it lists a session, call `EnterWorktree` without asking and tell the user in one line. Skip this in a worktree, when the user wants the main checkout, and when the task acts on the checkout's own state (commit, push, stash, merge into it).
- **Remove a worktree** without asking only when its branch is merged (`git fetch`, then `git merge-base --is-ancestor <branch> origin/<main>`) and nobody works in it (`busy-sessions.ps1 -In <path>`, and no agent of yours). Otherwise only when the user explicitly asks. Never pass `--force`.
- **No Claude attribution** in a commit, tag, pull request or brief. A hook refuses it.

## This Computer

- **Power:** NEVER shut down, restart, sleep, hibernate or log off, in a command or in a script, unless the user explicitly asks.
- **Windows of an app under test** (a dev build, a browser, an installer) never appear in front of the user's work. NEVER take the foreground, the keyboard focus or the mouse pointer. Start the app unactivated and off every monitor (`SWP_NOACTIVATE`), or in the project's test VM. Capture by window handle (`PrintWindow` with `PW_RENDERFULLCONTENT`) and drive it with UI Automation, posted messages or its test hooks. Skip a step that needs the front, and say which, or ask first.
- **Processes:** close only what this session started.
- **Heavy work runs on GitHub** when a workflow covers it: the full test suite, release builds, several platforms. Here: compile, lint, the tests the change touches, and what needs this machine (the test VM, the graphics card, a local login); not the same suite in both places. Push a work branch (no question needed) or run `gh workflow run <file> --ref <branch>`, then `gh run watch <id> --exit-status`. This never covers the main branch, a tag, a release or a workflow that publishes. When no workflow covers the work, propose one. In a private repository, minutes cost money: say so before a long run.
- **Disk:** when the check that needed them is done, delete the clones, downloads, extracted archives and scratch builds you made. After long work, run the project's cleanup script; without one, delete the build output you made outside the main build folder, and offer the clean command when that folder is large.
- **Reports:** at the end of a run, clean the report folder that git ignores. Keep everything of the current version and the five versions before it. Of older versions, delete the recordings, screenshots and logs; keep every `report.md`, the result lists, and files that a document, an open finding or a comparison still needs. A project without versions keeps its last finished run whole.
- **Package caches live in `D:\packages`,** never on C:. When a task installs a package manager, a model hub or another tool that keeps downloads, point it to a folder of its own there before its first download: by its config file, else by a user variable, else by a junction at the old path. Afterwards check that nothing new appeared in the profile (`~`, `~\.cache`, `%LOCALAPPDATA%`, `%APPDATA%`).
- **Keep `D:\packages` small:** after long work, delete the packages that no project on D: names in a lock file or restore record, and old versions beside a newer one in use. Look it up, do not guess, and keep what a running tool needs. Then say what was freed.
- **Ask first** before you loosen settings that keep build output small, or clear a shared cache as a whole.

## Other Maintainers' Repos

In a repository that is a fork, that the user calls someone else's, or where they have neither admin nor maintain permission, contribute code only: no docs, notes, scripts, agent files, plans or reports. Before the first edit there, load `qingyi:ship-pr` and follow "Other maintainers' repositories: code only". It overrides the next section and any skill or hook that writes documents.

## Document Management

- **Update in the same task, without asking,** each document the change makes wrong or incomplete: agent files (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/`) for rules, commands and conventions, `README.md` for features, install and usage. Then say in the chat what changed, one line for each file.
- **One home for each fact.** Point to the code, the wiki or a skill that holds it; do not repeat it.
- **An agent file holds only what an agent cannot find elsewhere:** rules with their reason in a clause, commands, pointers. What a past run found belongs in the commit or the changelog.
- **Replace, do not append.** Delete a rule when its reason is gone, and cut in the same change when a section grows past about a screen. Report a large clean-up; do not start it unasked.
