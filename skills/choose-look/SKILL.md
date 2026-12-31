---
name: choose-look
description: >-
  This skill should be used before the first line of code of a visible feature whose look is
  still open: a new screen, pane, dialog or panel, a restyling ("make it nicer", "redesign
  this", "make it look modern"), or a named model app ("make it look like <app>", "same as
  <app>"). Also when the user asks to "show me versions", "show me some options", "what
  could this look like" or "compare it with <app>". For any stack: desktop (GPUI, WPF,
  WinUI), web, mobile. For one color or size on a finished screen, use temp-style-editor;
  for a visible feature that is already built, use finish-check.
---

# Choose Look

The user judges a look when they see it, not when they read about it. So they choose between
pictures of the running app before the feature is built, and the choice is written down where
the builder and the reviewer read it. When it is open what the feature shall do, ask that first;
questions of looks wait for the pictures.

**Taste file:** the user's standing rules for looks. It is the file that their instructions name
for this, else `~/.claude/ui-taste.md`, else there is none. Read it first when there is one.

## 1. Which way

| The feature | Do |
|---|---|
| has a sibling in the app: one more menu item, settings row, dialog or column of a kind that is there | No versions. A picture of the sibling is `chosen.png`: step 5 |
| follows a model app that the user named | Step 2 |
| is anything else that is seen | Step 3 |

## 2. A model app: compare before building

1. Take pictures of the model and of the project's app, area by area, as `model-<area>.png` and
   `ours-<area>.png` in one folder: window frame, toolbar, lists, main content, menus, dialogs,
   and the selected, hovered and focused state. Use the app when it is installed here, else its
   own documentation and website. Ask before you install it.
2. Write the list of differences, one line each: area, model, ours. Measure sizes and colors in
   the pictures. Each line says "follow", or "keep" with a reason.
3. `python <skill>/../finish-check/scripts/sheet.py compare <folder>` writes `sheet.html`. Give
   the user the sheet and the lines that say "keep", in one question. The rest is followed exactly.
4. Go to step 5; the model's pictures are the chosen ones, as `chosen-<area>.png`. Make versions
   (step 3) only for a part that the model does not have.

## 3. Two or three versions

The pictures go into a folder that git ignores, or that is outside of the repository.

1. **Name the versions before any code,** one sentence each that says where the feature sits, what
   the eye meets first and what is hidden until asked for. Two sentences that differ only in
   color, size or wording are one version: replace one.
2. **Work on a throwaway branch** in the same checkout, `git switch -c look/<feature>`, so that the
   build cache stays and nothing of it reaches the feature's branch. Commit there before you leave it.
3. **Build them into the running app,** in the place where the feature will live, from the app's own
   components, with content as real users have it. A development option picks one: `--look A`,
   an environment variable, `?look=A`. Behaviour is faked, tests are left out, and each touched
   place carries the comment `LOOK-VERSION`.
4. **Take the same pictures of each version:** `<version>-normal.png`, `<version>-narrow.png`, and
   `<version>-theme.png` in the opposite theme with the feature's popup or menu open. How, for each
   stack, without taking the user's focus: `../finish-check/references/capture.md`.
5. **Open every picture.** Fix what is broken or breaks the taste file, so that the user compares
   ideas and not faults. Write each version's sentence, with what it costs, into `<version>.txt`.

## 4. The user chooses

`python <skill>/../finish-check/scripts/sheet.py compare <folder> --title "<Feature>"` puts the
versions side by side. Give the user the link to `sheet.html` and one question with
`AskUserQuestion`: the versions, the recommended one first, and in the question text that parts
can be mixed ("the search box of A in the layout of C").

- **A mix** is built as one more version and captured. Show that picture, and go on without a
  second question.
- **A comment that would hold in another app too** ("I can hardly see the small dots") becomes a line
  of the taste file now; follow that file's own note on how a rule gets in and how the change is
  kept, and quote the line to the user, with its commit when there is one.
- **The user is away** and the work goes on without them: take the recommended version, write
  "chosen by the agent" into `look.md`, and put the other versions on the finish check's list of
  what was left out.

## 5. Write down what was settled

1. **Write `look.md`** into the picture folder while the version's code is still there: read sizes,
   colors and durations out of it. The list is complete when each thing that the pictures show has a
   line, and each line can be proved wrong by a picture.
2. **Leave the versions behind,** when step 3 made some: commit, `git switch -`, `git branch -D look/<feature>`. Then
   `git grep LOOK-VERSION` finds nothing.
3. **Commit the choice on the feature's branch,** before the building starts: `look.md`,
   `chosen.png`, `chosen-narrow.png` and `chosen-theme.png`, or the `chosen-<area>.png` of a model
   app, in `docs/looks/<feature>/`. In a repository that someone else maintains, keep them in a
   folder outside of it.

```markdown
# <Feature>: the chosen look

Chosen by <the user | the agent> on <date>: version B with the search box of A. See chosen.png.

## Settled

- <one line for each thing that is seen: place, order, size and gaps, color token, icon, text>
- <what opens how: from where, how long, how it closes>
- <what happens in a narrow window, with long text, with nothing to show>

## Rejected

- <version or part>: <why, in the user's words>
```

## 6. Hand it to the builder

Each plan, task and brief for this feature starts with this line, the path written out in full:

> The look is settled: read `<path>/look.md` and open the `chosen*.png` beside it first. It has to
> look exactly like that. When something cannot be built that way, stop and say so.

The versions were sketches: the feature is written anew, to the project's standards. Before
anyone calls it finished, run `qingyi:finish-check`.
