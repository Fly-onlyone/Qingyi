---
name: release-review
description: This skill should be used when the user asks to "review the ship-release sessions", "review the release results", "which bugs got out after the releases", "what did the VM test miss", "which releases missed a docs update", "did the release changes work", "rerun the release review" or "improve ship-release from the past runs". Reviews what the runs of this plugin's ship-release and clean-vm-test skills let through, from the session transcripts, the released projects' git history and their guest-test report folders, compares it with the last review, and proposes edits to those two skills. For the maintainer of this repository only; it is not part of the plugin. Needs Python 3.11 or newer.
---

# Release Review

`ship-release` keeps what holds for every project in its `SKILL.md` and what one kind needs in
`references/kinds/<kind>.md`. A release of another kind than a Windows app is judged by its own
file: which of its headings the run followed, and what got out all the same. An edit goes into the
file whose subject it is.

The skills `ship-release` and `clean-vm-test` are judged by what the releases they ran let
through: a bug the user met afterwards, a doc that still described the old version. This
skill gathers that evidence, says why each one got out, checks whether the rules the last
review added were followed and whether they helped, and proposes the next edits.

It lives in `.claude\skills\` of this repository, so it loads only here. The plugin ships what
is under `skills\`; nothing of this folder reaches its users.

This skill's base directory (shown when the skill loads) is called `<skill>` below.

## 1. Find what to review

1. Read `<skill>/references/baseline.md`: when the last review was, its numbers, and the
   rules it added with how each shows in a run.
2. List the sessions since then:

   ```
   python <skill>/scripts/release_sessions.py find --since <date of the last review>
   ```

   It reads every project's transcripts (about 90 seconds); `--project "D--CodeWiki*"` narrows
   it. It lists a session only when the skill was called there. A session that only mentions
   the skill is not a run.
3. For each project with a release: what it ships (`skills\ship-release\references\kinds.md`), its repository (the project folder's name is its path
   with `--` for `:\` and `-` for `\`; ask when it cannot be told), and its tags since the
   last review (`git -C <repo> tag --sort=creatordate --format="%(refname:short) %(creatordate:short)"`); without tags, its
   deployments, or the commits that changed the version.
4. Tell the user the scope in two lines: how many sessions, which releases, how many agents.
   Then go on. Ask only when a repository cannot be found.

## 2. Gather the evidence

One wave of read-only agents, launched in one message. The briefs are in
`<skill>/references/briefs.md`: fill in the paths and dates, change nothing else without a reason.

| Agent | Reads | Answers |
|---|---|---|
| Repository | git history, the test rig, the report folders, the project's instructions | bugs one release shipped and a later one fixed, each with why the test missed it; what the rig covers; the run history |
| Transcripts, one per three sessions or 100 MB | the sessions of step 1 | the passes each run made, what they found and how, what surfaced later and why, the owner's words |
| Owner's reports | every session of the project's folders | the defects the owner met while using the app |
| Docs, repository | git history; the doc files as they were at each tag | docs missing or stale at each release; docs repaired late |
| Docs, transcripts | the sessions of step 1 | docs a run missed, did late, or had to be asked for |

Outside research is a sixth agent only when the user asks for it, or when a question stays
open that this project's own evidence cannot settle.

Rules for the wave:

- **Pass `model` on every agent**: `sonnet`, with `effort: high` for the transcript agents. An
  agent does not load the global instructions, so its brief carries every rule it needs.
- **The script reads the transcripts, not the agents.** A transcript can be 100 MB. Each brief
  gives the commands of `release_sessions.py`; an agent that writes its own reader misses
  what the script knows (a prompt sent mid-turn is stored as an attachment, and each message
  is stored again in lines of other types).
- **No agent writes a file**, not even in the temp folder. Afterwards, look at `$env:TEMP` for
  files written since the wave began, and delete what an agent left.
- **An agent stopped by the usage limit is resumed, not replaced.** It fails with "Credit
  balance is too low". When the user says to go on, send it a message with `SendMessage` to
  its id: it continues from its own transcript.
- **Every claim carries its evidence**: a timestamp with a quote, a commit hash, a file and
  line. A number an assistant stated in a transcript, with no source beside it, is not evidence.

## 3. Say why each one got out

Each escaped bug gets one class, the same ones as "A bug that got out" in
`skills\clean-vm-test\references\bug-hunt.md`:

| Class | The test missed it because |
|---|---|
| No case | nothing tried that behavior |
| Weak check | a case ran over it and passed, or a reader saw it and it was not acted on |
| Tidy data | the test data lacked what the user's data has |
| Machine profile | it shows only on another screen, scaling or graphics setup |
| Left out | a case existed and the run did not run it |
| Late fix | a change after the last pass brought it in |
| Not in the guest | it needs a real account, real size, long uptime or many writers |

Each missed doc gets a kind: changelog, roadmap, README features or status, install or usage
steps, pictures, agent instructions, generated docs, plugin or tool docs, release notes,
version text.

- A class read from a commit message alone is provisional. Check it against what the
  transcripts say about the same bug, and mark the rows that rest on the message only.
- Keep two lists apart: what the owner met and said, and what the history shows. The first
  is what the review is for.

## 4. Check the last review's rules

For each release run since the baseline, and each rule the baseline names:

1. **Was it followed?** The rules leave files behind:

   ```
   python <skill>/scripts/release_sessions.py reports --repo <repo> --since <date>
   ```

   prints, per report folder, the results by status, the `-errors` results of the per-case
   error check, the rows of `logs\review.md` and how many are open, the steps of the hunt,
   and whether `logs\shots-diff.md` exists. For rules that leave no file, search what the run
   said: `release_sessions.py said <transcript> --match "<words of the rule>"`.
2. **Did it help?** Bugs that got out per release against the baseline; the "found by" count
   of each report (which part of the test found something); the minutes of guest runs per release.
3. **Decide.**
   - A rule that no run followed has a wording or a placement problem. Change that text. Do
     not add a second rule beside it.
   - A rule that was followed and found nothing in three releases is a candidate to cut.
   - One or two releases prove little. Say how many there were.

## 5. Report, then propose

In the conversation, summary first:

1. what got out since the last review and why (one table, by class), with the owner's own
   words, dated;
2. each rule of the baseline: followed or not, helped or not;
3. what could not be determined;
4. the edits proposed, each tied to a cause above.

A real choice goes to the user with `AskUserQuestion`, with the evidence in the question.
Edit nothing before the user has seen the proposals and agreed.

## 6. Apply and verify

- Edit the plugin's skills under `skills\`. Load `superpowers:writing-skills` and
  `plugin-dev:skill-development` first.
- A changed script is parsed, linted, and run on the host against real data (the report
  folders of a released project; the guest call replaced by a stub). A proof on the guest
  runs only when the guest is free, the memory is there and no build is running. Otherwise
  it goes onto the work-state list as owed, and the skill's text says the code has not run there.
- Review the text with `plugin-dev:skill-reviewer` and the plugin with
  `plugin-dev:plugin-validator`, as subagents.
- Update `<skill>/references/baseline.md`: the date, the numbers, each rule added and how it
  shows in a run.
- Leave everything uncommitted. Propose the split into commits and the version bump.

## What went wrong before

- A transcript's file date says when it was last touched. A session "from November 21 to
  December 6" held two days of messages. Use the dates the script prints.
- A search for the skill's name found a session that only talked about it. The script lists
  calls only.
- Two agents wrote scratch files into the temp folder although their briefs forbade it. They
  were known only because the agents said so. Look, do not rely on being told.
- Six agents stopped at once at the usage limit. Resumed with `SendMessage`, each finished
  in a minute or two from where it had stopped.
- A transcript held "4 of 11 release sessions found bugs mid-run", said by an assistant with
  no source. It was left out.
- A paper test gave one agent the old skill text and two the new, with the same release at
  3 a.m. The old text already refused the shortcuts on paper. The failures of the real runs
  came hours into a long session, which a paper test does not reproduce. Count only what a
  real release run left behind.

## Additional Resources

- **`references/briefs.md`**: the brief of each agent of step 2.
- **`references/baseline.md`**: the last review's date and numbers, and the rules it added.
- **`scripts/release_sessions.py`**: `find`, `prompts`, `summaries`, `said`, `asked` for the
  transcripts and `reports` for the report folders; `--help` on each. It prints and writes nothing.
