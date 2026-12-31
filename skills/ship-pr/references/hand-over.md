# Hand Over Without a Pull Request of Your Own

For two ways out of section 2 of `SKILL.md`: the work goes onto a colleague's open pull request, or
the account may neither push nor fork and the work goes into a comment as a patch. Sections 3 to 6
hold for both: the change is cut, reviewed, validated and proven like any other.

## A colleague's branch or pull request

1. **Whose word is needed.** The pull request is theirs. Read what they said about it and what the
   user agreed with them. Without either, ask the user before the first commit on their branch.
2. Take the branch: `gh pr checkout <n>`. Look at who pushed last and when; somebody who works on it
   today is told first.
3. Work on top of their commits. Never rebase, squash or force their branch: a base that moved is
   merged in. Keep their name on their commits. When there is no pull request yet, ask who opens it.
4. Can this account push to it? A branch in the same repository: as `permissions.push` says. A branch
   on their fork: only a maintainer of the target can, and only when
   `gh pr view <n> --json maintainerCanModify` prints `true`. When not: the patch below.
5. Before the push, `git fetch` again. Afterwards one comment: what was added, by which commits, how
   it was proven, what is still open. Leave their description to them, and propose text for it.
6. Do not mark it ready, request reviewers or merge it. That is theirs.

## A patch in a comment

1. **Make the patch** from the validated commits, against the commit the receiver has:
   `git format-patch <base>..HEAD --binary --output=<file>.patch` writes one file, whole, and keeps messages and
   authors. Not through a PowerShell pipe, which changes its bytes.
2. **Prove that it applies**: a fresh worktree or clone at that base, `git am --keep-cr <file>`, and
   the tree is the same as the proven one (`git diff <proven commit>` prints nothing). Without
   `--keep-cr`, `git am` fails on a file with Windows line endings, although `git apply --check`
   passes; on other files the switch changes nothing. Look through it for paths, names and secrets that do not belong there.
3. **Write the comment** into a file outside the repository: what it does, the base commit, the
   lines that apply it (`git switch -c <branch> <base>`, `git am --keep-cr <file>`), the proof with its pictures, "Not verified".
4. **The user's word** for this comment on this page, when section 7 has not got it yet.
5. **Attach the file in the browser**, with `qingyi:secure-browsing`. Never paste the patch as text:
   that changes its line endings. `gh --attach` takes only images and media
   and needs push access
   (https://docs.github.com/en/github-cli/github-cli/attaching-files-with-github-cli). The browser
   takes `.patch`, not `.diff`, up to 25 MB
   (https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files);
   when it refuses, put the patch into a `.zip`.
   - Upload the patch and the pictures into the comment box and wait until each has its address.
   - Put the addresses into the text where they belong, and look at the preview: every picture shows.
   - Post once. When the page does not answer, look whether the comment is there before trying again.
6. **Read it back**: open the comment, see the pictures, download the patch and compare it with the
   file (`Get-FileHash`).
7. The tracker gets the link to the comment, when the project works with one.
8. The final message says "handed over as a comment on #<n>", names who has to apply it, and says that
   it is not a pull request and that no check of the project's CI has run on it.
