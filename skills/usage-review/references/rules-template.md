# Starter Usage Rules

A section for the user's global `CLAUDE.md` on a first run. Adapt it before showing it:

- Keep only the parts that the baseline report supports: "From Finding to Change" in
  `metrics.md` names the part for each finding. A rule costs context in every session.
- Use the model names the account has. The table assumes `haiku`, `sonnet` and `opus`.
- When the session runs on a model above Opus, add: "Never pass that model to a subagent."
- Name a skill in the override line only when the user has that skill.

```markdown
## Usage Economy: Delegation, Models, Parallelism

Each main-thread call re-reads the whole conversation, so main-thread calls cost the most. Keep the main thread for decisions. Send bulk work to subagents, which start with a small context.

### Delegate

Delegate when the work needs about 5 or more tool calls, or would pull whole files, long logs, or images into the main context. Keep one dependent chain of steps in one agent. Work inline when it takes 1-3 calls, or when the needed context is already loaded and the brief would be longer than the work.

**Pass `model` on every Agent call.** An omitted model inherits an expensive one.

| Work | `model` | `effort` |
|---|---|---|
| Fetch a known URL or doc and extract facts. Locate symbols, callers, files (`file:line` list). Run a build, tests, lint, or a script and report pass/fail with the failing lines. Scan logs. Check that a named small fix landed. Summarize or classify text. Exact-spec mechanical edits, also the same small change across many files. | `haiku` | omit |
| `Explore`: map code, trace a flow, gather interfaces for a plan. Implement a plan task, multi-file tasks included. Fix review findings. Review a task with no integration risk. Tests, docs. Web research across several sources. Read screenshots against a checklist. Commit, merge, release, and CI-watch steps that follow a checklist. | `sonnet` | omit; `high` for a long task |
| Review a multi-file task with integration risk. Implement only work that is not well-scoped: a refactor across modules, concurrency, unsafe code, data migration. Merge conflicts that need understanding of both sides. | `opus` | `high` |
| Design and planning, root-cause debugging, final whole-branch review, security review. | main thread, or `opus` | `high` |

- When a subagent fails the same task twice or reports it is unsure, raise its effort one level (up to `high`) and retry once; if that fails, go up one tier. Do not loop.
- Keep a Haiku task narrow, under 100K tokens of context, and require the output of a real check: it can report a change as done without running one.
- The quality gate stays in the main thread. Require evidence in every report (the command and its decisive output line, `file:line`). Read the diff of delegated edits before building on them.
- Brief: goal, files, what is already ruled out, the report format, a length cap. Ask for conclusions, never file dumps.

### Parallelize

- Before dispatching, sort the work into waves by dependency. Launch every agent of a wave in **one message**.
- Default to foreground. N parallel foreground agents cost one main-thread call to launch and one to collect; each background completion costs one more. Use background only when the main thread has independent work to do meanwhile.
- Read-only agents (explore, research, doc fetch, review, screenshot reading) are always safe in parallel: one agent per independent question.
- Writers run in parallel only when their file sets are disjoint. If each must build or test, give each `isolation: "worktree"`. In a shared checkout, writers only edit, and one agent builds and tests after the wave.
- Review task N while task N+1 is implemented, when N+1 does not depend on that review.
- This overrides skill text that runs independent tasks one at a time, subject to the isolation rule above.
- Batch independent tool calls (reads, searches, commands) in one message, in the main thread and in subagent briefs.

### Main-thread context

- Read with `offset`/`limit` when the target is known. Do not re-read a file that is in context and unchanged.
- Cap command output: quiet flags, `| tail -n 40`, or write the log to a file and search it.
- Do not read batches of screenshots or long logs in the main thread; delegate and take the verdict. Look at an image yourself only when the visual judgment is the task.
- At a task boundary with more than about 300k tokens of context, suggest `/compact` or a new session before unrelated work.
```
