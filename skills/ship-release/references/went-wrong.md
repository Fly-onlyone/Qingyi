# What went wrong before

What earlier release runs met, under the step where it bites. Each entry is the reason for a
rule of `SKILL.md`, or a trap that no step names. Steps, and section names in quotes, are those
of `SKILL.md`. Read it once before the first change of a run. The kind files, `docs.md` and
`stopped-work.md` end with the entries of their own subject.

When a run finds a new way to fail, add the entry where its subject is, and put the rule it leads
to into the step where a run would need it.

## Sessions and worktrees (steps 2, 4 and 5)

- A session waiting for the user's approval looked "busy" for an hour, and one session stopped at a usage limit in the middle of a wait. Read each session's last message; keep the work-state list current.
- A session that ends without its "done" message leaves its branch as the only word: read it, run the checks on it, and take over what it still owed.
- Removing a worktree can be refused by the permission rules. Leave it and give the user the commands.

## The repository and what the run leans on (step 2)

- The host had moved its sign-in to a gateway the day before. The run learned in the middle that there was no login to hand to the guest, that the error tracker's tools had dropped out, and at the end that the report could not be published. Each is a two-minute check in step 2.
- A sync client (Proton Drive, OneDrive, Dropbox) that syncs the repository renamed `.git/HEAD`, `config`, `index`, the branch refs and working files to conflict copies ("<name> (# Name clash …)"), and git no longer knew the repository. When the repository is in a synced folder: at the start of every session, `git status` must work and no file outside the build output may carry the client's conflict mark. Look again a minute after a merge. Before long work, put the unpushed commits out of the folder's reach: a bundle outside the synced folder, and, when the user agrees, a backup branch at the remote.
- The same conflict copies inside the build output stop the compiler (rustc: "required to be available in rlib format"). Clean the build output and build again.
- A dependency audit (`cargo deny`, `npm audit`) can fail on an advisory published the same day, with no change in the repository. Follow the project's rule for it, or ask.

## Version and package (step 6)

- A package built before the version bump replaced the previous version's package of the same name. Keep the published one in a folder of its own.

## Tests (step 7, "Bugs that got out")

- A fix for a line-ending bug was released half done, and a third release followed within hours. Its new case read a summary line that the broken version printed too. A new case runs on the previous package first, and must fail there.

## Findings (step 7, "Nothing found is shipped open")

- A release was tagged with five things handed back to the user as "open": an error report a real client could cause, filed as "the test made it"; a tooltip over a menu's first row, filed as "low"; four doc pictures left in the old look because a retake cost a guest run; a scanner's alerts nobody read; a clean-up owed from the day before. The user's answer: why were these not fixed during the release. They were all fixable in the run; two belonged in a rebuild that was already under way. See "Nothing found is shipped open".
- The screenshots of the main pass were read while the rebuild for the first defect was compiling. The second defect, found by that reading, missed the rebuild and was shipped.
- A reader flagged selected text in two pictures as a possible problem. After the context was compacted it had become a "minor rig note". It was a defect two releases old. Possible problems are kept in `logs\review.md`, not in the conversation.

## Power action (step 10)

- A tool call was refused because a permission service was down; the turn ended there, at midnight, with the tag pushed and the published check not run. The session sat idle for seven hours, and the shutdown watchdog fired on a release that was not finished. The machine had slept through those hours, and the watchdog fired as the user woke it; it now ends after such a sleep.
- A resumed run found no watchdog running the morning after and started it again; the user cancelled it. The request ended when the machine went down.
