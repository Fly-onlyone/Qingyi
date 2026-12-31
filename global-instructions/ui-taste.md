# UI Taste

What the user wants from everything that is seen: app, web page, report. Read it before you design, build or review something visible, and hold the finished pictures against each line.

- **Icons:** each menu item, button, theme and toast has one. No button of a group is text only.
- **At once:** search and filters react while typing, without Enter or a button.
- **Clear effects:** hover, selection, glow and shadow show at first glance in a picture at 100 %. If you have to look for one, it is too weak.
- **Themes:** each has a look of its own with several colors, not one accent swapped, and none is nearly black.
- **Motion:** what opens is animated: menu, dialog, pane, toast.
- **Zoom:** scales the whole app with icons, spacing, panes and menus, not only the text.
- **Little noise:** a question is asked once and the answer kept, a notification brings news, and there is one way to exit.
- **Space:** no empty area beside content that is cut off. A help text is one short sentence.
- **Model app:** one that the user named is followed exactly, in place, size, wording and behaviour. The user has seen each difference that stays.
- **Names:** capitalised, in titles, menus, buttons and labels.
- **Edges and spacing:** edges line up with their neighbours, equal things have equal gaps, and the gaps are generous.

**How a rule gets in:** a comment of the user that would hold in another app too becomes one line here, in the same task, worded so that a picture can prove it wrong. When a line already covers the subject, sharpen that line. When the user takes one back, delete it. The file stays within one screen, about 25 rule lines: when a new one would pass that, merge lines that say nearly the same, or drop the one that later work has made plain, and tell the user which.

**How the change is kept:** edit this file in `D:/Qingyi` itself, also when another session works there, because agents read that copy. When `master` is checked out there, commit each change on its own, and do not push: `git -C D:/Qingyi commit --only global-instructions/ui-taste.md -m "docs(ui-taste): <what changed>" -m "<the line, quoted>"`. Quote the line and the commit in the report, so that the user can take it back with one `git revert`. On another branch, in the middle of a merge, or when the commit is refused, leave the change open and say so.
