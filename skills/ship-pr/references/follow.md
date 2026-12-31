# Follow a Pull Request

Section 8 of `SKILL.md`; section numbers are its.

Run the status script. It separates people from bots, names failed checks, and shows commits that someone else pushed to the branch. Then sort every reply:

| From | Reply | Do |
|---|---|---|
| A maintainer | a request, a decision, a question | First. Restate it as a checklist, answer in the PR, and build exactly that. |
| A review bot | a finding in the code | Check it against the code. Real: fix it. Not real: say why, in the PR. |
| A review bot | "needs proof" | Read the reason. It is usually attribution: section 6. |
| A review bot | "owner decision needed" | Work cannot clear it. Move that part to its own PR (section 3), or ask the maintainer. |
| A bot that could not review (quota, error) | none | It is not a review. Say so; do nothing. |
| A stale bot | a warning | Update the PR, or comment with its real state, before the close date. |
| CI | a failed check | Read the failed job's log. Caused by the change: fix. In code the PR does not touch: name the test, say so in the PR, and follow the project's rerun rule. |
| CI | only skipped or dispatch checks on a fork's PR | The workflows wait for a maintainer's approval. Not a failure. |

After a change to an open PR:

1. Start from the fetched branch, on top of what others pushed to it (a merge of the base).
2. Prefer a new commit once a person has reviewed. A force push is for the PR's own branch only, with `--force-with-lease=<branch>:<old sha>`, and the PR says that it happened.
3. Run sections 5 and 6 again for what changed.
4. Update the body. When the scope changed, say so in its first lines.
5. Write one comment that lists what changed since the reviewed commit, and ask the bot for a new review with its own command (its comment names it).

When a PR merges:

- A PR stacked on it now conflicts. Rebase it onto the base, drop the commits that were merged, validate again, push, and say so in the PR.
- Update the issue: what is merged, what is still open.
- Deleting a branch on the fork is the user's decision.
