# PR Facts

The facts a pull request needs, where each one usually is, a body skeleton, and the commands.

## The facts

| Fact | Where it usually is |
|---|---|
| Who may push | `gh api repos/<owner>/<repo> --jq .permissions`; a fork: `gh repo view --json isFork,parent` |
| Base branch | `gh repo view <owner>/<repo> --json defaultBranchRef --jq .defaultBranchRef.name` |
| What a contribution may touch | `CONTRIBUTING.md`, `AGENTS.md`; in someone else's repository: code, tests, build and CI configuration only |
| Required checks before a PR | "Validation", "Testing" or "Before you open a PR" in `AGENTS.md`, `CONTRIBUTING.md`; else the CI workflow's steps |
| Extra checks for the touched part | a "targeted validation" section; the paths filter of each workflow in `.github/workflows/` |
| PR template | `.github/pull_request_template.md`, `.github/PULL_REQUEST_TEMPLATE/`, `docs/` |
| Required headings and proof | the template; a proof guide (`docs/PROOF*.md`); a check that reads the body ("Proof", "PR lint") |
| Title format | recent merged PRs: `gh pr list --repo <owner>/<repo> --state merged --limit 15 --json title --jq '.[].title'` |
| Commit format | `git log --oneline -15` on the base branch |
| Review bots and their commands | the bot's first comment on a recent PR; it names the re-review command |
| Stale rule | `.github/workflows/*stale*`: days until the warning, days until the close |
| Who answers | `gh pr list --state merged --limit 15 --json mergedBy --jq '.[].mergedBy.login'` |
| Build of the package for proof | a local package script in `scripts/`; what CI sets for an unsigned build (an environment switch) |
| How the issue stands | the issue's labels and the review bot's comment on it |

Facts found this way go to the user with the decisions of section 3. In the user's own repository, offer to write them into its instructions. In someone else's repository, keep them in the session.

## Body skeleton

Use the project's template when it has one, heading for heading. Without one:

```markdown
Related: #<issue>          (Fixes #<issue> only when this settles all of it)

<Scope note, when the PR is stacked, a draft proposal, or changed scope after review.>

## What Problem This Solves
<What the user sees today, in their words. Number the parts when there are several.>

## User Impact
<One sentence on what changes for the user.>
Scope limits:
- <what this does not change, and where that is handled>

## Why This Change Was Made
<The cause, with the file that proves it. For each claim about another component: the source file.>
<For a decision the owners must make: the question, this PR's answer, and the alternative.>

## Evidence
**Real behavior proof, this branch alone.** <head commit, base commit, package checksum, the version
the running app reported, the machine and its state.>

| | Before | After |
|---|---|---|
| <behavior> | <picture, build> | <picture, build> |

<How the after column was produced, step by step. Mark test setup that is not a product step.>
<Log lines, with ids and private values removed.>

**Regression tests.** <each new test, and the failure line seen without the change>

**Validation** at head `<sha>` (this branch alone, clean tree, <OS>):

| Command | Result |
|---|---|
| `<command>` | <passed>, <failed>, <skipped> |

**Not verified / blocked**
- <each thing not run, and why>
```

Rules for the text:

- Write for a maintainer who has not seen the conversation. No session terms.
- A number comes with its command and its head commit.
- A screenshot from an earlier build says which build.
- "Not verified" is never empty by accident: restart, upgrade from the previous version, other architectures, signed builds, accessibility, each named when not run.
- Refer to another PR or issue with its number and its title.

## Commands

```
# State, replies sorted into people and bots, failed checks
pwsh -NoProfile -File <skill>/scripts/pr-status.ps1 -Repo <owner/name> -Pr <n>,<n> -Issue <n>

# Open, edit, comment (body always from a file)
gh pr create  --repo <owner/name> --head <user>:<branch> --base <base> --title "<title>" --body-file <file> [--draft]
gh pr edit    <n> --repo <owner/name> --title "<title>" --body-file <file>
gh pr comment <n> --repo <owner/name> --body-file <file>
gh issue comment <n> --repo <owner/name> --body-file <file>

# Fix a comment that said too much
gh api --method PATCH repos/<owner>/<repo>/issues/comments/<comment id> -f body="<text>"

# The log of a failed check: only the failing lines
gh run view <run id> --repo <owner/name> --job <job id> --log-failed

# A maintainer pushed to the PR branch: take their commits first
git fetch fork <branch>
git merge --ff-only fork/<branch>

# A stacked PR after its base PR merged
git fetch origin
git rebase --onto origin/<base> <last merged commit of the stack> <branch>
git push --force-with-lease=<branch>:<old sha> fork <branch>

# Proof pictures on a branch of the fork that holds nothing else
git clone --depth 1 --single-branch --branch proof/issue-<n> <fork url> <folder outside the repository>
# First time: create it as an orphan branch (git switch --orphan proof/issue-<n>) in such a clone.
# Link: https://raw.githubusercontent.com/<user>/<repo>/proof/issue-<n>/<file>.png
```

In PowerShell, a comment body with backticks or `@name` goes through `--body-file`, not `--body`: the shell eats backticks, and a bare `@name` notifies that account.
