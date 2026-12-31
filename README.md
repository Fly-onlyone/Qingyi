# Qingyi

> Claude Code plugin for project initialization and reusable skills.

![version](https://img.shields.io/badge/version-7.0.0-blue)
![license](https://img.shields.io/badge/license-GPL--3.0-green)

## Features

- **`/qingyi:project-init` command** — Writes or cleans up `CLAUDE.md` and `.claude/rules/`: only commands, rules and pointers an agent cannot find by itself.
  - **A new project** gets one short `CLAUDE.md`, and a path-scoped rules file only where part of the code needs its own rules.
  - **Existing files** are checked for dead commands and links, repeated facts, leftover text of the old templates and missing lines; nothing changes without your approval.
  - Takes commands from the project's build files, scripts and CI workflows, never from the project type alone.
- **Reusable skills** (auto-discovered by Claude Code):
  - `choose-look` — Before a visible feature is built: two or three versions that differ in structure, in the running app and side by side on one page, or a picture-by-picture comparison with a model app that you named; what you choose is written down as a picture and a list that the builder and the reviewer read
  - `clean-vm-test` — Install a Windows package into a clean Hyper-V guest, drive it by keyboard and mouse, check the app's log after every case, hunt for bugs beyond the scripted cases, make room for the guest on a host that is short of memory without closing or asking for anything, keep screenshots and a recording, and publish the report as a Claude Artifact
  - `commit` — Conventional commits (asks before push)
  - `commit-push` — Autonomous commit + push
  - `merge-worktree` — Merge and clean up git worktrees (auto-commits dirty WIP)
  - `merge-worktree-no-commit` — Land worktree changes via stash, leaving WIP uncommitted
  - `watch-merge-worktree` — Watch the other Claude Code sessions working in worktrees, relay what they need from you, and run `merge-worktree` once all are done, with an optional shutdown, sleep or hibernation after the merge
  - `fetch-notion-tasks` — Notion task retrieval, description rewriting, and parallel execution across one worktree per task
  - `finish-check` — Before a visible feature is called finished: a fixed list of states and places, a second agent that looks at the pictures, a list of what was left out, and one page of numbered pictures with a comment box under each, so that you comment once; a script refuses the page while something is open. Reads your own rules for looks from a taste file when you have one
  - `free-memory` — When a build, a test, a guest or a background task runs short of memory, solve it without the user: find which limit was hit, make the job smaller, give up what the session itself holds, trim working sets (nothing is closed), wait and try again; asking the user to close a program is the last step
  - `remove-deadcode` — Systematic dead-code detection
  - `rewrite-history` — Edit old commit messages via `git-filter-repo`
  - `secure-browsing` — Do web tasks in one hardened Playwright Firefox (Betterfox, its Optional Hardening, uBlock Origin) on a profile of its own that keeps logins; every start updates Playwright's Firefox, Betterfox and uBlock Origin to their newest versions, and the user logs in themselves
  - `sentry-deploy` — Deploy and configure Sentry error tracking with privacy-first defaults (no end-user PII unless opted in)
  - `setup-permission` — Generate Claude Code permission rules
  - `ship-release` — Find what the repository ships (a Windows app, website, web application, library, plugin or extension, container, GitHub Action, command-line tool or mobile app, or several of them) and load the instructions for those kinds only; land every worktree, bump the version, prove each output the way its kind needs (a Windows app in a clean guest, a website at several widths, a library in the projects that use it), with a test for each bug the previous release let through; bring the docs up to date in the released commit (a script lists text that still names the old version and pictures older than the app), publish, check the published thing itself, and optionally shut down, sleep or hibernate at the end
  - `shutdown` — Shut down the computer when the work is over, only once no other session still works, with a Windows countdown first, and a watchdog that acts when the session stops at a usage limit: it keeps the machine awake until it has acted, and ends when the machine was put to sleep meanwhile; it can hold the action back until a time ("not before 22:00"), and waits for a session that pauses until its limit resets
  - `sleep` — Sleep or hibernate the computer when the work is over, with a notice and a wait first, and a watchdog that acts when the session stops at a usage limit: it keeps the machine awake until it has acted, and ends when the machine was put to sleep meanwhile; it can hold the action back until a time ("not before 22:00"), and waits for a session that pauses until its limit resets
  - `ship-pr` — Take finished work to a pull request a maintainer can merge: find out first whether the account may push, needs a fork or can only hand over a patch in a comment, cut the work into reviewable parts, review, validate and prove each branch on its own (pictures for what shows, a failing test and a log for what does not, the rendered page for docs), publish with an honest description, then follow review bots, maintainer replies, CI and stale warnings until it is merged or closed, and optionally shut down, sleep or hibernate at the end of the run
  - `temp-style-editor` — Throwaway in-app controls to choose a style by eye, auto-saved so a restart keeps the tuning, then bake it in and remove every trace
  - `tool-review` — Measure from the local session transcripts how Claude Code picks and calls its tools (ToolSearch, MCP servers, IDE commands, web search, GitHub, subagent briefs), check the tool rules in the global `CLAUDE.md` against those numbers and the live tools, compare before and after the last rule change, and propose rule edits
  - `usage-review` — Measure Claude Code usage from the local session transcripts (model mix, main-thread context, delegation, parallel subagents, usage-limit messages), compare before and after the last rule change, and propose edits to the usage rules in the global `CLAUDE.md`; a first run takes a baseline and offers starter rules, and when a new model shows up or the last check is a month old, it compares the model table in the rules with Anthropic's current model pages
- **Hook** (active whenever the plugin is enabled):
  - `no-claude-attribution` — Refuses a commit, tag, merge or pull request (Bash, PowerShell or a GitHub MCP tool) whose text or `-F` message file carries Claude's co-author trailer or a "Generated with Claude Code" line, in subagents too. The `attribution` setting only stops Claude Code from adding these lines itself; a model can still write them from habit or into a subagent's brief

## Requirements

### Core

- **Claude Code** (CLI, desktop app, or IDE extension)
- **Git** — used by the commit, worktree, and history skills

All features are platform-agnostic, except the skills whose row below names Windows.

### Per-Skill Dependencies

Install only what the skills you use need.

| Skill                                     | Requires                                                                                             |
|-------------------------------------------|------------------------------------------------------------------------------------------------------|
| `rewrite-history`                         | `git-filter-repo` (`pip install git-filter-repo`)                                                    |
| `secure-browsing`                         | `uv` (it brings Python, Playwright and Playwright's Firefox); network access to PyPI, the Playwright CDN, GitHub and addons.mozilla.org, because every start checks for updates |
| `fetch-notion-tasks`                      | Notion MCP server                                                                                    |
| `sentry-deploy`                           | Sentry MCP server; Context7 MCP (SDK docs lookup)                                                    |
| `remove-deadcode`                         | Optional per language: `vulture` (Python), `knip` (TypeScript/JS)                                    |
| `temp-style-editor`                       | None; uses the project's own UI stack                                                                |
| `tool-review`                             | Python 3.11 or newer (no packages); reads `~/.claude/projects` and the server names in `~/.claude.json`, and keeps its history in `~/.qingyi/tool-review` |
| `usage-review`                            | Python 3.11 or newer (no packages); reads `~/.claude/projects` and keeps its history in `~/.qingyi/usage-review`; web access only for the model release check |
| `watch-merge-worktree`                    | Git; PowerShell 7 (`pwsh`) and bash for its scripts (Git Bash on Windows); for the power action, the `sleep` or `shutdown` needs |
| `ship-pr`                                 | Git; GitHub CLI (`gh`), logged in; PowerShell 7 (`pwsh`) for its status script; for proof in a guest, the `clean-vm-test` needs; for a patch in a comment, the `secure-browsing` needs; for the power action, the `sleep` or `shutdown` needs |
| `ship-release`                            | Git; GitHub CLI (`gh`); PowerShell 7 (`pwsh`); the `watch-merge-worktree` scripts' needs; the tools of what the project ships (a browser, Docker, a registry's command, `adb`); for a guest test, the `clean-vm-test` needs; for the power action, the `sleep` or `shutdown` needs |
| `sleep`, `shutdown`                       | Windows; PowerShell 7 (`pwsh`)                                                                       |
| `free-memory`                             | For its script: Windows; PowerShell 7 (`pwsh`). The steps themselves apply on any system              |
| `choose-look`, `finish-check`             | Python 3.11 or newer (no packages); for the capture scripts: Windows and PowerShell 7 (`pwsh`); for web pages, a headless browser such as Playwright's |
| `clean-vm-test`                           | Windows host with Hyper-V; account in "Hyper-V Administrators"; Windows ADK (`oscdimg`); optional `ffmpeg` |
| `commit`, `commit-push`, `merge-worktree`, `merge-worktree-no-commit`, `setup-permission` | Git only                                                     |
| `no-claude-attribution` hook              | Node.js (`node` on the PATH); without it the hook fails open and every commit goes through          |

## Installation

Qingyi is distributed as a Claude Code plugin marketplace. The marketplace and the plugin are both named `qingyi`, so the plugin ID is `qingyi@qingyi`. No clone is needed.

### Option A: In a Claude Code session

Add the marketplace from GitHub:

```
/plugin marketplace add Fly-onlyone/Qingyi
```

Then open the plugin's details, review what it adds, and choose an install scope:

```
/plugin install qingyi@qingyi
```

In the desktop app's Code tab, you can instead click **+** next to the prompt box, select **Add plugins**, and pick `qingyi` after adding the marketplace.

### Option B: From your shell

```bash
claude plugin marketplace add Fly-onlyone/Qingyi
claude plugin install qingyi@qingyi
```

On Claude Code v2.1.292 or later, one command does both:

```bash
claude plugin install qingyi --marketplace Fly-onlyone/Qingyi
```

The shell install uses user scope (every project on this machine) by default. Pass `--scope project` or `--scope local` to change it.

### Option C: From a local clone (for development)

```bash
git clone https://github.com/Fly-onlyone/Qingyi.git
cd Qingyi
claude plugin marketplace add ./
claude plugin install qingyi@qingyi
```

The `scripts/install.sh` (Linux/macOS) and `scripts\install.bat` (Windows) scripts run the same commands from the repository root.

> **Note:** The install scripts also delete `~/.claude/plugins/cache`. This clears the cache for all plugins, not only Qingyi.

To try local edits for one session without installing, start Claude Code with `claude --plugin-dir ./`.

### Load and verify

A plugin installed from the shell loads the next time you start Claude Code. In a session that is already open, run `/reload-plugins`.

To confirm the install:

- Type `/qingyi:` in a session to list the plugin's command and skills.
- Or run `claude plugin list` in your shell.

Then install the tools listed under [Per-Skill Dependencies](#per-skill-dependencies) for the skills you plan to use.

### Uninstalling

```bash
claude plugin uninstall qingyi@qingyi
claude plugin marketplace remove qingyi
```

Removing the marketplace also uninstalls every plugin installed from it. On Windows, `scripts\uninstall.bat` runs both commands.

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — Development and testing notes, and plugin-option gotchas.
- [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json) — Plugin manifest.
- [`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json) — Marketplace definition.

## License

GPL-3.0 — see [LICENSE](LICENSE).
