# Release Facts

What a release run needs to know about the project. Read them from the project's instructions
first (`AGENTS.md`, `CLAUDE.md`, `RELEASING.md`, `CONTRIBUTING.md`); find the rest in the
repository as shown, and confirm what was found with the user before the first change.

## The facts and where to find them

| Fact | Where it usually is |
|---|---|
| Checks that must pass before work counts as done | the instructions; the CI workflow's steps (`.github/workflows/*.yml`); `package.json` scripts; a `Makefile` or `justfile` |
| Main branch | `git symbolic-ref --short refs/remotes/origin/HEAD` |
| Every file that holds the version | `git grep -n -F '<current version>'`: `Cargo.toml` (also `version = "<x>", path` requirements between crates), `package.json`, `pyproject.toml`, `*.csproj`, plugin manifests (`plugin.json`), installer scripts, badges in `README.md` |
| A test that checks the versions agree | `git grep -n -i version -- '*test*'` |
| How the lockfile follows the bump | `cargo check --workspace` without `--locked` rewrites `Cargo.lock`; `npm install --package-lock-only`; `uv lock` |
| Package command, output folder, file name | the instructions; `scripts/package*`; the release workflow's build step |
| Where the published package comes from | `gh release list`; `gh release view <tag> --json assets` |
| Tag format | `git tag --sort=-v:refname \| head`; the `on: push: tags:` filter of the release workflow |
| Workflows to wait for after a push | workflows with `on: push` |
| Workflows a tag starts, and what they publish | workflows with `on: push: tags:`; their upload steps |
| Rules for pushing a tag | the instructions; often "only when asked" |
| Guest test: script, VM, account, checkpoints, memory and the least the guest may start with, report folder, how long a pass takes | the instructions; `scripts/vm/` or similar; `Get-VM`, `Get-VMSnapshot -VMName *` |
| Guest passes: the machine profile of the full pass; the smoke set; the `-Only` list of each area of the app, for the pre-pass and for reruns after a fix; the cases of the second profile; which suites run only when their code changed; the cases of the published-package pass; the shared code (the paths every page runs through) where a fix round gets a second full pass | the instructions; the switches and case lists of the test script |
| Hunt list, and the messy data the cases and the hunt use | `scripts/vm/hunt-list.md` and the fixtures beside the test script; none yet: the run builds the list from the release history |
| Where bugs of a shipped version show up | the error tracker's project and how to filter it by version; the issue list; the work-state list |
| Docs of a release: each surface, when it changes, how it is checked | the table "The docs of a release" below |
| Clean-up after a release | the instructions; `scripts/clean*` |
| Traps of this project or machine | the instructions; the memory notes |

A fact that cannot be found is a question for the user, asked with the decisions.

## The docs of a release

One fact for each surface the project has. "When" is one of four:

- **In the tagged commit**: committed before the tag. This is the rule for every surface.
- **After the tag**: what is only true then, written in the same run, before the final message.
- **Merged after the check**: only where the project's instructions say so. Written, checked
  and committed on a branch before the tag; merged in the same run after the pass against the
  published package.
- **Live on push**: a site that publishes from the main branch shows a page as soon as it is
  pushed, so the page is right in the pushed commit and is opened once after the push.

| Surface | What a release changes | When | How it is checked |
|---|---|---|---|
| Changelog, or the highlights that head the release notes | a line for each change a user meets | in the tagged commit | each row of the docs list has its line |
| Text that names the version: a README status line, badges, install and `git tag` examples, "as in `1.2.0`" | the new version | in the tagged commit, with the bump when the file is one of the version files | `docs-check.ps1`, lists 1 and 2 |
| README features and usage | the new or changed feature | in the tagged commit | the docs list |
| Agent instructions (`AGENTS.md`, `CLAUDE.md`) | the rule a later agent needs for the new parts, in the place of the one it replaces | in the tagged commit | the paths and switches it names exist |
| User guide and its pictures | the pages of what changed; pictures from the candidate build, taken in the full pass | in the tagged commit; live on push when a site publishes it | `docs-check.ps1` lists a picture committed before the last commit to the code it shows, and one no page uses; the page opened after the push |
| Generated docs (a wiki, an API reference) | regenerated after the last code commit | in the tagged commit | `docs-check.ps1 -Generated` |
| Roadmap or status page | what is now built and verified | in the tagged commit | the docs list |
| The record of the release: the tag's commit, the date, the pass against the published package | written once the release is out | after the tag | no text left that says "not tagged yet" |

Find the surfaces in what earlier releases touched: `git log --stat v<the one before>..v<previous>
-- '*.md'`, and the docs commits of the days after each tag, which were the late ones. The
switches of `docs-check.ps1` are facts too: the picture folders, the code the pictures show,
the generated folders and their code, and the docs that name old versions by design. The
build the pictures came from (`-PictureBuild`) is the run's to give, not a fact. The
script says which list it left out for want of a switch; a project that has pictures or
generated docs gives the switch.

## A model "Releasing" section

Offer a section like this for the project's instructions file, filled with what step 1 found:

```markdown
## Releasing

- Checks: `cargo fmt --all`, `cargo clippy --workspace --all-targets -- -D warnings`,
  `cargo test --workspace`, `cargo deny check`.
- Version: `version` in the root `Cargo.toml`, the `version = "<old>", path` requirements in
  `crates/*/Cargo.toml`, and `plugin/.claude-plugin/plugin.json`; `tests/versions.rs` fails when
  one is missed. Then `cargo check --workspace` once without `--locked` to rewrite `Cargo.lock`.
- Package: `pwsh scripts\package.ps1` writes `dist\MyApp-<version>-windows-x64.zip` and its
  `.sha256`. Keep the previous published zip in `dist\old\`.
- Push: wait for `ci.yml` and `security.yml`. Tag: `v<version>`, which starts `release.yml`; it
  publishes the zip and its `.sha256`.
- Guest test: `pwsh scripts\vm\test-release.ps1 -VmName "Test VM" -Snapshot "Clean GPU" -Gpu
  -Zip <zip> -OldZip <previous zip> -Report report\vm-test-<date>-<version>`; about 45 minutes.
- Guest passes: the full pass runs once, on `Clean GPU`. Smoke set: `-Only A1,C1,E1,H1,K1,M1`.
  Areas for the pre-pass and for reruns: install `C*,K*`; window and pages `W*,G*,N*`; tray
  `TR*`; update `U*`. Second profile: `-Snapshot "Clean" -Only <cases that draw or move>`, at
  1024x768. The `-Servers` suite runs when `crates/servers` changed since the last release. The
  published-package pass runs `-Only <the install and update cases>`. Shared code, where a fix
  round gets a second full pass: `crates/app/src/main.rs`, `crates/app/src/window/`, `crates/store/`,
  `scripts/install.ps1`. Say in the report what each pass left out.
- Hunt: 30 minutes on the candidate; conditions in `scripts\vm\hunt-list.md`; messy data in
  `scripts\vm\fixtures\` (CRLF and mixed line endings, non-ASCII names, a repository of real size).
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
