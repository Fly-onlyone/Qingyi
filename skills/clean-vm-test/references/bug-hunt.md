# Finding the bugs the cases miss

A case proves what someone thought of. Most bugs that ship are the ones nobody thought of.
One project's twelve releases, each tested in a guest before its tag, shipped 31 bugs:

| Why the test missed it | Bugs |
|---|---|
| No case tried it | 22 |
| A case ran over it, and its check was too weak | 4 |
| It does not happen in the clean guest (real data, a real model, many writers at once) | 5 |
| A case existed and the run left it out | 0 traced |

In the same runs, a failed script check was a fault of the rig more often than of the app.
The app's defects came from reading pictures, from an error check that looked at every case,
and from conditions nobody had scripted. So running the same cases more often finds little.
What finds more: a hunt, harder verdicts, and a lesson taken from every bug that got out.

## Contents

- The hunt: who, charters, the hunt list, driving the guest, a find
- Reading pictures to find defects
- `logs\review.md`: every possible problem, and how it was closed
- A failed case: the app or the rig
- A bug that got out: what it asks for

## The hunt

### Who hunts

A separate agent, not the one that runs the cases. An agent with a list to work through
reports the list done and walks past what looks wrong on the way. The hunter's only task is
to find defects. The agent that owns the run writes the brief, starts the hunter, and writes
everything it hands back into `logs\review.md`. The brief holds:

1. the charters (below), in order;
2. the project's hunt list;
3. how to drive the guest (`hunt.ps1`, below) and the report folder;
4. what to hand back: every odd thing it saw, each with its step numbers, and the charters
   it ran with what it tried in each. A hunt that found nothing still hands back what it tried.

The hunter fixes nothing and leaves nothing out as "minor": what counts is decided afterwards.

### Charters

A charter names a target, a way to attack it and what would be wrong:
"Attack the new search box with long, empty and non-ASCII queries; wrong would be a hang, a
blank list, a result that opens the wrong page."

- One charter per feature that is new or changed since the previous release, from the
  changelog and the diff. New features first.
- Cross each with the conditions of the hunt list that fit it.
- Then old features under a condition that is new to them.
- The time box is 30 minutes by the host's clock, or the figure in the project's facts. Stop
  early only when every charter ran. At the end of the box, hand back the charters that did not.

### The hunt list

The conditions that found a bug before, or would have. The project keeps its own in
`scripts\vm\hunt-list.md`: one line per condition with what it found (version, fix commit)
and the case that covers it now. Start it from this table; a project that has none yet builds
it once from its whole release history.

| Group | Condition | What it found before |
|---|---|---|
| Data | nothing opened yet, an empty list, no report | a red error banner on a page that was only empty |
| Data | real size: thousands of files, a large index | a scan that never ended; search results crowded out |
| Data | CRLF and mixed line endings, a byte-order mark | every file seen as changed; a fix that covered half of it |
| Data | names with spaces, non-ASCII letters, long paths | a file name left in an error report |
| Data | a file deleted or changed outside the app while it runs | a server error for one missing file; a whole page failing for it |
| Data | data written by the previous version, and by a newer one | a load that failed as a whole on one unknown field |
| Window | the smallest width, the smallest height | a toolbar past the window's edge; columns drawn over each other |
| Window | 125 and 150 percent scaling; a 1024x768 screen | cut-off text; a button covered by another |
| Window | every side pane open at once | a background effect that vanished |
| Input | a shortcut while a text box has the focus; on the first start | shortcuts that did nothing |
| Input | right-click; click then wheel; hover then open a menu | a row lit forever; text selected by a click; a tooltip over the menu |
| Input | the same action twice fast; a second window; a second copy of the app | doubled lists; two copies sharing one state |
| Conditions | network cut; a background process killed | a banner that followed the user to every page |
| Conditions | a client that leaves before its answer | an error report for a normal event |
| Conditions | started by Windows at sign-in; after a restart; after sleep | an error at every sign-in; a tray icon that was gone |
| Machine | no graphics card; a small guest | a page that waited for input to draw |
| Time | many writers at once; a long idle | a file lock error on save |

Add a line when a bug gets out, and add its siblings with it: a CRLF bug also asks for mixed
endings, a byte-order mark and non-ASCII names.

### Driving the guest

1. Bring the guest up with the app installed: run the test script with
   `-Only <the install cases> -KeepRunning`.
2. Take one step per call. Each call does the action, waits for the screen to stand still,
   saves a picture and appends a line to `hunt\steps.jsonl` in the report folder:

   ```
   pwsh scripts\vm\hunt.ps1 -Report <report folder> -Charter "search: odd input" `
       -Note "a query of 300 characters" -Do 'Send-Keys "ctrl+k"; Send-Text ("a" * 300)'
   ```

   `-Do` takes PowerShell that uses the helpers of `Vm.ps1`. Leave it out to look only.
   Pass `-VmName`, `-User`, `-Password` and `-Gpu` as the test script gets them.
3. Read the picture before the next step. The next step comes from what this one showed.
4. Messy data goes in with `Copy-ToGuest` inside a `-Do`. Keep it in the project, beside the
   test script, so that a case can use it later.
5. A step whose action holds a login or a token gets `-Private`: the note is written down,
   the action is not. The picture still shows the screen, so never type a secret into a
   field that shows it.
6. End with `pwsh scripts\vm\hunt.ps1 -Report <report folder> -Stop`.

Keys, clicks and pictures cost almost nothing. A step that asks the guest something costs
about two seconds, because each step is a process of its own and does not use the guest helper.

### A find

1. Write it into `logs\review.md` at once, with its step numbers.
2. Repeat it from a restored checkpoint, with the lines of `steps.jsonl`, and cut it to its
   shortest steps.
3. One that does not repeat stays a finding, "seen once", with its pictures. It is never dropped.
4. Write it as a case of the test script, and see that case fail on this build before the fix.
5. Add its condition to the hunt list.

## Reading pictures to find defects

The script judges exit codes, files and processes. What a page looks like is judged by a
reader, and a reader who is told what a step was meant to show tends to see it.

- **Order.** Run `pwsh scripts\vm\compare-shots.ps1 -Report <this run> -Previous <the last full
  pass of the previous release, same machine profile>` first. Read the changed pictures of
  `logs\shots-diff.md` first, each beside its earlier one. Then the new ones. Then all the rest:
  an unchanged picture can show a defect that was always there.
- **Every profile.** The pictures of the small-screen pass get the same care as the main
  pass. Layout defects showed there and nowhere else.
- **The reader's brief.** Describe what is on the picture, then go through this list, then
  compare with what the case expected:

| Look for | Examples |
|---|---|
| Cut off | text ending in the middle of a word, a button half outside the window |
| Overlapping | digits over a file name, a tooltip over a menu's first row |
| Doubled | a list drawn twice, two selections |
| Stale | the previous page's title or error, an old version number, an old name |
| Left over | selected text, a lit row, a focus ring, a banner, a tooltip nobody asked for |
| Wrong look | the old theme, text too faint to read, a missing icon |
| Not drawn | a blank area, half a page, a frame without content |
| Missing | something the earlier picture had and this one lacks |
| Not for users | test data or a debug line in a picture meant for the docs |

- **Every possible problem goes into `logs\review.md`**, in the reader's own words, before
  anything else is done with it.

## `logs\review.md`: every possible problem, and how it was closed

One table for the whole run. Readers, the hunter and the error check all write to it.

```markdown
| # | From | Picture, step or case | What was seen | State | Closed by |
|---|---|---|---|---|---|
| 1 | reader | 57-zoom-reset.png | a line of the page's text is selected after the zoom | defect | finding 3; case Z2 fails on this build |
| 2 | hunt | steps 14-16 | the list stays empty after a 300-character query | not a defect | step 17: the app's limit is 256, and it says so under the box |
| 3 | error check | G1-errors | "ERROR bridge closed" while the shortcut case ran | open | |
```

- **State** is `open`, `defect`, `not a defect` or `not repeated in 3 runs`.
- **Closed by** names a probe. An empty cell is open, whatever the State cell says. A probe
  is one of:
  - the defect shown again, or its cause shown in the code or the script, at file and line;
  - the step done by hand (a hunt step), with a picture of the right result;
  - for a failure seen once: three more runs of the case after the same cases that came
    before it, all passing. That closes the row as `not repeated in 3 runs`, and the row
    stays in the report. A rerun of the case alone closes nothing: a defect that depends on
    what ran before passes alone every time.
- A row is never deleted and never reworded into something smaller. A summary written later
  does not close a row.
- An open row at the end of the run is listed in the report under "Possible problems raised".
  In a release run, an open row means no tag yet.

## A failed case: the app or the rig

A failed case is a defect of the app until one of these is shown:

| Proof | What it looks like |
|---|---|
| The cause is in the script | the line that is wrong, its fix, and the case passing after it |
| The app is right at that step | the step done by hand (a hunt step), with a picture that shows the right result |

Not a proof, each of them said once about a real defect:

| Said | What it was |
|---|---|
| "A test-rig problem, not the app" | the tray icon destroyed by Alt+F4 after its menu; confirmed as the app's two days later, by the same case |
| "The test made it" | an error report that a real client could cause as well; shipped |
| "Most likely the installer skipping its start-up entry" | an app that did not start after a restart; never looked at before the release |
| "Low, not the gate" | a tooltip over a menu's first row; shipped, and fixed the next day in a patch release |

"Not reproduced" and "flaky" are not proofs either. A failure seen once stays an open row
until three more runs after the same preceding cases all pass (the probes listed above).

The existing rule still holds the other way: a harness that failed (the VM did not start, a
command timed out) says nothing about the app, and the case is run again.

## A bug that got out: what it asks for

For each bug a release shipped, say why the test missed it, and change the test in that way.

| Why it got out | Change |
|---|---|
| No case tried it | a case, and its condition with its siblings on the hunt list |
| The check was too weak | check what a user sees at the end, not a summary line; turn a `note` into a check where a program can decide |
| The test data was too tidy | the messy data as a fixture beside the test script |
| It needs another machine profile | the case in the pass on that profile |
| The run left the case out | the rule that allowed it is wrong: correct it in the project's facts |
| A fix came after the last pass | the cases of that fix run again before the tag |
| It does not happen in the clean guest | a check outside the guest (the package against a copy of real data, on the host), and a line under "Not tested" until there is one |

Then prove the change: the new case **fails on the previous published package** and passes on
the new one. A case that passes on both proves nothing about that bug. One fix was shipped
half done because its case read a summary line that both versions printed.

The same goes for any new case: see it fail once, on the previous package or with its
condition broken on purpose, before trusting it to pass.
