# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Qingyi** is a Claude Code plugin that provides an enhanced `/qingyi:project-init` command for project configuration
and reusable skills. The command writes or cleans up CLAUDE.md and `.claude/rules/` files, which hold only commands,
rules and pointers an agent cannot find by itself.

**This is NOT a traditional software project** - there are no build/test commands. This is a plugin configuration
project with a markdown-based command that Claude Code loads to assist with project setup.

**Plugin Marketplace**: [.claude-plugin/marketplace.json](.claude-plugin/marketplace.json)

The `/qingyi:project-init` behavior (what an agent file may hold, new and existing projects, old template text) lives in
[commands/project-init.md](commands/project-init.md). Install, update, and uninstall steps live in
[README.md](README.md#installation).

## Usage

After installation, start a new Claude Code session (or run `/reload-plugins` in an open one).
Plugin commands are namespaced under the plugin name, so the command is `/qingyi:project-init`, not `/init`.

## Development

### Testing Changes

1. Edit `commands/project-init.md`
2. In a project directory, start Claude Code with `claude --plugin-dir <path-to-Qingyi>` to load the working copy for one session
3. Test with `/qingyi:project-init`

To test the installed copy instead, run `claude plugin marketplace update qingyi` and
`claude plugin update qingyi@qingyi`, then start a new session.

## Plugin Settings

The plugin declares no settings today (6.0.0 removed `excel_runner` with the Excel skills). A skill that needs one gets
a Claude Code plugin option, declared under `userConfig` in `.claude-plugin/plugin.json`. Users set options via
`/plugin` → Installed → qingyi → Configure options, `claude plugin install --config KEY=VALUE`, or
`pluginConfigs["qingyi@qingyi"].options` in `~/.claude/settings.json`. Project-level settings files are ignored for
plugin options, so there is no per-project override.

Skills read a value with `${user_config.KEY}`, which Claude Code substitutes into the skill content:

- A list option is substituted as a comma-separated string (`/a,/b`).
- An unset option stays as the literal `${user_config.KEY}` text, even when the manifest declares a `default`. Each
  skill therefore falls back to its default when the value is empty or still starts with `${`.

When adding an option, declare it in `plugin.json`, reference it in the skill, and add the same fallback.

## Skill Conventions

- A skill that uses another skill's script reaches it from its own base directory: `<skill>/../<other-skill>/scripts/…`
  (ship-release uses the scripts of `watch-merge-worktree`, `sleep` and `shutdown` this way; ship-pr and
  watch-merge-worktree use the `power.ps1` of `sleep` and `shutdown` for their power step; free-memory uses the
  host-memory functions of clean-vm-test's `Vm.ps1`, which stay there because projects copy that file).
- `ship-release` and `ship-pr` cover every kind of project through `skills/ship-release/references/`: `kinds.md` finds
  the kind, `kinds/<kind>.md` holds what one kind brings, and `ship-pr` reads both from there. Each kind file has the
  same headings in the same order, because both `SKILL.md` files point to them by name; `windows-app.md` adds one of its
  own. A rule goes into `SKILL.md` only when it holds for every kind. A platform's rule is written with the address of its
  own documentation, and a private project is never named. A new kind needs a row in "The signs" of `kinds.md`.
- `ship-pr`'s section "Other maintainers' repositories: code only" is named by `global-instructions/CLAUDE.md`: keep
  its heading.
- `choose-look` uses `sheet.py` and `references/capture.md` of `finish-check`; `finish-check` keeps them. `sheet.py`
  reads the bullets under "## Settled" of a `look.md` and every top-level bullet of a taste file as rows to answer, so
  keep both formats, and write what is not a rule in a taste file as a paragraph.
- A memory shortage is solved by the agent: skills point to `free-memory`, where asking the user to close a program is
  the last step. Do not write "ask the user" or "close programs" as an earlier step into any skill.
- `sleep` and `shutdown` each own a `power.ps1` and a `watchdog.ps1` with their parameters and their action. What they
  share is in `skills/shutdown/scripts/`, and both dot-source it: `common.ps1`, and `watchdog-body.ps1` with the
  watchdog itself. A rule about when the machine may go down belongs in `Get-Refusal` (`common.ps1`) and nowhere else:
  it is asked before the countdown, all through it and right before the action, and what it cannot read counts as no.
  The shared state file `qingyi-power-watchdog.json` keeps one watchdog running across both skills.
- `power.ps1` exit codes are a contract with the watchdog: 10 (a guest is not off), 11 (another session still works, or
  one pauses at its usage limit) and 13 (the time of the running watchdog has not come) are waited out, 12 (the watched
  session worked again during the wait, `-StopWhenBusy`) sends the watchdog back to watching, anything else ends it. Not
  3 or 4: a process that Windows ends at the shutdown can show up as those. Test the scripts with `-DryRun` and
  `CLAUDE_CONFIG_DIR` set to a folder with made-up `sessions/*.json` records; never without `-DryRun`. A guest that runs
  on this machine refuses the tests too: put a stub `Hyper-V` module with an empty `Get-VM` first on `PSModulePath`.
- A new skill goes in the skill lists of `plugin.json`, `marketplace.json` (description and keywords) and the README
  (features list and the Per-Skill Dependencies table).
- `~/.claude/CLAUDE.md` imports `global-instructions/CLAUDE.md` with `@`, not a symlink because Windows refused to
  open that one ("untrusted mount point"), so an edit there applies to every new session on this machine. Its files
  `ui-taste.md` and `coding-skills.md` are read on demand, through a line that points to them. Agents of other
  projects commit a new rule of `ui-taste.md` straight to `master` here, that file alone and without a push, so expect
  `docs(ui-taste): …` commits that no branch brought in. The scripts
  it calls live in `global-instructions/scripts/`, and it names them by their full path in `D:/Qingyi`.
- `hooks/hooks.json` holds the plugin's hooks; their scripts run with Node. Test one by piping a sample PreToolUse
  input (`{"tool_name":…,"tool_input":…,"cwd":…}`) into it, and live with `claude -p --plugin-dir <Qingyi>`.
- A skill for maintaining this repository lives in `.claude/skills/`, which the plugin does not ship, and stays out of
  the plugin's skill lists. Run `release-review` after releases made with `ship-release` to see what they let through,
  before changing `ship-release` or `clean-vm-test`. Run `power-review` to see how `sleep` and `shutdown` behaved in
  real sessions; it keeps the history of its reviews in its own `SKILL.md`.
