---
name: finish-check
description: >-
  This skill should be used when a visible feature is built and is about to be called done,
  finished, ready to merge or ready to ship, in a desktop app, a mobile app or a web page.
  Also when the user asks to "check the look", "polish this", "is it really finished", "what
  is missing", "go through every state" or "make a sheet of pictures", and when they send
  their comments on such a sheet. Not for a bug hunt or an installer test in a virtual
  machine (clean-vm-test), and not for code quality (a code review).
---

# Finish Check

The builder's own screenshots prove the builder's own cases. This check looks where a builder
does not: the awkward states, the places that were forgotten, and the chosen picture beside the
built one. It ends with one sheet of pictures on which the user comments once.

**A small change needs less.** When it adds one thing of a kind that the app already has (a menu
item, a label, a settings row), take its picture beside its sibling in each theme, hold it
against the taste file, and stop here.

**Taste file:** the user's standing rules for looks. It is the file that their instructions name
for this, else `~/.claude/ui-taste.md`, else there is none.

## 1. Open the check

In a report folder that git ignores:

```
python <skill>/scripts/sheet.py init <folder> --feature "<Feature>" --base <commit before the feature> --built <the built program or bundle; for .NET the .dll> [--look docs/looks/<feature>/look.md] [--taste <taste file>]
```

It writes `check.json` with a row for each state, each place where a feature has to appear, each
settled line and each rule of the taste file. The next steps fill it in; `sheet.py build` refuses
the sheet while a row is open.

## 2. Pictures and places

1. **Write one capture script** that takes all pictures in one run, because every fix makes the
   old ones worthless. How, for each stack, without taking the user's focus:
   [references/capture.md](references/capture.md).
2. **`states`:** a picture of its own for each, or several ("open.png, tooltip.png"). `skip` is only for a state that the app cannot be
   in ("the app has no zoom"). A state that is hard to reach gets a test hook.
3. **`places`:** where the feature is found in each, or why it does not belong there.
4. **`left_out`:** everything that was asked for, settled or to be expected and is missing,
   simpler, faked or not tried. The user reads this first: one short line each, in words that a user
   of the app understands, what they would miss most on top. The sheet shows seven and folds the rest.

## 3. A second agent looks

Start a fresh agent that did not build the feature (not a fork), on a model that sees pictures
well, with this brief and nothing about how the work went:

> You did not build this. Open every picture named in `<folder>/check.json`, those under `chosen`
> too, before you read any code. Look for what a demanding user would send back: cut-off or
> overlapping text, uneven edges and gaps, weak contrast, effects too dim to notice, empty areas,
> missing icons, things that look different from their neighbours, and each difference from the
> chosen picture. Faults, not ideas for more; what `settled` says is decided.
> Then fill in `check.json` and change nothing else. For each row of `settled` and `taste` write a
> `verdict` ("yes", "no" or "n/a") and the `proof`: the picture and what it shows, or `file:line`
> for what a picture cannot show. Into `findings` go the faults that the user would notice first, at
> most 12: `{"picture", "finding", "outcome": ""}`. A skipped state or place whose reason does not
> convince you is a finding, and so is a thing that `left_out` does not admit.

## 4. Fix, then build the sheet

1. Fix every finding and every "no", and look for the same fault in the rest of the feature.
2. Rebuild, run the capture script again, and let the same agent look once more. It only decides
   whether each finding and each "no" is fixed and whether a fix broke something, and sets the
   outcomes and verdicts. There is no third look. What is still open you fix or leave: a finding
   ends as "fixed, not seen again" or "left out: <what the user will still see, and why, in one
   short line>", a rule with the verdict "yes" or "left out" and the reason in `proof`.
3. After the last fix, run the capture script once more: a picture older than the build is a gap.
4. `python <skill>/scripts/sheet.py build <folder>` lists the gaps, or writes `sheet.html`.

The check is over when `sheet.py build` ends with exit code 0. Give the user the link to the
sheet and the list of what was left out, and ask for all comments in one go. The sheet has a box
under each picture and a button that copies all comments.

## 5. One round of comments

1. **Read all comments before you change anything.** Write one line for each: number, what is
   wrong, the cause, and where else the same cause shows. Ask, in one question, only where two
   comments contradict each other or one can be read in two ways.
2. **Fix all of them together,** each at its cause and in every place on its line.
3. **Show it once:** the pictures that changed as `before-<state>.png` and `after-<state>.png` in
   one folder, then `sheet.py compare <folder>`.
4. **Write each comment down where the next agent reads it.** Would it hold for another feature or
   another app? Then it is one line in the taste file, worded so that a picture can prove it wrong;
   follow the file's own note on how a rule gets in and how the change is kept, and quote the line to
   the user, with its commit when there is one. Else it is one line under "Settled" in `look.md`.
   Without a taste file, offer to start `~/.claude/ui-taste.md` with the general ones.
