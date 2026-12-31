# Baseline: the reviews of 2026-12-15 and 2026-12-18

The first review is below. The second, of one release, is the last section. The next one
starts from 2026-12-18 (`find --since 2026-12-18`), compares with both, and checks the rules
of both tables against the runs made after that date.

## What was reviewed

- 12 sessions that called `ship-release` or `clean-vm-test`, 2026-11-15 to 2026-12-14.
- CodeWiki (`D:\CodeWiki`): twelve releases, v0.1.0 (11-15) to v0.9.0 (12-11), and about
  110 guest-test report folders.
- Rich (`D:\Rich`): v1.1.0, one guest run.
- Qingyi itself: 6.2.0 and 6.4.0, released with `ship-release` and no guest test.
- The owner's 513 typed prompts in the CodeWiki sessions.

## Bugs that got out (CodeWiki)

31 bugs that one release shipped and a later one fixed. The class rests on the commit
message for most rows; the transcripts confirmed the rows marked T.

| Class | Bugs |
|---|---|
| No case | 22 |
| Weak check | 4 |
| Not in the guest | 5 |
| Left out | 0 traced |
| Late fix | 0 traced |

| # | Bug (fix commit) | Fixed in | Class |
|---|---|---|---|
| 1 | Graphics card offered on a machine without one (`8705491`) | 0.3.0 | No case |
| 2 | Update and models page wait 18 s while a model embeds (`3997dbe`) | 0.3.0 | Not in the guest |
| 3 | Dead-path and dependency false alarms on a real repository (`512307e` and four more) | 0.3.0 | No case |
| 4 | Error banner stays across pages (`02f8b3f`) | 0.4.0 | No case |
| 5 | Recovered graphics device loss sent as error reports (`24d83bc`) | 0.4.0 | Not in the guest |
| 6 | Wiki-map folder link says "not found" (`8884091`) T | 0.5.0 | No case |
| 7 | Notes stuck waiting after a sync that changed no fact (`092ea22`) | 0.5.0 | No case |
| 8 | Right-click leaves a row highlighted (`da402a1`) | 0.5.0 | No case |
| 9 | Toolbar, Score column and Home title break at about 1000 px or 125% (`4ac5cda`, `f1842a0`, `04d3137`) T | 0.5.0 | No case; three of them were in the pictures before the 0.4.0 tag |
| 10 | Shortcuts dead while Home's search has the focus, or on first start (`0cdb3c6`, `b2300b0`) T | 0.6.0 | No case |
| 11 | Start-argument page waits for input on a window with no card (`6f00c60`) T | 0.6.0 | No case |
| 12 | CRLF and LF hash differently (`bc4e053`) T | 0.6.1 | No case; the guest's sample was nearly all LF |
| 13 | Briefs say STOP in a CRLF repository: the 0.6.1 fix was half a fix (`e59cd4a`, `ebedabd`) T | 0.7.0 | No case; the new case read a summary line |
| 14 | Sign-in "cursor position" line sent as a report (`783c867`) T | 0.8.0 | No case |
| 15 | Background graph vanishes in narrow panes (`70c2363`, `00c8840`) | 0.8.0 | No case |
| 16 | Bridge sends an error report when the client leaves early (`3477147`) T | 0.8.1 | Weak check: the Error line was accepted as expected |
| 17 | Suggestion list blends into the page (`a33b672`, `5b7fd10`) T | 0.8.1 | Weak check |
| 18 | Tooltip over an open menu (`7bdc8cb`) T | 0.8.1 | Weak check: filed as "low" and shipped |
| 19 | Title-bar press starts a text selection (`431a6cf`) T | 0.8.1 | Weak check: in the pictures for two releases |
| 20 | Missing note file gives 500, not 404 (`2f3a124`) | 0.9.0 | No case |
| 21 | `get_architecture` fails on one gone note (`c127ea1`) | 0.9.0 | No case |
| 22 | Coverage page shows an error banner when no report exists (`0ca8e55`) | 0.9.0 | No case |
| 23 | Path scrub leaves a file name with spaces in a report (`f763078`) | 0.9.0 | No case |
| 24 | 0.8.1 cannot load a wiki written by a newer version (`8e8fa4d`) | 0.9.0 | No case |
| 25 | Waiting counts disagree with the queue, and four more of that kind (`54777d4` and four more) | 0.9.0 | No case |
| 26 | Sync fails after a module moves crates (`548db2f`) | 0.9.0 | Not in the guest |
| 27 | Scan of a repository with glob cycles never ends (`f7fb05d`) | 0.9.0 | Not in the guest |
| 28 | Health and Security false alarms (`b222974`, `b91df75`) | 0.9.0 | No case |
| 29 | Dead path counted in a folder that exists only where it was built (`015a272`) | 0.9.0 | Not in the guest |
| 30 | Search ranking: symbols crowd out notes (`637ae51` and three more) | after 0.9.0 | No case |
| 31 | Note submit fails with OS error 1224 under 16 writers (`e4bf7a1`, `6cf9c63`) | after 0.9.0 | Not in the guest |

Outside CodeWiki: Rich 1.1.0 was tagged with its AI Usage widget never loaded in the guest,
with "no autostart after reboot" explained and not looked at, and with the final package
built after the last guest run. No defect was shown in any of the three.

## What the owner met

24 defects reported from use, about two per release; six tied to a stated shipped version.

| Trigger | Defects |
|---|---|
| Real data or state (CRLF, a wiki from a newer build, an empty state, a large wiki) | 7 |
| Looks | 3 |
| An order of input, or a resize | 3 |
| Timing | 2 |
| Other (development tooling, a missing option, the environment, install) | 4 |
| Update, speed, hardware, account, unclear | 5 |

None came from a first install on a clean machine.

The owner's words:

- 2026-11-30 00:23: "WHY YOU DON'T FIX THESE DURING SHIP TASK"
- 2026-11-30 00:25: "UPDATE TO SHIP SKILL TO NOT MEET THESE STUPID THING AGAIN"
- 2026-12-10 00:06: "the ship workflow need to find any bugs happened and fix before release"
- 2026-12-11 01:40: "i can't hang there to answer anything, you must solve it all yourself and fix all bugs happened."
- 2026-11-27 10:36: "sometimes i noticed in recording that script hang out too long before continuing a new action"
- 2026-11-22 11:36: "there's just a minor change, reduce the test and ship now"

## The runs

| | |
|---|---|
| A full pass | 44 to 76 minutes (95 to 102 before the speed work of 11-27) |
| Guest runs on the 0.9.0 release day | eleven, about five hours together |
| Results a script cannot judge (`note`) | about 15 percent |
| Failed script checks of the full passes | mostly faults of the rig: 0.9.0 had 7 of 7; four of the five single failures before it |
| Defects of the app in 0.9.0 | three, all from the pictures of the small-screen pass |
| Two full passes of 0.5.0 | 3.5 hours, no defect of the app |
| Defects found through cases the change did not touch | the tray icon (0.2.0), the title-bar selection (0.8.1) |

## Docs that were missed

CodeWiki has no changelog file. Its docs for a release are: the highlights in
`docs\releases\<version>.md` (they head the release notes), `ROADMAP.md`, the README's
status line and feature list, `AGENTS.md`, the generated wiki in `obsidian\`, and the user
guide in `docs\guide\` with its pictures, which GitBook publishes from `main`.

| Kind of miss | Releases | Evidence |
|---|---|---|
| A version or "current" text not changed | 0.6.0, 0.6.1, 0.9.0 | README said "Status: version 0.5.0" at the 0.6.0 tag, "0.6.0" at the 0.6.1 tag, and says "0.8.1" at the 0.9.0 tag and still on 2026-12-15. The README's `git tag` example has named an old version since 0.4.0 |
| Docs written after the tag | 0.6.0, 0.6.1, 0.9.0 | 0.6.0: "Tag v0.6.0 pushed… Meanwhile an agent updates ROADMAP and the README status line"; the docs landed 30 minutes later (`267e18d`), the wiki 2.5 hours later (`cd1a673`). ROADMAP said "not tagged when this was written" at the 0.9.0 tag |
| The guide and its pictures behind the app | 0.8.0, 0.8.1, 0.9.0 | 0.8.0: the guide named themes that no longer existed, for 7 to 8 hours; four pictures left in the old look. 0.8.1: pictures two days late. 0.9.0: two pictures listed as "small leftovers"; six pictures on 2026-12-15 predate the sidebar's new controls; one picture is used by no page |
| Highlights or features missing | 0.1.0 to 0.3.1, 0.4.0, 0.5.0, 0.9.0 | no highlights file before 0.4.0; the 0.9.0 highlights omit the sidebar filter, collapse all, find and the motion work; the README got Ctrl+wheel zoom 5 days late and never names toasts |
| The record of the published run days late | 0.8.1, 0.9.0 | two and three days after the tag |
| Left to the owner, or done only when asked | 0.6.0, 0.8.0, 0.9.0, Qingyi 6.2.0 | "one step is left for you: merging the user guide"; "retake the settings-search guide picture"; "update the readme then commit and push" |
| Generated docs not regenerated | 0.6.0 | six code commits after the last wiki sync |

Clean in all twelve releases: the release bodies on GitHub (each holds its highlights), the
assets and their checksums, the docs of the 31 tools, the plugin versions, and `AGENTS.md`
(109 paths and 25 switches it names all exist).

Three causes recur:

1. The docs step ran after the tag, or was handed to an agent "meanwhile".
2. A picture costs a guest run, so it was listed as open and not taken again. The rule
   "Pictures for the docs are judged like cases" existed from 11-30 and was not followed in
   0.9.0.
3. Nothing checks the texts that name the version.

In this repository: `CLAUDE.md` still says "Last Synced Commit: `5ebe3f5` (2025-01-12)".

## Decided by the owner on 2026-12-15

- One full pass per release; everything around it selected; a 30-minute hunt added.
- The skills change now. CodeWiki's own rig changes at its next release, through the step
  "Bugs that got out".

## Rules added, and how each shows in a run

Since the split by kind (2026-12-31) the rules of `ship-release` stand in these files of its
folder: "The passes" in `references/kinds/windows-app.md`; "Bugs that got out" and "Nothing found is
shipped open" in `SKILL.md`, step 7; the docs rules in `references/docs.md`; memory and stopped work
in `references/stopped-work.md`. "7" and "8" below name the step.

| Rule (where) | It was followed when |
|---|---|
| Pass plan: pre-pass, one full pass, selected rest (`ship-release` 7) | the report folders of a release hold one full pass, and a short selected run before it |
| Bugs that got out: a case that fails on the previous package (`ship-release` 7) | the run says a new case failed on the previous package; `scripts\vm\hunt-list.md` exists in the project |
| Hunt (`clean-vm-test`, `bug-hunt.md`, `hunt.ps1`) | `hunt\steps.jsonl` in a report folder; the report has a "Hunt" section |
| A look at the log after every case (`test-template.ps1`, `Get-GuestAppErrors`) | results named `<case>-errors`, or the project's own check of that kind |
| Picture comparison (`compare-shots.ps1`) | `logs\shots-diff.md` in the report folder |
| Possible problems closed only by a probe (`logs\review.md`) | the file exists and has no open row at the tag |
| A failed case is the app's until the rig is proven wrong | each failed case called a rig fault has a row in `review.md` with its proof |
| The report names what found each finding | a "found by" column in the report's findings |
| The window-state, data-state, error-path and second-copy cases | cases of those groups in the project's test script; messy data as a fixture |
| Docs in the tagged commit (`ship-release` 8) | no docs commit about a release after its tag, other than the record of the published run, on the same day |
| The docs check before the tag (`docs-check.ps1`) | at the tag, `docs-check.ps1 -Ref <tag>` lists nothing the run's docs table does not explain |
| Pictures from the full pass | no picture of the guide is older than the code it shows at the tag; no "leftover" picture in the final message |
| The docs table in the final message | the run's last message holds one row for each surface, with its commit and its check |

`docs-check.ps1` at `v0.9.0` of CodeWiki, on 2026-12-15, to compare the next release with:
one file that names 0.8.1 and not 0.9.0 (the README's status line), four lines that name an
older version as the present one (three of them wrong: two "as in `0.6.x`" examples and
`git tag v0.6.0`), six pictures 68 to 74 commits behind the app's code, one picture no page
uses.

`python <skill>/scripts/release_sessions.py reports --repo <repo> --since 2026-12-15` shows
the files of rows 3 to 6.

## The review of 2026-12-18: CodeWiki 0.9.1

One session (2026-12-16 12:49 to 12-17 19:35 UTC, skills of 6.7.1), one release: `v0.9.1` on
`3c41f53`. One release proves little.

**What 0.9.0 let through.** The owner met three, and none had a case: search showed no notes
(12-15, "why no note result of test even though there're many test note in wiki", `678d0f6`),
the settings help text stacked its lines (12-16, `60f3b32`), os error 1224 on note submits
(Sentry, 12-14, `837d646`). The history shows about 15 groups of fixes; by commit message: no
case 9, weak check 3, looks only 2, tidy data 1, machine profile 1, not in the guest 1.
Nothing was reported against 0.9.1 in its first day.

| Rule of 12-15 | Followed | What it gave |
|---|---|---|
| A case that fails on the previous package | yes: VM1, SK1, SS1 failed on 0.9.0 first | the three bugs the owner met have cases |
| Hunt list, a separate hunter | yes, once: 62 steps in 22 minutes, on the second of five builds | 17 rows, 12 fixes |
| Readers, `review.md`, closed by a probe | yes; 0 open rows at the tag | about 20 defects, most of them already in 0.9.0 |
| A failed case is the app's until the rig is proven wrong | yes | about 25 faults of the rig told apart; KY1 was the app's |
| Picture comparison | in three of five full passes | no defect by itself; it ordered the reading |
| One full pass | no: five (87, 81, 107, 106, 100 minutes) | nothing |
| A look at the log after every case | not in CodeWiki's rig (one check per run, ER9) | no result named `-errors` |
| Docs in the tagged commit | partly: README right at the tag; roadmap entry, guide and 28 pictures after it | a right status line |
| The docs check before the tag | run; its 31 pictures set aside for a reason the skill did not allow | the check counted from the wrong commit |
| The docs table | two columns, no commit, no check | nothing |
| The check before the tag | not determined: no written list in what the run said | not determined |

Time: 30 h 41 min of wall time. 8 h 54 min of it the machine was off (the shutdown watchdog,
see `power-review`), about 8 h were the five full passes, and the package was built six times
(71 to 14 minutes).

**Rules added on 2026-12-18, and how each shows in a run**

| Rule (where) | It was followed when |
|---|---|
| One fix round, then a selected run; a second full pass only for the shared code; a third needs a written reason (`ship-release` 7, "The passes") | at most two report folders of a release hold a full pass; a third has its reason in what the run said |
| The hunt before any fix, and ten minutes more on the fixed build | two `hunt\steps.jsonl` of a release, the first older than the first fix commit |
| Later runs read the changed pictures, not all again | `shots-diff.md` in the full pass and in the run after the fix round |
| The release's own roadmap or changelog entry in the tagged commit (`ship-release` 8) | at the tag, the entry names the version |
| A project rule that puts a doc after the tag moves only the merge | the doc's commits are older than the tag; its merge is the same day |
| `docs-check.ps1 -PictureBuild` | the run names the build; the list holds only commits after it |
| The docs table has four columns | Surface, What changed, Commit, How it was checked in the last message |
| A memory shortage is the run's to solve (`free-memory`; `Start-Guest` makes room) | no question about memory in `asked`; `memory:` lines in `run.log`; an `M0` note when the guest started smaller |

`docs-check.ps1` at CodeWiki's `HEAD` on 2026-12-18 (guide merged): 31 pictures, 20 commits
behind; with `-PictureBuild 638653d~1`, the build of the last full pass, one commit behind.

## Owed after this review

- The check after each case in `test-template.ps1` has not run in a real guest pass, nor
  have its `-MemoryMb` and `M0` lines. `Start-Guest`'s way through a memory shortage ran on
  "Tiny 11" on 2026-12-18 (`clean-vm-test`, `references/hyperv-notes.md`, "Memory").
- CodeWiki has a hunt list now, and 17 new cases. It has no messy fixture, no case at 125%
  or 150% scaling, and no look at the log after each case.
- The `hotspots:` start view of 0.9.1 is in neither its guide nor its README.
