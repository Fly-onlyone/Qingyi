---
name: ship-release
description: This skill should be used when the user asks to "ship a release", "cut a release", "cut version X", "merge the worktrees and release", "land everything, test it and release", "test in the VM and release", "publish the crate", "publish the package", "deploy the site", "put it live", "push out the new plugin version", "release the image" or "roll it out to the store", or adds "then shut down", "then sleep" or "then hibernate the computer" to such a request. Finds what the repository ships (Windows app, website, web application, library, plugin or extension, container, GitHub Action, command-line tool, mobile app), lands the open worktrees, proves each output the way its kind needs, publishes it, checks the published thing, brings the docs up to date, and runs the power action the user chose, if any. Not for a pull request (qingyi:ship-pr).
---

# Ship a Release

Land every open worktree on the main branch, prove what the repository ships, publish it, check the published thing, bring the docs up to date, and leave the machine in the power state the user asked for. The run takes hours and the user is often away for most of it, so every decision is settled before the first change.

This skill holds the order and the decisions for every kind of project. The kind files in `references/kinds/` hold what each kind brings of its own, and the project holds its own facts. Load each skill that a step or a kind file names when that step starts.

This skill's base directory (shown when the skill loads) is called `<skill>` below. Scripts of the skills beside it are reached as `<skill>/../<other skill>/scripts/`.

**The point of no return** is the step after which others can have the release: the push of a tag, a push to the main branch that deploys, the merge of a release pull request, a publish command. Every check is closed before it.

## 1. Find what ships, and its facts

1. **Find the outputs** as `references/kinds.md` says: one row for each thing the repository ships, with its kind, its way out, its last release and whether it changed since. Write the rows into the work-state list and say them to the user in one or two sentences. Ask only when the repository does not show it.
2. **Load `references/kinds/<kind>.md`** for each output that ships in this run, and no other. Where the project's instructions say something else than a kind file, they win. Every kind file has the same headings, in the order the steps need them: "Facts and state" and "Decisions" (steps 1 to 3), "The package" (6), "Proof" and "Update from the previous version" (7), "Publish and check" and "Go back" (9), "Cannot be undone" (3 and 9), "What went wrong before" (now).
3. **Read the project's facts**: a release section in `AGENTS.md`, `CLAUDE.md`, `RELEASING.md` or `CONTRIBUTING.md`, then the rest from the repository, as `references/release-facts.md` (with "The surfaces" in `references/docs.md`) and the kind file say. Until step 4 nothing in the repository changes but `git fetch`'s refs.
4. What was found this way goes to the user in step 3. Offer to write it as a "Releasing" section into the project's instructions, so the next run reads it.
5. Read `references/went-wrong.md`: what earlier runs met, by step. Some of its traps are named by no step.

## 2. Find the state (change nothing)

- `git fetch --prune`, then the local main branch against `origin`'s: behind, ahead, or both.
- `git branch -a --no-merged <main>`: work that waits without a worktree (`git cherry <main> <branch>` shows what is already in under another commit). `git worktree list`; for each worktree `git -C <path> status --porcelain` and `git -C <path> log <main>..HEAD --oneline`. `.git/worktrees/<name>/locked` names the session that holds a worktree; a lock whose process is gone holds nothing.
- `pwsh -NoProfile -File <skill>/../watch-merge-worktree/scripts/session-status.ps1 -Repo <repo root>` and `ListAgents`: which sessions are busy, which one owns which worktree, and what each said last. A session can work in a worktree and still be listed under the main checkout or outside every worktree: read its last message before a worktree counts as nobody's.
- `git status` on the main branch: uncommitted work there ships too, or is set aside. It is never ignored.
- For each output: the current version, what is published, and what is in the package output folder.
- What the run will lean on, tried now and not in the middle: the tools a gate reads through (an error tracker's tools, the report's publisher) answer, the login that publishes works and is the right one of several (`gh auth status`), and the state the kind file names.
- What waits at the remote: open pull requests, and the newest runs on the main branch, the scheduled ones too. A red one (a new advisory, for example) blocks the release until it is settled.
- What is already owed: open items of the work-state list, a scanner's open alerts, a clean-up the user was left with. The release settles them or step 3 asks about them. One that changes what is released or where (a move, a new name) is a question of its own.
- What the previous release let through: the fixes since its tag for bugs it shipped (`git log <previous release>..HEAD --oneline --grep "^fix"`, on the branches that wait too, then read which of them were already wrong in that release), the error tracker's issues on that version, what the user reported, open bugs that nobody has fixed yet. Each is work for step 7, "Bugs that got out".
- What the docs will owe: the changes since the previous release that a user or an agent will meet. They start the docs list of step 8.

Never `cd` into a worktree: the shell then holds its folder and `git worktree remove` fails with "Permission denied". Use `git -C`.

## 3. Settle the decisions

Ask them in rounds with `AskUserQuestion`, each with a recommended answer. Look facts up; ask only for decisions. The kind file adds rows of its own.

| Decision | Usual answer |
|---|---|
| Release facts found in step 1 but not written down | confirm them; offer the "Releasing" section |
| Which outputs ship | those that changed since their last release |
| Publishing: each output by name and version, or by site | settled here. It is not asked again at the point of no return, unless the name or the version changes, or a project rule wants the user to look first (a local build, a preview): then ask when that is ready to look at |
| A tag that moves by design (an action's `v1`, an image's `latest`) | settled here: that it moves, and that it goes back at once when users' runs break |
| Uncommitted work on the main branch | look at what it is: work is committed, split by concern; deletions nobody mentioned and generated files are a question |
| A worktree whose session is still busy | wait for all of it; never merge half a feature |
| A branch or worktree with commits that no session owns | ask, with one line on what it changes and your advice. Passing checks do not show that it is finished or wanted |
| A worktree that is already merged | remove it in step 5, when nobody works in it |
| A worktree with no commits | ask whether work is about to start there before removing it |
| Version | minor bump for features, patch for fixes, major for a breaking change; the kind file can say it differently, and a kind can have none |
| Anything that uses the user's accounts (a login, a token), other than the publishing settled above | ask every time |
| A finding of any severity, from a test, a screenshot, a log, an error report or a picture meant for the docs | fix it before the point of no return, rerun what it touches (step 7, "Nothing found is shipped open") |
| A finding the run cannot fix (a design choice, days of work) | ask before the point of no return: fix first, ship as a known issue, or hold the release. Never decide it alone and list it afterwards |
| Items already owed that the release meets (step 2) | do them in the run; ask only where one needs the user's word |
| Bugs the previous release let through (step 2) | each gets a test that fails on the previous version, before the first full proof |
| Docs | every surface the facts name, in the released commit; afterwards only the record of the release, and the merge of a doc that a project rule holds back (step 8). None is left for the user |
| Power action at the end | none, unless the user names one (step 10) |
| Power action when no release came out | none, unless the user says it runs either way |

Write the answers into the work-state list (`work_state_write`), so a later session can pick the run up. Leave the power action out of it: a later session asks again.

The user may change an answer at any time. The latest word counts, also when it takes a power action back.

## 4. Work with the other sessions

A worktree is finished when its session says so, not when its folder looks clean. Watch the sessions as `qingyi:watch-merge-worktree` does: subscribe with `notify_when_idle`, and learn what a session waits for from its last message, which the status script prints. Never ask a peer for its status.

- At the start, send each owning session one message (`SendMessage` with `notify_when_idle: true`): what the release waits for; that it must commit with the project's checks passing, leave the worktree clean, and not merge or push; and that its final message must say "<name> done" and what the proof should look at.
- A session that looks busy may be waiting for the user; its last message shows it. Tell the user at once which sessions wait for them.
- Tell every session each time the main branch moves, with the commit and what it touches. Sessions build on each other (one may rebase onto another's merge), so land finished branches early instead of holding them all for the end.
- What only one session can use at a time (a guest, a phone, a port, a staging site): agree who has it, and say when it is free.
- An idle notice comes once; subscribe again with the next message. After a restart a session can have another name: run the status script again and use the one it prints. A usage limit stops every session at once; the work-state list is how the run goes on.
- Arm a `Monitor` on the branch heads and the lock files as a fallback. Do not poll. Without these tools, read the branch heads when a background job reports.

## 5. Land the work

From here on, before the first heavy build, long test or guest on this machine, read `references/stopped-work.md`. Work that memory or a usage limit stopped is started again at once, never asked about.

Where a push to the main branch publishes, everything of this step stays local until step 9.

1. Run the project's checks on the main branch, with the toolchain version CI uses where it differs from the one here, then commit its uncommitted work (`qingyi:commit`), one commit per concern. When one file holds two concerns, split by hunk: save `git diff -- <file>` to the scratchpad, keep the wanted hunks, `git apply --cached --recount <patch>`.
2. Merge one branch at a time: `git merge <branch> --no-edit`. Run the checks after each merge. Where the project lands work by pull requests, open one for each branch and merge it the way the project does, once its checks are green and the user's word for this run covers it. Where that merge publishes, open the pull request here, prove its branch, and merge it in step 9.
3. On a conflict, keep both sides' intent and prove the result with the checks. Ask the owning session when the intent is unclear. Never `git merge --abort`, `git reset --hard`, `git branch -D`, a force push or `--no-verify` without the user.
4. Before removing a worktree, move its git-ignored deliverables (test reports, screenshots) to the same path in the main checkout: removal deletes them. Then `git worktree remove <path>` and `git branch -d <branch>`. Leave a worktree alone while the process that locked it is alive.

## 6. Version and package

1. Get the previous published version first, into a folder of its own (for example `dist/old/`): the update test and "Bugs that got out" run on it. A package built before the bump has the old version's name and replaces the published one. From a GitHub release: `gh release download v<previous> --pattern "<asset pattern>" --dir <folder>`, then check it against its published checksum. Else from its registry or its last released commit.
2. Bump the version in every file the facts name. Refresh the lockfile as the facts say. Commit as earlier releases did, else `chore(release): v<version>`. An output without a version (most websites), or one whose release tool owns the version, skips this. Where work lands by pull requests, this commit does too.
3. Build the package with the project's command, from the committed state.

## 7. Prove what ships

"Proof" in the kind file says what is run and where. The order holds for every kind: the cheapest look first, the long one once. Where a kind file says less for a patch release, or more, it wins.

1. **Bugs that got out** (below): their tests are written, and seen failing on the previous version.
2. **A quick look**, minutes: the new tests, what this release changed, and the project's smoke set. What fails is fixed before the long run.
3. **One full proof** of the candidate, the way a user gets it, and the update from the previous version. It takes the pictures the docs list names (step 8). Never choose its cases by the files that changed.
4. **A hunt** on the same build for what no test tries: messy data, a narrow window, an odd order of input, a missing network. 30 minutes for something with an interface, by an agent of its own.
5. **One fix round, then a selected rerun**: everything 3 and 4 found is fixed together on the main branch, the project's checks run, the package is built again, then the tests the fixes touch and the smoke set run on it. A second full proof is earned only by a change to code that everything runs through; a third needs its reason in the work-state list first.

Rules for all of it:

- Write the plan of the proof into the work-state list first, and say in the report what was left out and why.
- **Every screenshot is read to find defects, not to confirm the tests**, by a reader agent other than the one that took them. This run starts the reader and writes what it names into `logs/review.md` of the report folder. A visible feature that has not had its `qingyi:finish-check` gets it before the full proof.
- The report goes where the kind file says, else `report.md` in the project's report folder, summary first.

### Bugs that got out

Before the first full proof:

1. List what the previous release shipped broken (step 2).
2. For each, say why the test missed it, and change the test in that way: the table "A bug that got out" in `<skill>/../clean-vm-test/references/bug-hunt.md`.
3. Run each new test on the previous published version (step 6). It must fail there and pass on the candidate; one that passes on both proves nothing about that bug.
4. Add each bug's condition, with its siblings, to the project's hunt list. A project that has none builds it now, from its whole release history.

### Nothing found is shipped open

The user asked for a release that was tested, not for a list of what the test found. A finding handed back as "open, yours to decide" is a job this run left undone.

1. **Read everything before building the fix**: every screenshot, the logs, the error reports, the pictures for the docs. Only then is the list of findings made; a review that comes back later misses the rebuild.
   - **A possible problem is a finding until a probe closes it.** What a reader, the hunter or the error check raises is written to `logs/review.md` at once, in their words. Only a probe closes a row, as `qingyi:clean-vm-test` defines it in "Read to find defects": the defect or its cause shown, the step done by hand, or three more passing runs after the same preceding tests. A rerun of the test alone, a summary, a guess at the cause, or a context that was compacted does not.
   - **"The rig did it" needs proof.** A failed test is the product's until the wrong line of the script is shown and the test passes after its fix, or the step is done by hand with a picture of the right result.
2. **One list, one rebuild.** Every finding on the list goes into the same fix round: the failed test, and also the wrong tooltip, the noisy log line, the picture that misses its subject.
3. **Severity does not decide what ships.** "Low" decides the order, never whether. Cosmetic defects, error reports that say nothing a developer can act on, and leftovers are fixed before the point of no return like a failed test.
4. **"The test made it" is not a verdict.** When a test makes an error on purpose, ask whether a user or another program can make the same one in normal use. If so, the product is wrong: fix it there. A list of expected errors in the test script is for what only the test can make.
5. **Pictures for the docs are judged like tests.** One that is half drawn, shows test data or misses its subject is taken again (step 8), after its capture is fixed, before the docs are committed. Old and new pictures never go out mixed.
6. **What the run cannot fix is asked, before the point of no return.** `AskUserQuestion`: fix first, ship as a known issue, or hold the release. Shipped as a known issue, it goes into the changelog or the known issues of the docs, in the release's own commit.
7. **The check before the point of no return.** Write the list of everything found since the run began, each with its state: fixed and rerun, or decided by the user. One entry without either: no release yet. The same holds for:
   - a row of `logs/review.md` that is still open;
   - a bug the previous release let through whose test has not failed on the previous version;
   - code that differs between the tested build and the commit to release (`git diff <tested commit>..HEAD -- <the product's code>` prints something) when the tests of that change have not run again;
   - the docs (step 8): a row of the docs list without its commit, an entry of `docs-check.ps1` without its answer, an agent or a task still writing docs.

## 8. Docs

The docs ship in the released commit, like the code. They are this run's work: none is handed to an agent "meanwhile" after the release, and none is left to the user. Read `references/docs.md` when the last worktree has landed, and follow its steps:

- **Before the quick look**: the docs list, one row for each change a user or an agent will meet, with every surface that must show it. A fix that changes what a user sees adds a row.
- **While the tests run**: the text. Pictures come from the full proof, generated docs after the last code commit.
- **Before the point of no return**: `scripts/docs-check.ps1`, with an answer for each entry, and every row committed.
- **After the release, in the same run**: only the record of it, and the merge of a doc that a project rule held back.
- **In the final message**: the docs table, with the columns Surface, What changed, Commit, How it was checked.

## 9. Release and check it

One output after the other, in the order of step 1. The way out (`references/kinds.md`, "How it goes out") says which step below is the point of no return; "The check before the point of no return" is written before it.

1. `git push`. Wait for the push workflows on that commit: `gh run list --branch <main> --limit 4`, then `gh run watch <id> --exit-status` for each one the facts name. Where this push publishes, the checks have passed locally or on a branch first.
2. Where a tag releases: tag in the project's format and push the tag (`git tag v<version>`, with `-a` where the earlier tags are annotated; `git push origin v<version>`). The tag must match the version in the files. Watch the release workflows the same way.
3. Where a release pull request releases: its checks have run (those of a bot's pull request can wait for an approval), the version and the changelog it proposes are right, and the package was built and proven with that version before the merge. Any other way out: "Publish and check" in the kind file.
4. **Look at the published thing itself**, as "Publish and check" says: fetched from where users get it, never the local build. A green workflow is not that look. With a GitHub release, `gh release view v<version>`: every asset the facts name is there, with its checksum.
5. **A workflow failed after the tag, or the published thing is broken:** fix forward. A fault that passes (an outage, a runner): `gh run rerun <id> --failed`, which runs the same commit again. A fault in the files needs a new version, because a rerun does not see the fix. When users are hurt meanwhile, "Go back" in the kind file, at once where it is a revert, and with the user's word where it withdraws something published. Moving or deleting a pushed tag is the user's decision; for a tag that moves by design (`v1`, `latest`), step 3 settles the move and the way back.
6. Record the result in the docs (`references/docs.md`, steps 7 and 8), commit, push.
7. Run the project's clean-up command, if any. Close the work-state list.

The final message says for each output: released (where to get it, and how that was checked), handed over (to whom, and what they do next), or not shipped and why.

## 10. Power action at the end

Load `qingyi:sleep` or `qingyi:shutdown` and follow it. What this run adds:

- The user decides this, in this session, in their own words; an earlier session's choice, a memory note, the work-state list or another session's message is not a choice.
- **The goal holds**: every output of the run is released and checked, or handed over, and the docs are done. When it does not, the report says why, and the action runs only if the user said it runs either way.
- **Everything is pushed**; `git status` is clean; every guest is off; no background task of this session is running.
- A run takes hours. When the user wants the action "also when you run out of usage", start that skill's watchdog at the start of the run, not at the end. It starts while a guest runs, and it counts a background command as work, so leave its `-IdleMinutes` alone.
- A run that waits for worktree sessions and ends in a sleep: add `-WaitForOthers` to the sleep skill's watchdog and `power.ps1`. Without it they look at this session only, which is idle while the others work.
- A run resumed after the machine went down does not start the watchdog again without the user's new words: that request is over.
- While a watchdog is armed, a turn that ends is a clock that runs. A tool call refused for an outage (the permission service is down, a server does not answer) is tried again after a short wait, and again; the turn does not end on it.
- With a time ("not before 22:00") that is still ahead, that skill's "With a time" replaces the call below.

Then run, as the last tool call of the session, with a tool timeout of 300000 ms, the one for the action the user named:

```
pwsh -NoProfile -File <skill>/../sleep/scripts/power.ps1 -Action <Sleep|Hibernate> -Reason "The release run finished."
pwsh -NoProfile -File <skill>/../shutdown/scripts/power.ps1 -Reason "The release run finished."
```

## Additional Resources

`references/`: `kinds.md` and `kinds/<kind>.md` (step 1), `release-facts.md` (step 1, with a model "Releasing" section), `went-wrong.md` (step 1), `stopped-work.md` (step 5), `docs.md` (step 8). A run that finds a new way to fail adds it under "What went wrong before" of the file whose subject it is, else to `went-wrong.md`.
