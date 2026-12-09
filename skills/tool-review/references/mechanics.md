# How Claude Code Shows Tools and Rules to the Model

**Verified with Claude Code 2.1.340 on 2026-12-09**, from these pages:

- MCP and tool search: <https://code.claude.com/docs/en/mcp>
- Subagents: <https://code.claude.com/docs/en/sub-agents>
- Hooks: <https://code.claude.com/docs/en/hooks>
- Changelog: <https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md>

When the transcripts come from a newer version, read the first two pages again and correct this
file before using it. Never quote a setting name from memory.

## What the Model Sees

- **Deferred tools.** With tool search on (the default), the session lists only the name of each
  MCP tool. The description and parameters load when `ToolSearch` selects the tool. Some
  built-in tools are deferred the same way.
- **Server instructions.** Each connected MCP server's `instructions` text is in the session
  from the start, cut at 4,096 characters. This is what makes the model use a server that no
  rules file names.
- **Skills.** Every skill's name and description is listed from the start.
- **Hidden surfaces.** A server that exposes one generic tool (a JetBrains IDE's `execute_tool`,
  a gateway's `invoke_operation`) hides its real commands and their parameters. No schema shows
  them. The rules file, a project file or the server's instructions is the only place the model
  can learn them.
- **Subagents.** A subagent gets the main conversation's MCP tools and can call the `Skill`
  tool. The built-in Explore, Plan and web-fetch agents start **without** the `CLAUDE.md` files.
  Other subagents load them, unless their definition sets `omitClaudeMd`. Hooks from settings
  files fire inside every subagent.

## Tool Search Settings

| Key | Where | Effect |
|---|---|---|
| `ENABLE_TOOL_SEARCH` unset or `true` | env, or `env` in `settings.json` | every MCP tool deferred (default) |
| `ENABLE_TOOL_SEARCH=auto` or `auto:N` | same | tools load upfront until their definitions reach 10% (or N%) of the context window |
| `ENABLE_TOOL_SEARCH=false` | same | nothing deferred |
| `alwaysLoad: true` or `false` | a server entry in `.mcp.json` or `~/.claude.json` | loads all of that server's tools upfront, or forces them deferred |
| `_meta["anthropic/alwaysLoad"]` | set by the server's author, per tool | the tool loads upfront without any user setting |
| `permissions.deny: ["mcp__<server>"]` | `settings.json` | removes the server's tools from the model's list |

A server whose tools are loaded although no config says so uses the per-tool flag.

## The Ladder

Use the lowest step that can work. Each step above the first needs the user's own decision.

1. **Rule text in the global `CLAUDE.md`.** Works in the main thread and in subagents that load
   the file. Costs context in every session. Fails for Explore, Plan and web-fetch agents.
2. **A line in the delegation rules** telling the main thread to write the rule into each brief
   that depends on it. Reaches the agents that skip `CLAUDE.md`. Depends on the main thread
   doing it; measure with "by agent type" rows.
3. **A `PreToolUse` hook that denies the unwanted tool** and names the preferred one in
   `permissionDecisionReason`. Works everywhere, subagents included. It has no fallback: when
   the preferred tool is down, the denied one stays denied. Confirm the hook fields in the hooks
   page before writing one.
4. **A setting.**
   - `alwaysLoad: true` only for a server with one or two tools that most sessions select. On a
     large server it loads every schema into every session and subagent.
   - `permissions.deny` or disabling a server or plugin for a server that is not used. This
     shortens the deferred name list.
   - Do not set `ENABLE_TOOL_SEARCH=false` or `auto` to fix routing. With several servers it
     loads hundreds of schemas, and the transcripts show whether tool search is the problem:
     near-zero "tool not found" results and a few ToolSearch calls per session mean it is not.

Things that did not help, so do not propose them without new evidence: adding a rule for a
server that already has good instructions, and asking for IDE search when `Grep` is loaded and
the IDE tool needs a ToolSearch first.

## Probing an IDE Server

JetBrains IDEs expose an MCP server per IDE (`idea`, `rider`, `rustrover`, `pycharm` and others).
The server name follows the IDE, not the project's language. Two call shapes exist, by IDE and
version:

- **`mcp__<ide>__execute_tool`**: a `command` string `<tool> --param value`, plus `projectPath`.
  Array values are JSON in single quotes. Positional arguments and JSON objects fail.
- **Direct tools** (`mcp__<ide>__get_file_problems`): the schema shows the fields. The project
  root goes in `rootFolder` or `projectPath`, whichever the schema names.

How to learn what a server accepts:

- **Which project is open.** Call any read-only command with a wrong `projectPath`. The error
  lists the open projects.
- **Whether a command exists.** Call it with no arguments. "Tool '<name>' not found" means it is
  dead. "Missing required parameters: a, b" gives the parameter names.
- **There is no help command.** `help`, `--help` and `list_tools` all fail.

Safe to call with no arguments or with read-only arguments: any command whose name starts with
`get_`, `search_`, `find_` or `list_`. Seen so far: `get_file_problems`, `search_text`,
`search_regex`, `search_file`, `search_symbol`, `get_symbol_info`, `get_run_configurations`,
`get_all_open_file_paths`, `get_project_modules`, `list_directory_tree`. This covers names that
may be dead, such as `find_files_by_glob`: the probe is how to find out.

Never call any other command as a probe, not even without arguments: `reformat_file`,
`rename_refactoring`, `apply_patch`, every `build_*`, `execute_*` and `run_*` command. Take
their argument forms from `--samples`.

In `--samples`, `[projectPath]` or `[no projectPath]` at the end of a line says whether the call
passed the project path beside the command.

Other findings worth checking again on each review:

- Command names change between IDE versions. Names that existed once (`search_in_files_by_text`,
  `find_files_by_name_keyword`) can be gone.
- A file inside a git worktree can be "not included in any project" for the IDE. The rule needs
  a fallback for that case.
- IDE text search can time out or return nothing on a large project; an empty result is not
  proof that nothing matches.
