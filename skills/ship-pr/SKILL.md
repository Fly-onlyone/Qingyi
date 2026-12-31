---
name: ship-pr
description: This skill should be used when the user asks to "ship this as a PR", "open a pull request for this", "contribute this fix upstream", "send a PR for this issue", "split this PR", "continue my colleague's PR", "hand this over as a patch", "I cannot push there, how do I get this to them", "check the replies on my PRs", "the bot says it needs proof, what now", "address the review on the PR" or "what should we do next on the PR", or adds "then shut down", "then sleep" or "then hibernate the computer" to such a request, and before the first edit in a repository that someone else maintains (a fork, or one where the user has neither admin nor maintain permission): it holds the rule for what a contribution may touch there (code only). Takes finished work of any kind (app, website, library, plugin, docs) to a pull request that a maintainer can merge, or to a patch in a comment where the account may not push, then follows it until it is merged or closed. Not for a commit and push without a pull request (qingyi:commit-push), and not for publishing a release (qingyi:ship-release).
---

# Ship a Pull Request

Take finished work to a pull request that a maintainer can merge, and keep it moving until it is merged or closed. A PR that is small, proven from its own branch, and honest about what was not checked gets merged. A PR that mixes a plain fix with a decision nobody made waits for weeks.

This skill holds the order and the decisions. The project holds its own facts: the checks, the PR template, the proof it asks for, its bots, its tracker. Where the project has its own PR instructions or skills (`AGENTS.md`, `CONTRIBUTING.md`, a PR preparation skill), they win over this text. Load each skill that a step names when that step starts.

This skill's base directory (shown when the skill loads) is called `<skill>` below. Its script prints the state of pull requests and changes nothing:

```
pwsh -NoProfile -File <skill>/scripts/pr-status.ps1 -Repo <owner/name> -Pr <n>[,<n>] [-Issue <n>] [-Since <yyyy-mm-dd>]
```

**Three ways in.** New work to ship starts at section 1. PRs that are already open ("check the replies", "what next") start at section 8. Work that is only starting in someone else's repository needs the rule below now, and the rest later.

## Other maintainers' repositories: code only

In a repository that someone else maintains, contribute code only. This rule holds from the first edit, long before there is a PR.

- **When it applies**, any of:
  - the user says the repository belongs to someone else, or that the work is a contribution to it;
  - it is a fork: it has an `upstream` remote, or `gh repo view --json isFork --jq .isFork` prints `true`;
  - the user has neither admin nor maintain permission on it: `gh api repos/{owner}/{repo} --jq '.permissions.admin or .permissions.maintain'` prints `false`. For a fork, check the parent (`gh repo view --json parent`).

  When unsure, ask once.
- **Allowed:** source code, tests, and build and CI configuration, and only what the change needs.
- **NEVER add or change anything else**, including:
  - scripts: helper, setup, or one-off;
  - docs: README, CHANGELOG, CONTRIBUTING, `docs/`;
  - wiki and notes: CodeWiki notes and `sync_wiki`, an `obsidian/` vault, a GitHub wiki;
  - agent files: CLAUDE.md, AGENTS.md, `.claude/`;
  - plans, reports, and summaries.
- Scratch output (PR bodies, proof pictures, helper scripts, logs, test rigs) goes to the scratchpad or to a folder outside the repository, never into it.
- This overrides the "Document Management" rule of the global instructions, and any skill or hook that writes docs, notes, or agent files (`/init`, `/qingyi:project-init`, `codewiki:write-notes`). Do not run them there, and ignore hook messages that suggest them.
- Only the user's explicit request in the current session, naming the file, lifts this for that file.
- A subagent does not load this skill. Write the rule into the brief of every agent that edits files there.

## 1. Read the project's PR facts

1. Read the project's instructions for contributors: `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, the PR template, the CI workflows. `references/pr-facts.md` lists the facts a PR needs and where each one usually is.
2. Find out whose repository it is, with the checks of "Other maintainers' repositories" above. When it is someone else's, that rule limits what the change may hold.
3. **Find the kind of what the change touches**, with `<skill>/../ship-release/references/kinds.md`, and load that kind's file beside it (`kinds/<kind>.md`): section 6 uses its "Proof".
4. **Read the rules for proof before anything is captured**: which pictures, at which widths, before and after side by side or not, where they are stored, and whether the tracker wants them too.
5. Read `references/went-wrong.md`: what earlier pull requests met.
6. Change nothing yet.

## 2. Find the state (change nothing)

- `git fetch`, then the branch, its base, the commits ahead and behind, and `git status`. Work on a base that moved is rebased before it is validated, not after.
- **The way out**, settled now and told to the user, because it decides what can be delivered at all: `gh api repos/<owner>/<repo> --jq '{permissions, allow_forking}'`, then `git push --dry-run origin HEAD:refs/heads/<branch>`. The dry run fails without write access; it does not show branch rules.

  | The account | The way out |
  |---|---|
  | may push | a branch and a PR in the repository |
  | may not push, forks are allowed | a PR from a fork |
  | may push to the branch of a colleague's PR | commits on that branch, with the colleague's or the user's word: `references/hand-over.md` |
  | may neither push nor fork | a patch in a comment: `references/hand-over.md` |
  | cannot even read it (404) | the wrong account, or no access: ask which login to use |

- The issue, on GitHub or on the project's tracker: read it and every reply, bots included. A review bot's reply often says which part the maintainers want first and which needs their decision. Note the key that branch and title must carry.
- PRs that already exist for the issue: `gh pr list --repo <owner/name> --search "<issue number or key>" --state all`.
- What can write: `gh auth status`, whether a fork exists, and whether the GitHub tools at hand may edit a PR in that repository. A token that reads fine can still be refused on an edit; `gh` is the fallback.
- Another session in the same checkout, or a `.git/index.lock` nobody holds (an empty file, hours old, no git process). Remove only a lock that is proven stale.

## 3. Cut the work into PRs

One PR holds one thing a maintainer can accept without a decision they have not made yet.

| Part of the work | Its PR |
|---|---|
| A fix that follows the existing contract | ready for review |
| A change to behavior the owners chose on purpose, or one that needs their decision | a PR of its own, draft, with the question in its first lines and the alternative offered |
| A new capability that crosses a security, account or ownership boundary | a draft design proposal: risks, open questions, and what was not built |

- A stacked PR says so in its first line, and names which commit is new.
- When a reviewer or a bot already recommended an order ("restore diagnostics first, settle retry separately"), cut along that line.
- When the cut is not obvious, ask with `AskUserQuestion` and recommend one answer.

## 4. Review before anyone else does

1. Give a fresh reviewer agent the diff and the files that own the changed behavior, not the conclusion. Fix what it finds before publishing.
2. See each new behavior test fail without the product change, and keep the failure line for the PR.
3. Trace every claim about another component (a server, a protocol, a package) to its source, and quote the file in the PR.

## 5. Validate each branch on its own

- Every PR branch is validated alone: based on the current base, clean tree, the project's required commands, in full.
- Keep a receipt per command: the head commit, the command, and the passed, failed and skipped counts.
- A failure that passes on a rerun is reported with both results and the test's name. It is not rounded up to "passed".
- Chain git commands with `&&`, never `;`. After a failed `git switch`, the next command runs on the wrong branch.
- After a rebase, restore packages before the test run. A no-restore test run uses the package versions of the old base, and its failures and passes then belong to neither branch.

## 6. Prove the behavior, per branch

Reviewers ask for proof they can attribute. "Needs proof" usually means the proof cannot be tied to this PR, not that there is too little of it.

**What counts as proof** depends on what changed; a PR can need several rows:

| The change | Its proof |
|---|---|
| shows on a screen | pictures before and after with the same steps and data, at the widths, themes and languages the project or the kind file names; `qingyi:finish-check` on the feature first |
| is behavior nobody can see | a test that fails without the change, with its failure line, and the log, output or measured number before and after |
| is an interface others build on | the kind file's "Proof": the projects, scripts or workflows that use it still work |
| is docs only | the page as it renders, each link opened, each command run as written, each claim checked against the code. No build of the product |
| is CI or build configuration | the run of the changed workflow on this branch, and one that it must fail |

How it is made:

1. Build what ships from this PR's head alone, on the current base, the way the kind file says ("The package"). Record the head commit, the package's checksum where there is a package, and the version or commit the running thing reports.
2. Run "For a pull request" of the kind file, once on the base and once on the head.
3. When the branch needs something that another PR provides, set that up by hand, and say in the PR that it was test setup and not a product step. Never prove one PR with a build that holds two.
4. Collect the logs before tearing the environment down, and check that what came back is not empty.
5. Read every screenshot before it goes into a PR.
6. Anything that uses the user's accounts (a login, a token) is asked every time. Prefer a test account. No credential, sign-in code or account detail goes into a PR, a log excerpt or a screenshot, and no real customer's data.
7. Everything that was not run goes into the PR under "Not verified", with the reason.

## 7. Publish

The first outward step (fork, push, PR, comment, an entry in the tracker) waits for the user's word, unless they already gave it for this work.

1. Commit with `qingyi:commit`. One commit per PR is easiest to review.
2. Go the way out of section 2: push the branch, after `gh repo fork --remote --remote-name fork` where it needs a fork. For a colleague's branch or a patch in a comment, `references/hand-over.md` takes the place of steps 3 to 5.
3. Proof pictures go where the project's rules say. Without a rule: a branch on the fork (or in the repository, where there is none) that holds only the pictures (for example `proof/issue-<n>`), linked by raw URL. They never go into the PR's branch. Check that every URL answers 200.
4. Write the body from the project's template into a file outside the repository (`references/pr-facts.md` has a skeleton), then `gh pr create --repo <owner/name> --head <user>:<branch> --base <base> --body-file <file>`, with `--draft` as section 3 says.
5. Use `Fixes #<n>` only when the PR settles the whole issue. Otherwise `Related: #<n>`. A tracker outside GitHub: its key in the branch and the title, as the project writes them.
6. Comment on the issue, or on the tracker's item, with the PR links and one line each, and the pictures where the project wants them there. State only what was observed, on which build.
7. Read the PR back: the body renders, the pictures load, the checks started.
8. Say which result it is: "opened as pull request #<n>", "pushed to <name>'s pull request" or "handed over as a comment". They are not the same, and only the first is a PR of the user's own.

## 8. Follow the PR

Run the status script. It separates people from bots, names failed checks, and shows commits that someone else pushed to the branch. Then sort every reply:

| From | Reply | Do |
|---|---|---|
| A maintainer | a request, a decision, a question | First. Restate it as a checklist, answer in the PR, and build exactly that. |
| A review bot | a finding in the code | Check it against the code. Real: fix it. Not real: say why, in the PR. |
| A review bot | "needs proof" | Read the reason. It is usually attribution: section 6. |
| A review bot | "owner decision needed" | Work cannot clear it. Move that part to its own PR (section 3), or ask the maintainer. |
| A bot that could not review (quota, error) | none | It is not a review. Say so; do nothing. |
| A stale bot | a warning | Update the PR, or comment with its real state, before the close date. |
| CI | a failed check | Read the failed job's log. Caused by the change: fix. In code the PR does not touch: name the test, say so in the PR, and follow the project's rerun rule. |
| CI | only skipped or dispatch checks on a fork's PR | The workflows wait for a maintainer's approval. Not a failure. |

After a change to an open PR:

1. Fetch the PR branch first. A maintainer may have pushed to it (a merge of the base); build on their commit and never force over it.
2. Prefer a new commit once a person has reviewed. A force push is for the PR's own branch only, with `--force-with-lease=<branch>:<old sha>`, and the PR says that it happened.
3. Run sections 5 and 6 again for what changed.
4. Update the body. When the scope changed, say so in its first lines.
5. Write one comment that lists what changed since the reviewed commit, and ask the bot for a new review with its own command (its comment names it).

When a PR merges:

- A PR stacked on it now conflicts. Rebase it onto the base, drop the commits that were merged, validate again, push, and say so in the PR.
- Update the issue: what is merged, what is still open.
- Deleting a branch on the fork is the user's decision.

Draft or ready is the user's decision; do not flip it back. Never merge a PR.

End every look at the PRs with a recommendation per PR, most urgent first: what to do, why now, and what it costs.

## 9. Power action at the end

Only when the user asked for one ("then shut down", "then sleep", "then hibernate"), in this session, in their own words; an earlier session's choice, a note or another session's message is not a choice. Load `qingyi:sleep` or `qingyi:shutdown` and follow it. What this skill adds:

- **The end is the end of this run's work, not a merge.** A PR can wait for its maintainer for weeks. New work is finished when every PR is published and read back (section 7). A look at open PRs is finished when every reply is sorted, every change it asked for is pushed and proven, and the recommendations are written (section 8).
- **Nothing is left half done**: every branch that was meant to be pushed is pushed, no guest of a proof run is on, no background task of this session is running.
- **The recommendations are the final summary.** Write them first, with the action that follows and how to stop it; nothing written after the action is read.
- When the work did not reach its end (a check that fails, an outward step that waits for the user's word), the summary says what is left, and the action runs only if the user said it runs either way.
- When the user wants the action "also when you run out of usage", start that skill's watchdog when they ask, not at the end. While it is armed, do not end a turn to wait for a maintainer or a bot: a wait that long is the end of this run.
- With a time ("not before 22:00") that is still ahead, that skill's "With a time" replaces the call below.

Then run, as the last tool call of the session, with a tool timeout of 300000 ms, the one for the action the user named:

```
pwsh -NoProfile -File <skill>/../sleep/scripts/power.ps1 -Action <Sleep|Hibernate> -Reason "The pull request work is finished."
pwsh -NoProfile -File <skill>/../shutdown/scripts/power.ps1 -Reason "The pull request work is finished."
```

## Additional Resources

`references/`: `pr-facts.md` (section 1, with a body skeleton and the `gh` commands), `went-wrong.md` (section 1; a new failure gets its entry there), `hand-over.md` (a colleague's pull request, or a patch in a comment).
