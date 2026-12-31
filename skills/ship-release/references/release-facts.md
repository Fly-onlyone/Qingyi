# Release Facts

What a release run needs to know about the project, whatever its kind; the kind file
adds the facts of its own. Read them from the project's instructions first (`AGENTS.md`,
`CLAUDE.md`, `RELEASING.md`, `CONTRIBUTING.md`); find the rest in the repository as shown, and
confirm what was found with the user before the first change.

## The facts and where to find them

| Fact | Where it usually is |
|---|---|
| Outputs: what the repository ships, each with its kind and its way out | `kinds.md` |
| Checks that must pass before work counts as done | the instructions; the CI workflow's steps (`.github/workflows/*.yml`); `package.json` scripts; a `Makefile` or `justfile` |
| Main branch, and how work lands on it: by a local merge or by pull requests (their checks may run nowhere else), merged or squashed | `git symbolic-ref --short refs/remotes/origin/HEAD`; the merges in `git log`; the `on:` of the CI workflow |
| Every file that holds the version | `git grep -n -F '<current version>'`: `Cargo.toml` (also `version = "<x>", path` requirements between crates), `package.json`, `pyproject.toml`, `*.csproj`, plugin manifests (`plugin.json`), installer scripts, badges in `README.md` |
| A test that checks the versions agree | `git grep -n -i version -- '*test*'` |
| How the lockfile follows the bump | `cargo check --workspace` without `--locked` rewrites `Cargo.lock`; `npm install --package-lock-only`; `uv lock` |
| Package command, output folder, file name | the instructions; `scripts/package*`; the release workflow's build step |
| Where the published version comes from | `gh release list`; `gh release view <tag> --json assets`; the registry's page and its download; the live address |
| Tag format, annotated or not | `git ls-remote --tags origin` (an annotated tag has a second line with `^{}`; a fork also holds the tags of the project it came from); the `on: push: tags:` filter of the release workflow |
| Workflows to wait for after a push, and whether that push publishes | workflows with `on: push`; their deploy and publish steps |
| Workflows a tag starts, and what they publish | workflows with `on: push: tags:`; their upload steps |
| Rules for pushing a tag | the instructions; often "only when asked" |
| Where bugs of a shipped version show up | the error tracker's project and how to filter it by version; the issue list; the work-state list; the repositories and notes of those who use it |
| Docs of a release: each surface, when it changes, how it is checked | the table "The surfaces" in `docs.md` |
| Clean-up after a release | the instructions; `scripts/clean*` |
| Traps of this project or machine | the instructions; the memory notes |

A fact that cannot be found is a question for the user, asked with the decisions.

## A model "Releasing" section

Offer a section like this for the project's instructions file, filled with what step 1 found. The
kind file may hold lines to add (`kinds/windows-app.md`: the guest test and its passes). A repository
with several outputs names them first, each with its way out.

```markdown
## Releasing

- Ships: the Windows app (a `v*` tag starts `release.yml`); the guide site (live on push to `main`).
- Checks: `cargo fmt --all`, `cargo clippy --workspace --all-targets -- -D warnings`,
  `cargo test --workspace`, `cargo deny check`.
- Version: `version` in the root `Cargo.toml`, the `version = "<old>", path` requirements in
  `crates/*/Cargo.toml`, and `plugin/.claude-plugin/plugin.json`; `tests/versions.rs` fails when
  one is missed. Then `cargo check --workspace` once without `--locked` to rewrite `Cargo.lock`.
- Package: `pwsh scripts\package.ps1` writes `dist\MyApp-<version>-windows-x64.zip` and its
  `.sha256`. Keep the previous published zip in `dist\old\`.
- Push: wait for `ci.yml` and `security.yml`. Tag: `v<version>`, which starts `release.yml`; it
  publishes the zip and its `.sha256`.
- Bugs of a shipped version: the error tracker's project `myapp`, filtered by release; the
  issues labelled `bug`.
- Docs, in the tagged commit: `CHANGELOG.md`; the status line and the `git tag` example in
  `README.md`; `AGENTS.md` for new parts; the guide in `docs\guide\` with its pictures in
  `docs\guide\assets\`, which the full pass takes with `-GuideShots`; the API reference in
  `docs\api\`, written by `pwsh scripts\gen-docs.ps1` after the last code commit; what is now
  built, in `ROADMAP.md`. After the tag: the tag, the date and the published-package pass,
  added to the release's row in `ROADMAP.md`, which is in the tagged commit. The guide's site publishes from `main` on push.
  Check: `docs-check.ps1 -Version <version> -Pictures docs/guide/assets -App crates/app
  -Generated docs/api -Code crates -History CHANGELOG.md`.
- Clean-up: `pwsh scripts\clean.ps1`.
```
