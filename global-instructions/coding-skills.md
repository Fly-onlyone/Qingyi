# Which Coding Skill for Which Case

Take the first row that fits the step you are at, and run that one skill. When it ends, look again for the next step: a new pane goes through `choose-look`, `implement` and `qingyi:finish-check`. No step runs two processes. This table replaces the skills of `superpowers` for the same cases (brainstorming, writing-plans, systematic-debugging, test-driven-development, requesting-code-review), as their own text allows. `superpowers:using-git-worktrees` stays in use.

Call a skill as `mattpocock-skills:<name>`. **(read)** marks one that the Skill tool refuses; the user allows it all the same: read `SKILL.md` in the folder `<name>` of the newest version below `~/.claude/plugins/cache/claude-plugins-official/mattpocock-skills/*/skills/*/`, and follow it.

| Case | Skill |
|---|---|
| A small change with a known result, in one place | none: change it, check it, commit it |
| Broken or slow, and the cause is not obvious | `diagnosing-bugs` |
| How something looks or feels | anything visible: `qingyi:choose-look`. Whether a model of states is right: `prototype` |
| New behaviour with decisions that only the user can make | `grilling`, at most two rounds, about behaviour and never about looks. With `domain-modeling` where terms or lasting decisions come up |
| Logic with exact rules: money, parsing, data, permissions | `tdd` |
| The shape of a module or an interface, a refactoring | `codebase-design` |
| Which library or technology, facts about an API | `research` |
| Someone else has to decide, such as a colleague | `to-questionnaire` (read). The user sends it |
| Steps that only the user can do: sign-ins, keys | `wizard` |
| The text of a pull request | `pr` |
| Issues from other people | `triage` (read) |
| Agent files or skills are written or changed | `writing-for-agents` |
| The user did not understand a message | `wait-what` (read) |
| Work goes on in another session | `handoff` (read). In Home, the brief of `run-task` instead |
| The goal is settled and fits one session | `implement` (read) |
| The goal is settled and takes more than one session | `to-spec` (read), `to-tickets` (read), then `implement-spec` (read) |
| Huge and unclear: a rewrite, a new product | `wayfinder` (read) |
| At the end, when a feature took three or more corrections or an agent failed twice at one thing | `retro` (read). What it finds about taste goes into `ui-taste.md` |

- **Nothing goes public by itself.** `to-spec`, `to-tickets` and `triage` publish to an issue tracker: write local files instead, and ask before anything reaches GitHub, Jira or Notion.
- **`implement`: commit, then `code-review`.** It says the reverse, but `code-review` sees commits only.
- **Before `implement-spec` or `wayfinder`,** say how many agents it will start.
- **After a large feature,** offer `improve-codebase-architecture` (read); never start it unasked.
- **For the user alone:** `ask-matt`, `teach`, `grill-me`, the setup skills, and all below `in-progress` and `misc`.
