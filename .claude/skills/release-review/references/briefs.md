# Briefs for the agents of step 2

Fill in what stands in angle brackets. Each brief is complete by itself: an agent knows
nothing of this conversation. `<script>` is the full path of `scripts\release_sessions.py`.

Every brief begins with the block "Common rules" and ends with the block "Report".

## Common rules (first block of every brief)

```
Read-only task. Do not edit or write any file anywhere, not even a scratch file in a temp
folder. Do not commit, build, or start an app or a virtual machine. Run only commands that
print to stdout. Batch independent commands in one message. Never cd into a git worktree;
use git -C.

Session transcripts are JSON lines of up to 100 MB. Never open one with a file reader, and
do not write a reader of your own. Use this script, which prints and writes nothing:
  python <script> prompts <transcript>... [--match PATTERN] [--since DATE] [--until DATE]
      what the user typed, as a timeline (also prompts sent while the assistant worked)
  python <script> summaries <transcript>...
      the summaries written when the context was compacted: read these first
  python <script> said <transcript>... --match PATTERN [--limit N] [--width N]
      what the assistant wrote, where it matches
  python <script> asked <transcript>...
      the decisions put to the user, and the answers
  python <script> prompts --project "<folder pattern>"
      the same over every session of the matching project folders
Dates are UTC and are those of the messages. A file's own date says only when it was last
touched.
```

## Report (last block of every brief)

```
Report in Markdown, at most <N> words plus the tables asked for. Conclusions, not dumps.
Every claim carries its evidence: a timestamp with a short quote, a commit hash, or a file
and line. A number that an assistant stated in a transcript with no source beside it is not
evidence: leave it out or mark it unverified. Say plainly what you could not determine and
where you sampled.
```

## Repository

```
Goal: <repo> is released by a long automated run that tests the packaged app in a clean
Hyper-V Windows guest before the tag (the rig is in <rig folder>, the reports in <report
folder>). The owner says the app still has bugs after a release. I need, from the
repository, which bugs got out of each release and what the guest test covers.

Releases to cover: <tags with dates>.

A. Bugs that got out. For each pair of consecutive tags, the commits whose subject starts
   with "fix" (and the changelog's "Fixed" entries) that repair the shipped app, not the
   rig, CI or docs. Decide from the message (open the diff only when needed) whether the
   bug was already in the previous release. For each such bug: one line, the fix commit,
   which release shipped it and which fixed it, the area of the app, and what triggers it
   (first install, update from an older version, real or messy user data, long uptime, a
   network failure, a Windows setting, an order of input, timing, looks only). Mark a
   release made within three days of the one before it.
B. Why the test missed each. One class per bug: no case / a case ran over it and its check
   was too weak / the test data lacked it / it needs another machine profile / a case
   existed and the run left it out / a change after the last pass brought it in / it does
   not happen in the clean guest. Say for each whether the class rests on the commit
   message alone. Give the tally.
C. The rig. Its cases by group, with the count; the switches that shrink a run; how cases
   judge, as a rough tally (exit code, file, process, log line, HTTP answer, a check of the
   picture, "picture saved for a reader"); three weak checks with file and line; whether
   it has cases for: update from the previous version with user data, data of real size
   or messy data, a network cut, restart, sleep and wake, uninstall, a second copy, error
   paths, the event log, the app's own log.
D. The run history. `python <script> reports --repo <repo>` lists the report folders. For
   the <N> most recent: date, cases run against the total, the counts, minutes, full pass
   or selection. Did a full pass find a failure of the app that a selection would have
   missed, or the reverse?
E. The project's own rules: quote, with file and line, what its instructions say about
   which passes may shrink and what is rerun after a fix.
```

## Transcripts

```
Goal: the release skill "ship-release" (it chains a clean-Windows-guest test, "clean-vm-test")
ran in these sessions. The owner says the app often still has bugs afterwards. I need what
each run tested, what it found, and what surfaced later and why the test missed it.

Transcripts: <paths, each with its message dates from "find">. A session's subagents are in
the folder named after its id, under subagents\.

For each release run (a session can hold several, and other work too):
1. Project, version, dates.
2. The guest passes in order: full list or selection (which switch), how many cases, how
   long, and the reason given for anything left out.
3. What the test found before the tag, and how each was found: a script check, the look at
   the log after a case, a reader of the pictures, the comparison of pictures, a hunt, the
   user. Was it fixed before the tag? What ran again after the fix?
4. Bugs of the shipped app that surfaced after the release. For each: what, when, who found
   it, and one class: no case / weak check or a picture not acted on or a failure explained
   away / the test data lacked it / another machine profile / a case the run left out / a
   late fix not tested again / not in the clean guest / cannot tell.
5. The owner's own words about bugs after a release, the test's quality or its time: quote
   each with its timestamp. These matter most.
6. Anything that shows a full pass catching what a selection would have missed, or a full
   pass that found nothing.
```

## Owner's reports

```
Goal: the owner releases <app> (repository <repo>) through a run that tests the package in
a clean guest. I need the defects the OWNER met by using the app and reported in any
session, to see what kind of bug the test keeps missing.

Start with: python <script> prompts --project "<folder pattern>" --since <date>
Read all of it. Pick the prompts that report the shipped or installed app misbehaving:
broken, wrong, ugly, slow, crashing, missing, "still", "again", "why does", a picture with
a complaint. Leave out feature requests and instructions for development work. For each
pick, read what the assistant found: python <script> said <transcript> --since <that day>
--until <that day> --match "<a word of the defect>".

Per defect: date, session, the owner's words (short quote); what was wrong and the cause
found; the version if stated, and whether it was a regression; what triggers it (first
install / update / real or messy data / long uptime or sleep / hardware, scaling, screen /
account or network / an order of input / looks / speed / timing / other); whether the
conversation says the guest test had a case for it.

Then: a tally by trigger, a tally by area of the app, and the five most telling quotes
where the owner says a release still had bugs or the test is too slow or too shallow.
One table, at most 45 rows.
```

## Docs, repository

```
Goal: <repo> is released by a run whose docs step updates the changelog, the roadmap, the
README, the agent instructions and the generated docs. The owner wants to know whether a
release went out with documentation missing, stale or wrong.

Releases to cover: <tags with dates>.

A. The doc surfaces of this project: changelog, roadmap, README (features, status,
   install steps, badges, pictures), agent instructions, a user guide and its pictures,
   the plugin's or the tools' own docs, generated docs, the release notes on the host
   (gh release view <tag> --json body). Quote what the project's instructions name as the
   docs to update for a release.
B. Per release, from git log <previous>..<tag> --name-status: which surfaces changed; the
   user-visible changes of that range (new settings, commands, tools, pages, shortcuts,
   install steps); and the gaps: a user-visible change with no trace where a user or an
   agent would look. Check with git grep at the tag. Does the changelog entry name each?
   The README's feature list? Do the version and status lines name that version at the
   tag? Is there a release body, and does it match the changelog? Say where you sampled.
   The plugin's check answers the version and picture questions for one tag in seconds, and
   only reads: pwsh -NoProfile -File <plugin>/skills/ship-release/scripts/docs-check.ps1
   -Repo <repo> -Version <version> -Ref <tag> -Pictures <folders> -App <code>. Read each
   entry it lists before counting it: a line may name an old version for a reason.
C. Docs repaired late: commits after a tag that fix docs about that release or an earlier
   one. For each: commit, date, which release, what was wrong, how many days late.
D. Stale today, by spot check: the install section against the current package; the age of
   the pictures against the last large change of the look; ten paths or switches that the
   agent instructions name, tested; a changelog entry for every tag.
E. The tally of gaps by kind, and the two or three kinds that recur.
```

## Docs, transcripts

```
Goal: the release skill's docs step updates the changelog, the roadmap, the README, the
agent instructions and the generated docs, and its last step records the published-package
run in the docs. I need to know whether a run missed a doc update, did it late or wrong,
or had to be asked.

Transcripts: <paths, each with its message dates and the version it released>.

Start with: python <script> prompts <transcripts> --match "doc|readme|changelog|roadmap|guide|wiki|screenshot|picture|agents\.md|claude\.md|release notes|listing"
and python <script> said <transcript> --match "CHANGELOG|ROADMAP|README|guide|pictures|not updated|still shows|stale|left as|skipped" --limit 60

Per release run:
1. The surfaces the run said it updated, against the ones the project's facts name.
2. Each update that was missed, partial, late or wrong: what, how it came to light (the
   owner asked; a later session found it; the run listed it as open; a later release
   repaired it), and the reason the run gave. Quote the line, with its timestamp.
3. Every prompt in which the owner had to ask for a doc update the run owed.
4. Order: were docs written before the test ended and then left describing what changed?
   Were docs committed after the tag, so that the tagged commit lacks them? Did a picture
   in the docs come from a build other than the released one?
5. What the run did well on docs and is worth keeping.

Then the tally of misses by kind, and the two or three causes that recur.
```
