---
name: ship-release
description: This skill should be used when the user asks to "merge the worktrees and release", "ship a release", "cut a release", "cut version X", "trigger a new release", "land everything, test it and release", "land everything, test in the VM and release", or adds "then shut down", "then sleep" or "then hibernate the computer" to such a request. Runs a project's whole release train, from open worktrees to a published and checked release with its docs, and ends with the power action the user chose, if any.
---

# Ship a Release

Land every open worktree on the main branch, prove the package, publish the release, check it, bring the docs up to date, and leave the machine in the power state the user asked for. The run takes hours and the user is often away for most of it, so every decision is settled before the first change.

This skill holds the order, the decisions, and what went wrong before. The project holds its own facts: the checks, the version files, the package command, the workflows, the docs. It chains skills that already exist; load each when its step starts and follow it: `qingyi:commit`, `qingyi:clean-vm-test` when the project tests its package in a clean Windows guest, the watching method of `qingyi:watch-merge-worktree`, and `qingyi:sleep` or `qingyi:shutdown` for the power action at the end.

This skill's base directory (shown when the skill loads) is called `<skill>` below. The scripts it uses belong to the skills beside it: the session status script of `qingyi:watch-merge-worktree` at `<skill>/../watch-merge-worktree/scripts/session-status.ps1`, and the power scripts of `qingyi:sleep` at `<skill>/../sleep/scripts/power.ps1` and of `qingyi:shutdown` at `<skill>/../shutdown/scripts/power.ps1`.

## 1. Read the project's release facts

`references/release-facts.md` lists the facts a run needs and where each one usually is.

1. Look for a release section in the project's instructions: `AGENTS.md`, `CLAUDE.md`, `RELEASING.md`, `CONTRIBUTING.md`.
2. Find each fact it does not state in the repository, as the reference says. Change nothing yet.
3. Facts found this way go to the user in step 3, with the decisions. Offer to write them as a "Releasing" section into the project's instructions, so the next run reads them.

## 2. Find the state (change nothing)

- `git worktree list`; for each worktree `git -C <path> status --porcelain` and `git -C <path> log <main>..HEAD --oneline`. `.git/worktrees/<name>/locked` names the session that holds a worktree.
- `pwsh -NoProfile -File <skill>/../watch-merge-worktree/scripts/session-status.ps1 -Repo <repo root>` and `ListAgents`: which sessions are busy, which one owns which worktree, and what each said last.
- `git status` on the main branch: uncommitted work there ships too, or is set aside. It is never ignored.
- The current version, the newest tag, and what is in the package output folder.
- When the project tests in a guest: `Get-VM`, `Get-VMSnapshot -VMName *`, free memory, `ffmpeg`.
- What the run will lean on, tried now and not in the middle: the tools a gate reads through (an error tracker's tools, the report's publisher) answer; the login a guest is to get still is where the test script takes it from (a host that moved to a gateway keeps none in the usual file).
- What is already owed: open items of the work-state list, a scanner's open alerts, a clean-up the user was left with. The release settles them or step 3 asks about them. They are not found again in the final message.
- What the previous release let through: the fixes since its tag for bugs it shipped (`git log v<previous>..HEAD --oneline --grep "^fix"`, then read which of them were already wrong in that release), the error tracker's issues on that version, what the user reported. Each is work for step 7, "Bugs that got out", before the first pass.
- What the docs will owe: the changes since the previous tag that a user or an agent will meet. They start the docs list of step 8.

Never `cd` into a worktree: the shell then holds its folder and `git worktree remove` fails with "Permission denied". Use `git -C`.

## 3. Settle the decisions

Ask them in rounds with `AskUserQuestion`, each with a recommended answer. Look facts up; ask only for decisions.

| Decision | Usual answer |
|---|---|
| Release facts found in step 1 but not written down | confirm them; offer the "Releasing" section |
| Uncommitted work on the main branch | commit it, split by concern |
| A worktree whose session is still busy | wait for all of it; never merge half a feature |
| A worktree with no commits | ask whether work is about to start there before removing it |
| Version | minor bump for features, patch for fixes, major for a breaking change |
| Guest test | when the project has one: the passes its facts name |
| Restarting work stopped for memory or a usage limit | always, without asking (section "Memory and stopped work") |
| Anything that uses the user's accounts in the guest (a login, a token) | ask every time |
| A finding of any severity, from a case, a screenshot, a log, an error report or a picture meant for the docs | fix it before the tag, rerun what it touches (section 7, "Nothing found is shipped open") |
| A finding the run cannot fix (a design choice, days of work) | ask before the tag: fix first, ship as a known issue, or hold the release. Never decide it alone and list it afterwards |
| Items already owed that the release meets (step 2) | do them in the run; ask only where one needs the user's word |
| Guest passes | the plan of section 7, "The passes": a pre-pass, one full pass, the hunt, selected passes around them. New cases for new features, the update from the previous version, a run against the published release. Each part left out is named in the report with the reason |
| Bugs the previous release let through (step 2) | each gets a case that fails on the previous package, before the first pass |
| Docs | every surface the facts name, in the tagged commit; after the tag only the record of the release (step 8). None is left for the user |
| Power action at the end | none, unless the user names one (section 10) |
| Power action when no release came out | none, unless the user says it runs either way |

Write the answers into the work-state list (`work_state_write`), so a later session can pick the run up. Leave the power action out of it: a later session asks again.

The user may change an answer at any time. The latest word counts, also when it takes a power action back.

## 4. Work with the other sessions

A worktree is finished when its session says so, not when its folder looks clean. Watch the sessions as `qingyi:watch-merge-worktree` does: subscribe with `notify_when_idle`, and learn what a session waits for from its last message, which the status script prints. Never ask a peer for its status.

- At the start, send each owning session one message (`SendMessage` with `notify_when_idle: true`): what the release waits for; that it must commit with the project's checks passing, leave the worktree clean, and not merge or push; and that its final message must say "<name> done" and what the guest test should look at.
- A session that looks busy may be waiting for the user: a plan to approve, a look to tune by eye, a sign-in. Its last message shows it. Tell the user at once which sessions wait for them.
- Tell every session each time the main branch moves, with the commit and what it touches. Sessions build on each other (one may rebase onto another's merge), so land finished branches early instead of holding them all for the end.
- The host runs one guest at a time. Agree who has the VM, and say "VM free" when done.
- An idle notice comes once; subscribe again with the next message. After a restart a session gets a new `[ref]`; a name the user gave stays, and a name Claude Code made up can change. Run the status script again and use the name it prints. A usage limit stops every session at once; the work-state list is how the run goes on.
- Arm a `Monitor` on the branch heads and the lock files as a fallback. Do not poll. Without these tools, read the branch heads when a background job reports.

## 5. Land the work

1. Run the project's checks on the main branch, then commit its uncommitted work (`qingyi:commit`), one commit per concern. When one file holds two concerns, split by hunk: save `git diff -- <file>` to the scratchpad, keep the wanted hunks, `git apply --cached --recount <patch>`.
2. Merge one branch at a time: `git merge <branch> --no-edit`. Run the checks after each merge.
3. On a conflict, keep both sides' intent and prove the result with the checks. Ask the owning session when the intent is unclear. Never `git merge --abort`, `git reset --hard`, `git branch -D`, a force push or `--no-verify` without the user.
4. Before removing a worktree, move its git-ignored deliverables (test reports, screenshots) to the same path in the main checkout: removal deletes them. Then `git worktree remove <path>` and `git branch -d <branch>`. Leave a worktree alone while the process that locked it is alive.

## 6. Version and package

1. Get the previous published package first, into a folder of its own (for example `dist/old/`). A package built before the bump has the old version's name and replaces the published one. On GitHub: `gh release download v<previous> --pattern "<asset pattern>" --dir <folder>`, then check it against its published checksum.
2. Bump the version in every file the facts name. Refresh the lockfile as the facts say. Commit as `chore(release): v<version>`.
3. Build the package with the project's command.

## 7. Test the package

- **With a guest test**: follow `qingyi:clean-vm-test` and the project's guest notes. Add a case to the project's test script for each new feature, before the run.
- **Without one**: install or unpack the package into a fresh folder on this machine and run what its docs promise, as written.
- Run long tests detached, with the output sent to a log file, and follow that file. Wait for a guest run with foreground calls of a few minutes each: a background waiter is the first thing stopped when the host runs low on memory beside a guest, and nothing then wakes the session.
- Every screenshot is read to find defects, not to confirm the cases, by a reader agent other than the one that ran the passes. This run starts the reader and writes what it names into `logs\review.md`: `qingyi:clean-vm-test`, "Read to find defects". For a guest test, the report is the one `qingyi:clean-vm-test` requires (an Artifact `report.html` with a link file; `report.md` only as its fallback). For a test without a guest, write `report.md` in the report folder, summary first.
- A finding: fix on the main branch, run the checks, package again, rerun as "The passes" says under "After a fix", into a new report folder. Which findings: all of them, see "Nothing found is shipped open" below.
- Keep the guest run short, as `qingyi:clean-vm-test` says in "Keep the run fast".
- Afterwards the guest is off (`Get-VM`); the VM and its checkpoints stay.

### The passes

Plan the passes before the first one and write the plan into the work-state list. The order puts the cheapest look first and spends the long pass once.

1. **Bugs that got out** (below): their cases are written, and seen failing on the previous package.
2. **Pre-pass**, a few minutes: `-Only` the new cases, the cases of the areas this release changed, and the project's smoke set. What fails here is fixed before an hour is spent. A change to the test rig is proven here too.
3. **One full pass**, on the candidate build, on the machine profile most users have. Never choose its cases by the files that changed: an install, a restart or a tray case has no link to a source file, and defects were found by cases the change did not touch. It takes the pictures the docs list names (step 8), so a picture never costs a pass of its own.
4. **The hunt**, 30 minutes on the same build: `qingyi:clean-vm-test`, "Hunt for bugs". Its charters are what is new or changed in this release.
5. **Selected passes**, as the project's facts say:
   - the second machine profile (no graphics card, the small screen) runs the cases that draw or move;
   - a suite that needs outside servers runs when its code changed since the previous release;
   - the pass against the published package (step 9) runs the install and update cases.
6. **After a fix**: the cases it touches and the smoke set. A fix that changes a file under the shared code the project's facts name (start-up, the window frame, storage, the installer) gets the full pass again. With no such fact, ask in step 3 which paths count. A fix that changes what a picture of the docs shows also reruns the cases that take that picture.

A patch release runs 1, 2, 4 and 6, and no full pass; its pre-pass takes the pictures its changes touch.

Say in the report what each pass left out and why. A bug that gets out later is then held against that list, and the list is corrected.

### Bugs that got out

A release that tests only what is new learns nothing from the last one. Before the first pass:

1. List what the previous release shipped broken (step 2).
2. For each, say why the test missed it, and change the test in that way: the table "A bug that got out" in `<skill>/../clean-vm-test/references/bug-hunt.md`.
3. Run each new case on the previous published package, which step 6 put in a folder of its own: one guest run with `-Only` the new cases and the install cases they need. Each must fail there and pass on the candidate. A case that passes on both proves nothing about that bug.
4. Add each bug's condition, with its siblings, to the project's hunt list. A project that has none builds it now, from its whole release history.

Without a guest test, do the same with what the project has: a test that fails on the previous version.

### Nothing found is shipped open

The user asked for a release that was tested, not for a list of what the test found. A finding that the final message hands back as "open, yours to decide" was a job this run left undone.

1. **Read everything before building the fix.** Every screenshot, the logs, the error reports and the pictures taken for the docs of a pass are read first, and only then is the list of findings made. A review that comes back after the rebuild has started misses that rebuild.
   - **A possible problem is a finding until a probe closes it.** What a reader, the hunter or the error check raises is written to `logs\review.md` in the report folder at once, in their words. Only a probe closes a row, as `qingyi:clean-vm-test` defines it in "Read to find defects": the defect or its cause shown, the step done by hand, or three more passing runs after the same preceding cases. A rerun of the case alone, a summary, a guess at the cause, or a context that was compacted does not.
   - **"The rig did it" needs proof.** A failed case is the app's until the wrong line of the script is shown and the case passes after its fix, or the step is done by hand with a picture of the right result.
2. **One list, one rebuild.** Every finding on the list goes into the same fix round: the failed case, and also the wrong tooltip, the noisy log line, the picture that does not show what its case is about.
3. **Severity does not decide what ships.** "Low" decides the order, never whether. Cosmetic defects, error reports that say nothing a developer can act on, and leftovers are fixed before the tag like a failed case.
4. **"The test made it" is not a verdict.** When a case makes an error on purpose, ask whether a user or another program can make the same one in normal use. If so, the product is wrong: fix it there. A list of expected errors in the test script is for what only the test can make.
5. **Pictures for the docs are judged like cases.** One that is half drawn, shows test data or misses its subject is taken again (step 8), after its capture is fixed, before the docs are committed. Docs never go out with old and new pictures mixed because a retake cost a guest run.
6. **What the run cannot fix is asked, before the tag.** `AskUserQuestion`: fix first, ship as a known issue, or hold the release. Shipped as a known issue, it goes into the changelog or the known issues of the docs, in the release's own commit.
7. **The check before the tag.** Write the list of everything found since the run began, each with its state: fixed and rerun, or decided by the user. One entry without either: no tag yet. The same holds for:
   - a row of `logs\review.md` that is still open;
   - a bug the previous release let through whose case has not failed on the previous package;
   - code of the app that differs between the tested build and the tag's commit (`git diff <tested commit>..HEAD -- <the app's code>` prints something) when the cases of that change have not run again;
   - the docs (step 8): a row of the docs list without its commit, an entry of `docs-check.ps1` without its answer, an agent or a task still writing docs.

A login handed to the guest follows these rules: only a short-lived access token, never a refresh token (a renewal in the guest can end the login on the host, and every session on it); never printed, logged or passed on a command line; no checkpoint while it is in the guest; removed at the end. When the token would expire during the run, or does not work, ask the user to log in by hand in the guest. Do not look for another way in.

### Memory and stopped work

The run owns the machine's memory and never stops to ask about it. The user is away and cannot answer.

- **Before a heavy build, read the free memory.** On a 16 GB host:
  - one heavy build at a time, with the build tool's parallelism lowered (cargo: `CARGO_BUILD_JOBS=2`);
  - at most two worktree agents building at once;
  - no build while a guest runs.
- **Long steps must survive Claude Code's low-memory reaper**, which stops background commands and agents. This covers a full test suite, a wiki or docs sync, the package build and a guest run.
  - Run them as foreground commands under the tool's time limit, or as a scheduled task of the current user (`Register-ScheduledTask`, then `Start-ScheduledTask`) that writes to a log.
  - Wait for them in foreground chunks of under 5 minutes, reading the log.
- **When Claude Code stops a command or an agent for low memory, or a usage limit stops it:**
  - start it again at once, with less parallelism. This is not a question for the user;
  - reclaim memory and disk first: the build output (`target/`) of worktrees already merged, and this run's own idle helpers.
- **When a step keeps dying after two tries at lower parallelism**, run the work one step at a time. Close only the processes this run started.
- **A bug that shows up along the way** (a flaky test, a tool that breaks) is fixed in the run, as "Nothing found is shipped open" says. It is not handed to the user.

## 8. Docs

The docs ship in the tagged commit, like the code. They are this run's work: none is handed to an agent "meanwhile" after the tag, and none is left to the user. The surfaces, and when each may change, are in `references/release-facts.md`, "The docs of a release".

1. **The docs list**, made when the last worktree has landed, before the pre-pass, and kept in the work-state list: one row for each change a user or an agent will meet, with every surface that must show it (changelog line, README, guide page, picture, agent instructions), or "no docs" and why. A fix that changes what a user sees adds a row.
2. **Text while the passes run; pictures from the full pass**, read by the reader like the pictures of the cases. A fix that changes what a picture shows retakes it in its rerun.
3. **Replace what became wrong**: the status line, the sentence, the example. No new paragraph for each release; what the run found belongs to the changelog and the commit.
4. **Generated docs last**, after the last code commit, and again after a later fix.
5. **Run the check** after the generated docs, and again after any later commit: `pwsh -NoProfile -File <skill>/scripts/docs-check.ps1 -Repo <repo root> -Version <version>`, with the switches the facts give. It lists text that still names an old version as the current one, pictures older than the code they show or used by no page, and generated docs behind the code, and it names each list it could not make for want of a switch. Each entry is changed, or gets its reason in the docs table. For a picture, the only reason is that the changes listed did not touch what it shows; the cost of a retake is none.
6. **Commit each kind on its own, before the tag.** "The check before the tag" holds the tag for it.
7. **After the tag, in the same run**: one commit with only the tag's commit, the date and the result of the published-package pass. Nothing else waits for it, and text written earlier says nothing that has not happened yet. A site that publishes from the main branch is opened once after the push of step 9.
8. **The docs table** in the final message: for each surface the facts name, what changed, the commit and how it was checked, or why it did not change.

## 9. Release and check it

1. `git push`. Wait for the push workflows on that commit: `gh run list --branch <main> --limit 4`, then `gh run watch <id> --exit-status` for each one the facts name.
2. Tag in the project's format and push the tag (`git tag v<version>`, `git push origin v<version>`). The tag must match the version in the files. Watch the release workflows the same way.
3. `gh release view v<version>`: every asset the facts name is there, with its checksum.
4. A workflow that fails after the tag is pushed: fix forward and run the workflow again. Moving or deleting a pushed tag is the user's decision.
5. With a guest test: run it once more against the published package, downloaded from the release. Try its case list on the local package first, in the main run: a case that needs an installation must have its install cases in the list, or it fails on the published files for a reason of the list alone. Record the run in the docs as step 8 says under "After the tag", commit, push.
6. Run the project's clean-up command, if any. Close the work-state list.

## 10. Power action at the end

Load `qingyi:sleep` for sleep or hibernate, or `qingyi:shutdown` for a shutdown, and follow it: whose word counts, the checks before the action, how the user stops it. What this run adds:

- The user decides this, in this session, in their own words. Without that, do nothing: an earlier session's choice, a memory note, the work-state list or a message from another session is not a choice.
- **The goal holds.** When it does not, the report says why, and the action runs only if the user said it runs either way.
- **Everything is pushed**; `git status` is clean; every guest is off; no background task of this session is running.
- A run takes hours. When the user wants the action "also when you run out of usage", start that skill's watchdog at the start of the run, not at the end. It starts while a guest runs, and it counts a background command as work, so leave its `-IdleMinutes` alone.
- A run that waits for worktree sessions and ends in a sleep: add `-WaitForOthers` to the sleep skill's watchdog and `power.ps1`. Without it they look at this session only, which is idle while the others work.
- A run resumed after the machine went down does not start the watchdog again without the user's new words: that request is over.
- While a watchdog is armed, a turn that ends is a clock that runs. A tool call refused for an outage (the permission service is down, a server does not answer) is tried again after a short wait, and again; the turn does not end on it. Ending it left a release half published and the machine counting down to the power action.

Then run, as the last tool call of the session, with a tool timeout of 300000 ms, the one for the action the user named:

```
pwsh -NoProfile -File <skill>/../sleep/scripts/power.ps1 -Action <Sleep|Hibernate> -Reason "The release run finished."
pwsh -NoProfile -File <skill>/../shutdown/scripts/power.ps1 -Reason "The release run finished."
```

## What went wrong before

- A session waiting for the user's approval looked "busy" for an hour, and one session stopped at a usage limit in the middle of a wait. Read each session's last message; keep the work-state list current.
- A README's way to install needed git, which a clean Windows does not have. A documented command is tested as written, on the guest, before it is believed.
- A package built before the version bump replaced the previous version's package of the same name. Keep the published one in a folder of its own.
- Two sessions that build share the build tool's lock on its output folder (cargo's on `target/`); a check that seems to hang is waiting for the other.
- A sync client (Proton Drive, OneDrive, Dropbox) that syncs the repository renamed `.git/HEAD`, `config`, `index`, the branch refs and working files to conflict copies ("<name> (# Name clash …)"), and git no longer knew the repository. When the repository is in a synced folder: at the start of every session, `git status` must work and no file outside the build output may carry the client's conflict mark. Look again a minute after a merge. Before long work, put the unpushed commits out of the folder's reach: a bundle outside the synced folder, and, when the user agrees, a backup branch at the remote.
- The same conflict copies inside the build output stop the compiler (rustc: "required to be available in rlib format"). Clean the build output and build again.
- A 16 GB host ran out of memory with a 4096 MB guest beside the builds, and Claude Code stopped the guest run; a smaller guest held. Never build a release while the guest runs. A run stopped for memory is started again at once (see "Memory and stopped work").
- A session that ends without its "done" message leaves its branch as the only word: read it, run the checks on it, and take over what it still owed.
- A dependency audit (`cargo deny`, `npm audit`) can fail on an advisory published the same day, with no change in the repository. Follow the project's rule for it, or ask.
- Removing a worktree can be refused by the permission rules. Leave it and give the user the commands.
- A release was tagged with five things handed back to the user as "open": an error report a real client could cause, filed as "the test made it"; a tooltip over a menu's first row, filed as "low"; four doc pictures left in the old look because a retake cost a guest run; a scanner's alerts nobody read; a clean-up owed from the day before. The user's answer: why were these not fixed during the release. They were all fixable in the run; two belonged in a rebuild that was already under way. See "Nothing found is shipped open".
- The screenshots of the main pass were read while the rebuild for the first defect was compiling. The second defect, found by that reading, missed the rebuild and was shipped.
- A background command that waited for the guest run was stopped by Claude Code for low memory, and nothing was left to wake the session. Wait in the foreground.
- A tool call was refused because a permission service was down; the turn ended there, at midnight, with the tag pushed and the published check not run. The session sat idle for seven hours, and the shutdown watchdog fired on a release that was not finished. The machine had slept through those hours, and the watchdog fired as the user woke it; it now ends after such a sleep.
- A resumed run found no watchdog running the morning after and started it again; the user cancelled it. The request ended when the machine went down.
- The host had moved its sign-in to a gateway the day before. The run learned in the middle that there was no login to hand to the guest, that the error tracker's tools had dropped out, and at the end that the report could not be published. Each is a two-minute check in step 2.
- The pass against the published package listed a case that needs an installation, and no install case. It failed with every check false, and cost one more guest run.
- A release run stopped twice to ask whether to restart a build that Claude Code had stopped for low memory. The owner was away, and the answer is always yes: restart with less parallelism.
- Twelve releases of one project shipped 31 bugs past the guest test. 22 were in behavior no case tried (messy data, a narrow window, an odd order of input), 4 passed a check that was too weak, 5 needed what the clean guest lacks, and none was traced to a case a pass had left out. More passes of the same cases would have found none of them: two full passes of one release, 3.5 hours, found no defect of the app. See "The passes" and "Bugs that got out".
- A fix for a line-ending bug was released half done, and a third release followed within hours. Its new case read a summary line that the broken version printed too. A new case runs on the previous package first, and must fail there.
- A failed tray case was called a fault of the rig. Two days later the same case failed again, and it was the app.
- A reader flagged selected text in two pictures as a possible problem. After the context was compacted it had become a "minor rig note". It was a defect two releases old. Possible problems are kept in `logs\review.md`, not in the conversation.
- The defects of the app in one release's run came from the pictures of the small-screen pass; the seven failed script checks of its full pass were all faults of the rig. Read the pictures of every profile with the same care.
- One project's release notes were right in all twelve releases, and the docs around them were not: the README named the previous version as the current one at three tags, the roadmap and the guide were written after the tag, pictures in the old look were listed as leftovers, a guide to merge was left to the user. Nothing checked them. See step 8.

## Additional Resources

- **`references/release-facts.md`**: the facts a release needs, where to find each, the docs of a release by surface, and a model "Releasing" section for a project's instructions.
- **`scripts/docs-check.ps1`**: lists what the docs still owe (step 8). It only reads; `-Ref <tag>` checks a published release.
