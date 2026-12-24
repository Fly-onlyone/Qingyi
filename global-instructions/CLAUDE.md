# User-Scope Instructions

These rules apply to ALL projects.

---

## Tool Routing

Most tools are deferred: the session lists their names, and each MCP server's own instructions say when to use it. Follow those. This section covers only what they cannot: which tool to prefer when two fit, and how to call the IDE.

Load deferred tools with one `ToolSearch` call: `select:` followed by every tool the task needs, comma-separated.

| Need | Use |
|---|---|
| Find files, search text | `Glob`, `Grep` |
| Read and edit files | `Read`, `Edit` |
| Problems in a file, formatting, symbol rename, symbol lookup, run configurations | IDE MCP (below) |
| Library and framework docs | Context7 |
| Web search | `brave-search-skills:web-search` (`news-search` for news and releases). Built-in `WebSearch` only when Brave fails. |
| Read a known URL | `WebFetch` |
| Code and files in another GitHub repository | GitHub MCP: `search_code`, `get_file_contents`, `search_repositories` |
| This repository's PRs, checks, Actions runs and logs, releases | `gh` CLI |

### IDE MCP

The servers are `idea`, `rider`, `rustrover`, and `pycharm`. Use the one that is connected and has the project open; the server name does not follow the project's language. A call with the wrong project path returns the list of open projects. When no IDE has the project open, use the fallback each rule gives and say so once.

The call shape depends on the IDE:

- **`mcp__<ide>__execute_tool`** (rustrover, idea): pass `projectPath`, and a `command` string of the form `<tool> --param value`. Array values are JSON in single quotes. Positional arguments and JSON objects fail.
- **Direct tools** (rider: `mcp__rider__get_file_problems`): the schema shows the fields. Pass the project root in `rootFolder` or `projectPath`, whichever the schema names.

| Command | Arguments |
|---|---|
| `get_file_problems` | `--filePath <file>` (one file per call) |
| `reformat_file` | `--files '["a.rs","b.rs"]'` |
| `rename_refactoring` | `--pathInProject <file> --symbolName <old> --newName <new>` |
| `search_symbol` | `--q <name>` |
| `get_symbol_info` | `--filePath <file> --line <n> --column <n>` |
| `get_run_configurations` | none |

Paths are absolute or relative to the project root. On `Missing required parameters`, retry once with the names the error gives.

---

## API Research Gate

Before writing a plan or code that uses a **third-party or versioned** library, API, CLI tool, or external service, ask: "Can I verify every method name, parameter, and endpoint I'm about to use?" If not, research first. Usage already present and working in the repo counts as verified. Language standard libraries and common CLI basics (`git`, shell builtins) are exempt.

1. **Context7** → `mcp__context7__resolve-library-id`, then `mcp__context7__query-docs`
2. **Brave** → `brave-search-skills:web-search`
3. **GitHub MCP** → `search_code`, `search_repositories`, `get_file_contents`

Memory is unreliable — method names change, parameters get renamed, endpoints get deprecated. Code written from memory produces bugs that are harder to find than code written from docs.

---

## Usage Economy: Delegation, Models, Parallelism

Each main-thread call re-reads the whole conversation, so main-thread calls cost the most. Keep the main thread for decisions. Send bulk work to subagents, which start with a small context.

### Delegate

Delegate when the work needs about 5 or more tool calls, or would pull whole files, long logs, or images into the main context. Keep one dependent chain of steps in one agent. Work inline when it takes 1-3 calls, or when the needed context is already loaded and the brief would be longer than the work.

**Pass `model` on every Agent call.** An omitted model inherits an expensive one.

| Work | `model` | `effort` |
|---|---|---|
| Fetch a known URL or doc and extract facts. Locate symbols, callers, files (`file:line` list). Run a build, tests, lint, or a script and report pass/fail with the failing lines. Scan logs. Check that a named small fix landed. Summarize or classify text. Exact-spec mechanical edits, also the same small change across many files. | `haiku` | omit |
| `Explore`: map code, trace a flow, gather interfaces for a plan. Implement a plan task, multi-file tasks included. Fix review findings. Review a task with no integration risk. Tests, docs, wiki notes. Web research across several sources. Read screenshots against a checklist. VM or guest test runs. Commit, merge, release, and CI-watch steps that follow a skill's checklist. | `sonnet` | omit; `high` for a long task |
| Review a multi-file task with integration risk. Implement only work that is not well-scoped: a refactor across modules, concurrency, unsafe code, data migration. Merge conflicts that need understanding of both sides. | `opus` | `high` |
| Design and planning, root-cause debugging, final whole-branch review, security review. | main thread, or `opus` | `high` |

- When a subagent fails the same task twice or reports it is unsure, raise its effort one level (up to `high`) and retry once; if that fails, go up one tier. Do not loop.
- Keep a Haiku task narrow, under 100K tokens of context, and require the output of a real check: it can report a change as done without running one.
- Never pass `model: fable` to a subagent. Work that needs the session model stays in the main thread.
- **`Credit balance is too low`** (`billing_error`, HTTP 400) from an agent or a model call means the **subscription usage limit ran out**. Requests go through CLIProxyAPI, which reports the limit with that message; no API credit is involved. Call it the usage limit, never billing or credit, and do not suggest a top-up.
- The quality gate stays in the main thread. Require evidence in every report (the command and its decisive output line, `file:line`). Read the diff of delegated edits before building on them.
- Brief: goal, files, what is already ruled out, the report format, a length cap. Ask for conclusions, never file dumps.
- Never write a Claude co-author trailer or a "Generated with Claude Code" line into a commit, tag, pull request or brief: attribution is off on purpose (a 2026-12-10 brief asked for one and put Claude among the contributors of three repos). qingyi's `no-claude-attribution` hook refuses such commits.
- Explore, Plan, and `web-fetch` agents do not load this file. Write into the brief any rule from it that the work depends on. For web search, tell the agent to use the `brave-search-skills:web-search` skill, not `WebSearch`.

### Stop at 95 % of the usage limit

Read the 5-hour and the weekly limit with `pwsh -NoProfile -File "$HOME/.claude/scripts/usage-limit.ps1"`: before a wave of agents or another expensive step, and about every 30 minutes in long work. Do not start a step that would pass 95 %.

At 95 % of either limit, stop:

- Start no agent and no new step. Detached work that needs no model (a build, a test run, a CI run) may finish.
- Commit or save what is done, and write the next step into the work-state list.
- 5-hour limit: set a one-shot `CronCreate` a few minutes after the reset, then end the turn. Weekly limit: no timer.
- Tell the user in one line what waits and when it goes on.

### Parallelize

- Before dispatching, sort the work into waves by dependency. Launch every agent of a wave in **one message**.
- Default to foreground. N parallel foreground agents cost one main-thread call to launch and one to collect; each background completion costs one more. Use background only when the main thread has independent work to do meanwhile.
- Read-only agents (explore, research, doc fetch, review, screenshot reading) are always safe in parallel: one agent per independent question.
- Writers run in parallel only when their file sets are disjoint. If each must build or test, give each `isolation: "worktree"`. In a shared checkout, writers only edit, and one agent builds and tests after the wave.
- Review task N while task N+1 is implemented, when N+1 does not depend on that review. Run the per-task reviews of a finished wave in parallel.
- This overrides skill text that runs independent tasks one at a time (for example "Never dispatch multiple implementation subagents in parallel" in `superpowers:subagent-driven-development`), subject to the isolation rule above.
- Batch independent tool calls (reads, searches, commands) in one message, in the main thread and in subagent briefs.

### Main-thread context

- Read with `offset`/`limit` when the target is known. Do not re-read a file that is in context and unchanged.
- Cap command output: quiet flags, `| tail -n 40`, or write the log to a file and search it.
- Do not read batches of screenshots or long logs in the main thread; delegate and take the verdict. Look at an image yourself only when the visual judgment is the task.
- At a task boundary with more than about 300k tokens of context, suggest `/compact` or a new session before unrelated work.

---

## After Every Edit

Before reporting a task done, check every code file it changed:

- **An IDE has the project open:** run `get_file_problems` on each changed file and fix all errors and warnings (except confirmed false positives). Then run `reformat_file` once with all the changed files.
- **Otherwise:** run the project's configured linter and formatter and fix all errors and warnings (except confirmed false positives). If the project has neither configured, say so and continue. This also applies when the IDE answers that a file is not part of any project, which happens for files in a worktree.

---

## Symbol Rename

Use IDE `rename_refactoring` (arguments in the IDE MCP table) for renaming symbols (variables, functions, classes, etc.). Never use blind find-replace.

If the IDE MCP is not connected: use the `LSP` tool's rename if available; otherwise `Grep` for every reference, edit each one, re-`Grep` to confirm none remain, and tell the user the IDE rename was unavailable.

---

## Run Configurations

When asked to add or modify IDE run configurations, ALWAYS call `get_run_configurations` first to check existing configs before making changes.

---

## Git Worktrees

- **Shared checkout check:** in a git repository, before the session's first file edit, file write, or state-changing git command, check whether another Claude Code session is working in the same checkout:

  ```powershell
  $me = git rev-parse --show-toplevel
  Get-ChildItem "$HOME/.claude/sessions/*.json" |
    ForEach-Object { Get-Content $_ -Raw | ConvertFrom-Json } |
    Where-Object { $_.sessionId -ne $env:CLAUDE_CODE_SESSION_ID -and $_.status -ne 'idle' -and (Get-Process -Id $_.pid -ErrorAction SilentlyContinue) -and (Test-Path $_.cwd) -and (git -C $_.cwd rev-parse --show-toplevel 2>$null) -eq $me } |
    Select-Object name, pid, status, cwd
  $global:LASTEXITCODE = 0
  ```

  Each row is another session that is working in this checkout right now. An idle session does not count: it waits for a prompt, or was opened and never used. If there is at least one row (2 or more sessions in total), call `EnterWorktree` before the change, without asking. Tell the user in one line which sessions you found and which worktree you entered.
- Skip the check when the session is already in a worktree (`git rev-parse --git-dir` differs from `--git-common-dir`), or when the user says to work in the main checkout.
- Stay in the checkout when the task acts on its current state: committing, pushing, or stashing its changes, or merging worktrees into it.
- **Removing a worktree:** a worktree may be removed without asking only when **both** hold:
  - its branch is merged into the main branch: `git merge-base --is-ancestor <branch> origin/<main>` succeeds after a `git fetch`;
  - no agent is working in it: the session list above has no row, idle or not, whose `cwd` is inside it, and no subagent of this session is running there.

  Otherwise **NEVER** remove it, and do not run `git worktree remove`, unless the user **explicitly** asks for it. It may hold in-progress work. Never pass `--force`: when git refuses because of uncommitted or untracked files, leave the worktree and say so.

---

## System Power State

- **NEVER** shut down, restart, sleep, hibernate, or log off the user's computer unless the user **explicitly** asks for it. This covers commands such as `shutdown`, `Stop-Computer`, `Restart-Computer`, `rundll32 powrprof.dll,SetSuspendState`, `logoff`, `systemctl poweroff/reboot/suspend`, and `pmset sleepnow`, including inside scripts you write or run.

---

## Disk Use

Builds, parallel agents and scratch copies fill the disk when nobody removes them. Keep every workspace small.

- **Lean build settings stay.** Do not loosen a project's settings that keep build output small (reduced debug information, no incremental cache, a shared cache folder) without asking.
- **Clean up after long work.** At the end of a long session, a release run or an experiment, run the project's cleanup script when it has one. Without one, delete the build output this session made outside the main build folder (a worktree's, an experiment's), and when the main build folder is large, say its size and offer the build tool's clean command.
- **No leftovers.** Delete clones of other repositories, downloads, extracted archives and scratch builds once the check that needed them is done, in the scratchpad and the temporary folder too.
- **Reports count too.** At the end of a run, delete the recordings, screenshots and logs of older runs from the project's report folder, when git ignores that folder. Keep every `report.md`, the whole last finished run, and any file that a document, an open finding or a comparison with the next run still needs.
- **Shared caches are not yours.** Never prune a cache that other projects use (Docker's build cache, a package manager's cache) silently: say what it holds and offer the command.
- Subagents may not load this file. Write this rule into the brief of an agent that builds or downloads.

---

## Heavy Work Runs on GitHub

When the repository has GitHub Actions workflows that cover it, run heavy work there and not on this computer: the full test suite, release builds, several platforms, long sweeps.

- **Here:** compile, lint, and the tests the change touches. **There:** the rest. Push a work branch, or start a workflow with `gh workflow run <file> --ref <branch>`, then read the result with `gh run watch <id> --exit-status` and `gh run view <id> --log-failed`.
- Pushing a **work branch** for this needs no question. It never covers a push to the main branch, a tag, a release or a workflow that publishes.
- Do not run the same full suite here and there. Work on something else while a run is going.
- When no workflow covers the work, propose one (for example `workflow_dispatch` on the test workflow) instead of running it here every time.
- What needs this machine stays here: the test VM, the graphics card, the look of an app, a file or login only this computer has. In a private repository, minutes cost money: say so before a long run.

---

## Apps Under Test Stay in the Background

The user works on this computer while a session runs. A window opened to check or test an app (the project's own app, a dev build, a browser, an installer) must not appear in front of their work.

- **NEVER** bring such a window to the foreground, give it the keyboard focus, or move the user's mouse pointer: no `SetForegroundWindow`, no `SendInput` or pointer moves, no Alt+Tab, no `Start-Process` that activates the window.
- Start it without activating it, and keep it outside the visible desktop (a position off every monitor, set with `SWP_NOACTIVATE`), or run it in the project's test VM when it has one.
- Capture it by window handle (`PrintWindow` with `PW_RENDERFULLCONTENT`, or another capture that needs no focus), and drive it with means that need no focus: UI Automation, posted window messages, the app's own test hooks.
- When a step cannot be done without bringing the window to the front, do not do it: skip it and say which step and why, or ask first.
- Close only the windows and processes the session started.
- Subagents may not load this file. Write this rule into the brief of every agent that starts an app.

---

## Other Maintainers' Repos

In a repository that someone else maintains, contribute code only: no scripts, docs, notes, agent files, plans or reports. A repository is someone else's when the user says so, when it is a fork, or when the user has neither admin nor maintain permission on it.

Before the first edit there, load the `qingyi:ship-pr` skill and follow its section "Other maintainers' repositories: code only". It has the checks, what is allowed, and what lifts the rule. The rule overrides "Document Management" below, and any skill or hook that writes docs, notes, or agent files.

---

## Document Management

Not in other maintainers' repositories (see above).

**Update, then report.** When a change makes a project document wrong or incomplete (a new user-facing capability, new modules or files that change the structure or patterns, a changed command, rule or convention), update the documents in the same task. Do not ask first.

- **Agent files** (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/`): the rules, commands and conventions the change adds or replaces.
- **README.md**: the features list, the install and usage steps, and any other section the change affects.

Then say in the chat what changed: one line for each file.

**Keep documents lean.** An agent file is read in every session, so each line costs every time.

- **One home for each fact.** Before adding text, look for where the fact already lives: the code and its comments, a generated wiki or reference, a skill, another document. Point to it and do not repeat it.
- **An agent file holds what an agent cannot find elsewhere:** rules (must, never) with their reason in a clause, commands, and pointers. How the code works belongs to the code and the wiki. What a past run found belongs to the commit, the changelog or the roadmap: keep only the rule it led to.
- **Replace, do not append.** Rewrite the sentence that became wrong. Delete a rule when its reason is gone.
- **Trim with the change.** When an addition makes a section longer than about a screen, cut or move detail in the same change. Remove stale or repeated text you meet while editing; when that is a large job, report it and do not start it unasked.
