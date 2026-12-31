# Kind: Windows app

An installer or a zip that a user downloads and runs. Steps and section names in quotes are those
of `ship-release`'s `SKILL.md`. A guest test follows `qingyi:clean-vm-test`; load it when the
project has one, and for a pull request whose proof needs a clean Windows.

## Facts and state

| Fact | Where it usually is |
|---|---|
| Guest test: script, VM, account, checkpoints, memory and the least the guest may start with, report folder, how long a pass takes | the instructions; `scripts/vm/` or similar; `Get-VM`, `Get-VMSnapshot -VMName *` |
| Guest passes: the machine profile of the full pass; the smoke set; the `-Only` list of each area of the app, for the pre-pass and for reruns after a fix; the cases of the second profile; which suites run only when their code changed; the cases of the published-package pass; the shared code (the paths every page runs through) where a fix round gets a second full pass | the instructions; the switches and case lists of the test script |
| Hunt list, and the messy data the cases and the hunt use | `scripts/vm/hunt-list.md` and the fixtures beside the test script; none yet: the run builds the list from the release history |

State, in step 2:

- `Get-VM`, `Get-VMSnapshot -VMName *`, free memory, `ffmpeg`.
- The login a guest is to get still is where the test script takes it from (a host that moved to a
  gateway keeps none in the usual file).

The host runs one guest at a time. Agree with the other sessions who has the VM, and say "VM free"
when done. A guest that runs belongs to somebody, also to a session of another project (`ListAgents`,
and the processes that drive it): wait for it, never restore or stop it.

## Decisions

| Decision | Usual answer |
|---|---|
| Guest test | when the project has one: the passes its facts name |
| Guest passes | the plan of "The passes" below: a pre-pass, one full pass, the hunt, selected passes around them. New cases for new features, the update from the previous version, a run against the published release. Each part left out is named in the report with the reason |
| Anything that uses the user's accounts in the guest (a login, a token) | ask every time |

## The package

- The file names in the README's install lines are the names that the build makes.
- Build with the project's packaging command, never by copying programs out of the build folder.

## Proof

- **With a guest test**: follow `qingyi:clean-vm-test` and the project's guest notes. Add a case to
  the project's test script for each new feature, before the run.
- **Without one**: install or unpack the package into a fresh folder on this machine and run what
  its docs promise, as written. An installer that chooses its folder itself, or an app whose real data
  is on this machine, does not run here: it goes into a guest, with the rig of `qingyi:clean-vm-test`
  copied into the project, or by hand when no guest can be had and the user agrees. Write `report.md` in the report folder, summary first.
- The guest run is a long step: `../stopped-work.md`.
- The screenshots are read as `SKILL.md` says, by the method of `qingyi:clean-vm-test`, "Read to
  find defects", and its report is the one that skill requires (an Artifact `report.html` with a
  link file; `report.md` only as its fallback).
- After a finding: fix on the main branch, run the checks, package again and rerun as "The passes" says under "One fix round, then a
  selected run", into a new report folder.
- Keep the guest run short, as `qingyi:clean-vm-test` says in "Keep the run fast".
- Afterwards the guest is off (`Get-VM`); the VM and its checkpoints stay.

**For a pull request**: the package built from the branch, the cases of the change on it and on the
base's package, in the guest when the behavior depends on a clean machine.

### The passes

Plan the passes before the first one and write the plan into the work-state list. The order puts
the cheapest look first and spends the long pass once.

1. **Bugs that got out** (`SKILL.md`, step 7): their cases are written, and seen failing on the
   previous package: one guest run with `-Only` the new cases and the install cases they need.
2. **Pre-pass**, a few minutes: `-Only` the new cases, the cases of the areas this release changed,
   and the project's smoke set. What fails here is fixed before an hour is spent. A change to the
   test rig is proven here too.
3. **One full pass**, on the candidate build, on the machine profile most users have. Never choose
   its cases by the files that changed: an install, a restart or a tray case has no link to a source
   file, and defects were found by cases the change did not touch. It takes the pictures the docs
   list names (step 8), so a picture never costs a pass of its own.
4. **The hunt**, 30 minutes on the same build, before a fix of what the full pass found is built:
   `qingyi:clean-vm-test`, "Hunt for bugs". Its charters are what is new or changed in this release.
   The readers read the full pass's pictures meanwhile.
5. **Selected passes**, as the project's facts say:
   - the second machine profile (no graphics card, the small screen) runs the cases that draw or
     move;
   - a suite that needs outside servers runs when its code changed since the previous release;
   - the pass against the published package (step 9, after the tag) runs the install and update
     cases.
6. **One fix round, then a selected run.** Everything the full pass, its readers and the hunt found
   is fixed in one round ("One list, one rebuild" in `SKILL.md`), not pass by pass. The run after it
   holds:
   - the cases the fixes touch, the smoke set, and the cases that take a docs picture a fix changed;
   - ten more minutes of the hunt on the fixed build, with the fixes as its charters;
   - a reading of the pictures that changed (`compare-shots.ps1`) and of the fixed cases, not of
     every picture again. A defect that was already in the previous release and is seen only now is
     fixed and proven by its own case.
7. **At most two full passes in a run.** A fix round earns the second only when it changed the
   shared code the project's facts name: what every page runs through (start-up, the window frame,
   storage, the installer), not every library that two pages use. With no such fact, ask in step 3
   which paths count. Any full pass after the second, also after a later fix round, needs its reason
   in the work-state list first: what a selected run cannot show.

A patch release runs 1, 2, 4, 6 and the published-package pass of 5, and no full pass; its pre-pass
takes the pictures its changes touch.

`compare-shots.ps1` runs once on the full pass, against the previous release's report, and again on
the run after the fix round, against the full pass.

Say in the report what each pass left out and why. A bug that gets out later is then held against
that list, and the list is corrected.

### A login in the guest

Only a short-lived access token, never a refresh token (a renewal in the guest can end the login on
the host, and every session on it); never printed, logged or passed on a command line; no checkpoint
while it is in the guest; removed at the end. When the token would expire during the run, or does
not work, ask the user to log in by hand in the guest. Do not look for another way in.

## Update from the previous version

A case of the full pass: the previous published package installed, used, then updated to the
candidate. Its data and settings are still there, and the program reports the new version.

## Publish and check

With a guest test: run it once more against the published package, downloaded from the release. Try
its case list on the local package first, in the main run: a case that needs an installation must
have its install cases in the list, or it fails on the published files for a reason of the list
alone.

Without one: download the published package, compare its checksum, and install it once where "Proof"
allows it.

## Go back

A new patch version with the fix. Until it is out, mark the bad release (`gh release edit <tag>
--prerelease`, or a line at the top of its notes) so that a download page or an updater stops
offering it; that is the user's decision. When the app updates itself, read first what its updater
does with a release that was withdrawn.

## Cannot be undone

- A package that was downloaded stays in use, and an app that has updated itself does not go back.
- Data that the new version rewrote. The old version may not read it.

## Facts for a "Releasing" section

Lines to add to the model in `../release-facts.md`:

```markdown
- Guest test: `pwsh scripts\vm\test-release.ps1 -VmName "Test VM" -Snapshot "Clean GPU" -Gpu
  -Zip <zip> -OldZip <previous zip> -Report report\vm-test-<date>-<version>`; about 45 minutes.
- Guest passes: the full pass runs once, on `Clean GPU`. Smoke set: `-Only A1,C1,E1,H1,K1,M1`.
  Areas for the pre-pass and for reruns: install `C*,K*`; window and pages `W*,G*,N*`; tray
  `TR*`; update `U*`. Second profile: `-Snapshot "Clean" -Only <cases that draw or move>`, at
  1024x768. The `-Servers` suite runs when `crates/servers` changed since the last release. The
  published-package pass runs `-Only <the install and update cases>`. Shared code, where a fix
  round gets a second full pass: `crates/app/src/main.rs`, `crates/app/src/window/`, `crates/store/`,
  `scripts/install.ps1`. Say in the report what each pass left out.
- Hunt: 30 minutes on the candidate; conditions in `scripts\vm\hunt-list.md`; messy data in
  `scripts\vm\fixtures\` (CRLF and mixed line endings, non-ASCII names, a repository of real size).
```

## What went wrong before

- A README's way to install needed git, which a clean Windows does not have. A documented command is tested as written, on the guest, before it is believed.
- The pass against the published package listed a case that needs an installation, and no install case. It failed with every check false, and cost one more guest run.
- Twelve releases of one project shipped 31 bugs past the guest test. 22 were in behavior no case tried (messy data, a narrow window, an odd order of input), 4 passed a check that was too weak, 5 needed what the clean guest lacks, and none was traced to a case a pass had left out. More passes of the same cases would have found none of them: two full passes of one release, 3.5 hours, found no defect of the app. See "The passes" and "Bugs that got out".
- A failed tray case was called a fault of the rig. Two days later the same case failed again, and it was the app.
- The defects of the app in one release's run came from the pictures of the small-screen pass; the seven failed script checks of its full pass were all faults of the rig. Read the pictures of every profile with the same care.
- A release ran five full passes, eight hours of guest time, where the plan said one. Each fix round touched a file on a wide "shared code" list, and the readers of each new pass found more defects that the previous release already had. The hunt ran once, on the second of five builds, and gave 12 fixes in 22 minutes. Fix in one round after the full pass and the hunt, then run what the fixes touch. See "The passes".
