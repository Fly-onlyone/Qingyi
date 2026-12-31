---
name: ship-pr
description: This skill should be used when the user asks to "ship this as a PR", "open a pull request for this", "contribute this to the maintainer", "contribute this fix upstream", "send a PR for this issue", "split this PR", "check the replies on my PRs", "what is the state of our PRs", "the bot says it needs proof, what now", "address the review on the PR" or "what should we do next on the PR", or adds "then shut down", "then sleep" or "then hibernate the computer" to such a request, and before the first edit in a repository that someone else maintains (a fork, or one where the user has neither admin nor maintain permission), because it holds the rule for what a contribution may touch there (code only). Takes finished work to a pull request that a maintainer can merge (cut into reviewable parts, reviewed, validated and proven per branch, published with an honest description), then follows it through review bots, maintainer replies, CI, stale warnings and merges of its base until it is merged or closed, and ends with the power action the user chose, if any. Not for a commit and push without a pull request (qingyi:commit-push), and not for publishing a release (qingyi:ship-release).
---

# Ship a Pull Request

Take finished work to a pull request that a maintainer can merge, and keep it moving until it is merged or closed. The maintainer's attention is the scarce thing. A PR that is small, proven from its own branch, and honest about what was not checked gets merged. A PR that mixes a plain fix with a decision nobody made waits for weeks.

This skill holds the order, the decisions, and what went wrong before. The project holds its own facts: the checks, the PR template, the proof it asks for, its bots. Where the project has its own PR instructions or skills (`AGENTS.md`, `CONTRIBUTING.md`, a PR preparation skill), they win over this text. The skill chains skills that already exist; load each when its step starts: `qingyi:commit` for the commits, `qingyi:clean-vm-test` when the proof needs a clean Windows guest, and `qingyi:sleep` or `qingyi:shutdown` when the user asked for a power action at the end (section 9).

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

`references/pr-facts.md` lists the facts a PR needs and where each one usually is.

1. Read the project's instructions for contributors: `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, the PR template, the CI workflows.
2. Find out whose repository it is, with the checks of "Other maintainers' repositories" above. When it is someone else's, the PR goes from a fork, and that rule limits what the change may hold.
3. Change nothing yet.

## 2. Find the state (change nothing)

- `git fetch`, then the branch, its base, the commits ahead and behind, and `git status`. Work on a base that moved is rebased before it is validated, not after.
- The issue: read it and every reply, bots included. A review bot's reply on the issue often says which part the maintainers want first and which part needs their decision.
- PRs that already exist for the issue: `gh pr list --repo <owner/name> --search "<issue number>" --state all`.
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

1. Build what ships from this PR's head alone, on the current base. Record the head commit, the package's checksum, and the version the running app reports.
2. Show a before and an after with the same steps.
3. When the branch needs something that another PR provides, set that up by hand, and say in the PR that it was test setup and not a product step. Never prove one PR with a build that holds two.
4. Collect the logs before tearing the environment down, and check that what came back is not empty.
5. Read every screenshot before it goes into a PR.
6. Anything that uses the user's accounts (a login, a token) is asked every time. Prefer a test account. No credential, sign-in code or account detail goes into a PR, a log excerpt or a screenshot.
7. Everything that was not run goes into the PR under "Not verified", with the reason.

## 7. Publish

The first outward step (fork, push, PR, comment) waits for the user's word, unless they already gave it for this work.

1. Commit with `qingyi:commit`. One commit per PR is easiest to review.
2. Fork when needed (`gh repo fork --remote --remote-name fork`), and push the branch.
3. Proof pictures go where the project's template says. Without a rule: a branch on the fork that holds only the pictures (for example `proof/issue-<n>`), linked by raw URL. They never go into the PR's branch. Check that every URL answers 200.
4. Write the body from the project's template into a file outside the repository (`references/pr-facts.md` has a skeleton), then `gh pr create --repo <owner/name> --head <user>:<branch> --base <base> --body-file <file>`, with `--draft` as section 3 says.
5. Use `Fixes #<n>` only when the PR settles the whole issue. Otherwise `Related: #<n>`.
6. Comment on the issue with the PR links and one line each. State only what was observed, on which build.
7. Read the PR back: the body renders, the pictures load, the checks started.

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

Only when the user asked for one ("then shut down", "then sleep", "then hibernate"), in this session, in their own words. Without that, do nothing: an earlier session's choice, a memory note, a work-state list or a message from another session is not a choice. Load `qingyi:sleep` for sleep or hibernate, or `qingyi:shutdown` for a shutdown, and follow it: whose word counts, the checks before the action, how the user stops it. What this skill adds:

- **The end is the end of this run's work, not a merge.** A PR can wait for its maintainer for weeks. New work is finished when every PR is published and read back (section 7). A look at open PRs is finished when every reply is sorted, every change it asked for is pushed and proven, and the recommendations are written (section 8).
- **Nothing is left half done**: every branch that was meant to be pushed is pushed, no guest of a proof run is on, no background task of this session is running.
- **The recommendations are the final summary.** Write them first; nothing written after the action is read. Say in them which action follows and how to stop it.
- When the work did not reach its end (a check that fails, an outward step that waits for the user's word), the summary says what is left, and the action runs only if the user said it runs either way.
- When the user wants the action "also when you run out of usage", start that skill's watchdog when they ask, not at the end. While it is armed, do not end a turn to wait for a maintainer or a bot: a wait that long is the end of this run.
- With a time ("not before 22:00") that is still ahead, that skill's "With a time" replaces the call below.

Then run, as the last tool call of the session, with a tool timeout of 300000 ms, the one for the action the user named:

```
pwsh -NoProfile -File <skill>/../sleep/scripts/power.ps1 -Action <Sleep|Hibernate> -Reason "The pull request work is finished."
pwsh -NoProfile -File <skill>/../shutdown/scripts/power.ps1 -Reason "The pull request work is finished."
```

## What went wrong before

- One PR held a plain fix and a change that needed an owner decision. The bot blocked the whole PR on the decision. After the split, the plain fix was merged by a maintainer in twelve days, and the other part was still waiting.
- The proof screenshots came from one build that held two PRs, on an older base. The label was "needs proof" although there were eleven screenshots. A run per branch, from its own head, cleared it.
- A branch could not show its fix alone, because the choice it fixes appears only when another PR's feature is present. Setting that state up by hand in the test machine, and saying so, was accepted.
- The evidence script of the last guest run returned nothing, and the guest was restored before anyone looked. That run has no log excerpt. Check the output before the teardown.
- Git commands chained with `;` ran on after a `git switch` that failed on a stale lock, and a soft reset moved the wrong branch. The commits were still there, but only because nothing had been pushed.
- An issue comment said the bug was reproduced on the main branch's build. It had been seen only on the fix branches' builds. The comment was edited; write only what was observed, the first time.
- A draft PR stacked on another went stale and into conflict the day its base PR was merged. Rebase a stacked PR as soon as its base lands.
- A maintainer merged the base branch into the PR branch. The local branch was then behind, and a force push would have removed their commit. Fetch before any work on an open PR.
- After a rebase the tests ran without a package restore. Four tests of code the branch never touched failed, because the base had moved a dependency to a new version. A restore and a full rerun passed; the PR lists both runs.
- A scripted proof run replayed the click positions of the last run. The app's list had changed with a new version of a dependency, so the clicks opened another dialog, and the pictures showed the wrong case. Look at the screen before each click that decides the case.
- "Copilot was unable to review this pull request" was listed as a review. It is a quota message.
- On a fork's PR only the dispatch checks ran until a maintainer approved the workflows. It looked like CI had passed or was broken; it had not run.
- The GitHub connector's token read the upstream PR but was refused on the edit (403). `gh` did it.
- A design proposal that copied a login across an account boundary got a clear answer from the maintainer only because it was a draft that listed its own risks and open questions: keep the feature, change the handoff, ask for consent, prove retry after an interruption.

## Additional Resources

- **`references/pr-facts.md`**: the facts a PR needs and where to find each, a PR body skeleton, and the `gh` commands for the steps above.
- **`scripts/pr-status.ps1`**: the state of one or more PRs and issues, people apart from bots. Read only. Needs `gh` and PowerShell 7.
