# Kind: GitHub Action

An `action.yml` that other workflows name with `uses:`. Points of no return: the push of the
exact tag, then the move of the major tag (`v1`), because everyone who uses that one gets the new code
at their next run without doing anything.
Steps are those of `ship-release`.

## Facts and state

- The tags: the exact ones (`v1.2.0`) and the moving one (`v1`), their commits, and who moves the
  latter (a workflow, or a person by hand). In a repository with several outputs the action can have a
  prefix of its own (`action-v1`), and the app's tags do not touch it.
- **What the action runs**: its own code, a bundled `dist/`, an image, or a released build of a
  program. The last kind goes out after that program.
- Whether releases are immutable in this repository. A tag that belongs to an immutable release
  cannot be moved: the moving tag must not have a release
  (https://docs.github.com/en/actions/how-tos/create-and-publish-actions/using-immutable-releases-and-tags-to-manage-your-actions-releases).
- The test workflow, its runners and what starts it (a paths filter can keep it from running).

## Decisions

A removed or renamed input or output, a new required permission, a new default that changes results,
or a dropped runner is a breaking change: a new major tag, and the old one stays where it is.

## The package

The commit itself. A bundled `dist/` is built from this source: build it again and see no difference.

## Proof

1. A workflow uses the action as a stranger would, on a repository made for the test, on every runner
   and with every kind of input the README shows. From inside the repository `uses: ./` tests the
   checkout. Start it by hand when its paths filter would skip it:
   `gh workflow run <file> --ref <branch>`.
2. **The failing path**: input that must fail the job does fail it, with a message that names the
   cause; and input that must not, does not.
3. With only the permissions the README names, on a pull request from a fork, where the token cannot
   write.
4. The outputs and the summary read back by a later step.

**For a pull request**: the runs of 1 and 2 on the branch, linked.

## Update from the previous version

The examples of the previous README, unchanged, run on the new commit. That is what every user of the
moving tag gets.

## Publish and check

1. The exact tag first. Use it once from another repository, or from a workflow that names
   `<owner>/<repo>@v1.2.0`.
2. Then move the major tag to the same commit, as GitHub advises
   (https://docs.github.com/en/actions/how-tos/create-and-publish-actions/manage-custom-actions):
   `git tag -f v1 <commit>`, `git push origin v1 --force`. This is the one tag that moves by design;
   the word given in step 3 names it.
3. Run the workflow with `@v1`; its log names the new commit.
4. The page of the Marketplace, where the action is listed.

## Go back

Move the major tag to the previous commit, at once when users' jobs fail (step 3 settled it). Then fix, with a new exact
version.

## Cannot be undone

A tag that belongs to an immutable release, and jobs that ran meanwhile, with what they wrote.

## What went wrong before

Not yet run on a real release.
