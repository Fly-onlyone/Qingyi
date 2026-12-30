# Reading the Tool Report

The report has one column per period and, with two periods, a `change` column. Below the table,
each period has a block of detail lines. A session belongs to the period in which it started;
its subagents follow it.

Compare rates and shares between periods, not raw counts: the periods differ in length.

The IDE rows, and "editing sessions with an IDE file check", count only calls to JetBrains IDE MCP servers. In a
period without such calls, leave them out: their zeros say nothing about other editors, linters or language servers.

## Rows

| Row | Meaning | Better |
|---|---|---|
| sessions with tool calls | main sessions that called at least one tool | size of the sample |
| active days | distinct UTC dates with a tool call | size of the sample |
| tool calls, main thread / subagents | where the work happens | context |
| ToolSearch calls per session | overhead of loading deferred tools | lower; 3-5 is normal |
| ToolSearch keyword queries | searches by words instead of `select:` | near 0 |
| ToolSearch repeated queries | the same query twice in one transcript | low; a compaction causes some |
| 'tool not found' results | a call to a tool or command that does not exist | 0 |
| input validation errors | a call with wrong or missing parameters, any tool | low |
| calls declined by user or auto mode | calls the user rejected or auto mode blocked; never counted as failed | context |
| MCP calls, IDE calls, file edits, WebFetch calls, subagent briefs | plain counts; the bases of the shares below | context |
| MCP calls that failed | failed share of all MCP calls | lower |
| IDE calls that failed | failed share of calls to JetBrains servers | lower; above 5% means the rules give wrong arguments |
| IDE search calls vs Grep and Glob calls | which search route is used | matches the rule |
| IDE file checks per 100 edits | `get_file_problems` calls per 100 Edit and Write calls | matches the rule; see cautions |
| editing sessions with an IDE file check | share of sessions with an edit that called `get_file_problems` | higher, when a rule asks for checks |
| IDE format calls | `reformat_file` calls | matches the rule |
| WebSearch, main thread / subagents | built-in web search calls | lower, when a rule prefers another route |
| search skill calls | `Skill` calls whose skill name contains "search" | higher, when a rule prefers them |
| gh CLI invocations vs GitHub MCP calls | which GitHub route is used; one shell command can hold several invocations | matches the rule |
| GitHub MCP calls that failed | count, by tool in the detail lines | lower |
| briefs that name a tool or skill | share of Agent prompts with an `mcp__` name or a quoted `plugin:skill` name | rough; see cautions |
| shell calls that start with a read | Bash or PowerShell commands that begin with `cat`, `grep`, `Get-Content` and the like | lower |

## Detail Lines

- **claude code versions, newest first**: the versions that wrote the transcripts, with the
  number of transcripts each. Used in Step 2 item 4.
- **share made by subagents, %**: for Grep and Glob, IDE calls, `gh`, GitHub MCP and file edits,
  the part that subagents made. A high share means the main thread's rules file decides little
  for that route: look at which agent types do the work (**agent types**) and whether they load
  the rules file.
- **mcp servers**: calls, failed calls, sessions and last use per server. A server with a long gap
  since its last use still costs its name list in every session.
- **ToolSearch selects by target**: what is loaded most often, counted per select. A server that
  is selected about once per session and exposes one or two tools is the only good candidate for
  `alwaysLoad`.
- **skills**: the ten most used skills. The search skills here are the ones the "search skill
  calls" rows count.
- **gh commands**, **github mcp tools**, **github mcp failures**: what each GitHub route is used
  for, and which MCP tools fail.
- **agent types**: how often each subagent type was launched.
- **ide commands** and **ide errors**: calls and failures per server and command, and the most
  common error texts with values masked.
- **'tool not found' by tool**: dead names still in use. Each one points at a stale rule, a stale
  project file, or a subagent with a restricted tool set (`Bash` in that list is the last case).
- **WebSearch by agent type**: which subagents search the web with the built-in tool.
- **configured servers (user level)**: the servers in `~/.claude.json` with their calls in the
  newest period. Plugin servers are not listed here; they appear under **mcp servers**.

## Cautions

- **A drop to zero can be absence, not obedience.** IDE rows fall to zero when no IDE was open.
  Check the IDE call count before reading the failure share or the checks per 100 edits.
- **Edits include non-code files.** Markdown, JSON and notes count as edits and need no file
  check, so 100 checks per 100 edits is not the target. Compare periods, not against 100.
- **A rule about "the end of a task" cannot be counted per edit.** Use the row
  "editing sessions with an IDE file check" for it.
- **The brief row is a pattern match.** It misses a tool named in plain words and counts any
  quoted `word:word`. Read it as a trend only.
- **`gh` is counted wherever the text appears in a shell command**, including inside a quoted
  string. The split by subcommand is more reliable than the total.
- **Small numbers.** Under 20 calls, a share is an anecdote. Say the count with it.
- **Sessions that started before the change loaded the old rules** and count as "before", even
  when most of their work came later.
- **The scan covers this machine's transcripts only**, and only the folders `--match` selects.

## From Finding to Change

| Finding | Change |
|---|---|
| A command in 'tool not found' | Remove the name from the rules file; replace it with the live name from Step 3 |
| An IDE command fails above 5% with "Missing required parameters" or "Invalid argument format" | Give the exact argument form from the `OK` samples, as a table |
| The rule names one IDE server; calls go to others | Name the servers and say to use the one that has the project open |
| The preferred route has a small share in the main thread | The rule is ignored: remove it, or move up the ladder in `mechanics.md` |
| The other route is used mostly by subagents ("share made by subagents", or "WebSearch by agent type" for web search), and the agent types are Explore, Plan or web-fetch | The rule is unseen: add a line to the delegation rules that briefs must carry it |
| A server is used well and the rules file never names it | Nothing. Do not add a rule |
| A rule repeats a server's own instructions | Remove the rule |
| GitHub MCP write tools fail with 403 or "not accessible" | Route PR creation and merge to the `gh` CLI |
| ToolSearch keyword queries or repeats are high | One line: load with a single `select:` naming every tool the task needs |
| A configured server has no calls in the period | Tell the user; disabling or scoping it is a settings change with its own approval |
