# Kind: library

A crate, npm package or Python package that other code builds on. Point of no return: the publish
command, or the tag when a workflow publishes on it or when users take the library by git tag. Steps
are those of `ship-release`.

## Facts and state

- **Is it in a registry?** `cargo info <name>`, `npm view <name> versions`,
  `https://pypi.org/pypi/<name>/json`. `publish = false` or `"private": true` means that users take
  it by git tag or not at all: the tag is then the release, and the registry steps fall away.
- **Who uses it, and how?** Search the manifests of the user's other projects for the name; note
  version requirement, git tag or git revision. A second checkout of the library is not a user.
- **Who publishes?** A workflow, or a command by hand. By hand: the login is tried now
  (`npm whoami`); for a registry without such a command, check the owner (`cargo owner --list <name>`)
  and ask in step 3 whether the token still works.
- **Does a user pin a commit of a branch?** Then the branch is merged with a merge commit, not
  squashed, or their pinned commit can disappear.

## Decisions

- **The version follows the public API, not the commit types.** Compare with the last published
  version: `cargo semver-checks` where it is installed, else read the diff of the public items
  against https://doc.rust-lang.org/cargo/reference/semver.html. In `0.y.z`, a breaking change
  raises `y`, and an addition or a fix raises `z`. Public code that moves behind a
  feature, even one that is on by default, is breaking
  (https://doc.rust-lang.org/cargo/reference/features.html#semver-compatibility). A dependency whose types the public API shows counts as part of that API.
- **Publishing** is settled here by name and version. Another version, or one more package, asks again.

## The package

`cargo package --list`, `npm pack --dry-run`, `python -m build`. Read the list of files: the readme,
the licence and every asset the code loads are in it; reports, keys and local settings are not.

## Proof

1. The project's checks, also on the oldest toolchain the manifest names (`rust-version`,
   `engines`, `requires-python`) and with each feature set the docs name, the default ones off too.
2. Each new behavior has a test that fails without the change.
3. The examples and the documentation build. The readme's example runs in an empty project that
   depends on the packaged files, not on the checkout.
4. **Projects that use it still compile and pass their tests.** Clone each into a scratch folder and
   point it at the new code (a very large one: compile the part that uses the library, and leave the
   rest to its CI): `[patch.crates-io] <name> = { path = "..." }`, `npm install <file.tgz>`,
   `pip install <wheel>`. Cargo uses a patch only when its version fits the requirement; see the
   local path in the build output before you believe the result. When it does not fit, change the
   requirement in the clone and say so. A project that takes the library from git is patched under
   that address: `[patch."<git url>"]`.
5. `cargo publish --dry-run`, `npm publish --dry-run`, `twine check dist/*`. None of them tries
   every condition of the real publish, such as the right to publish.
6. A library of visible parts: its gallery or example app goes through `qingyi:finish-check`. Without
   one, a small program outside the repository shows the part, built once against each version.

**For a pull request**: 1 to 4 for what the change touches, and 6 when it shows; before and after. The
version number is often the same on both sides: the commit says which is which.

## Update from the previous version

Item 4 is the update. When a user's project needs an edit to compile, the change is breaking: the
version says so, and the changelog, or the release notes or README where there is none, shows
the edit, old line and new line. Where it is possible, the
old name stays for one version, marked deprecated, and names its replacement.

## Publish and check

1. Clean tree, on the commit that was proven; never `--allow-dirty`.
2. Several packages: the ones without dependencies on the others first.
3. By hand: publish, then tag the same commit, so that a refused publish leaves no tag.
   By workflow: push the tag and watch the run.
4. npm: a version becomes `latest` unless `--tag` names another
   (https://docs.npmjs.com/adding-dist-tags-to-packages). A prerelease goes out with `--tag next` or a
   similar one.
5. Take it as a stranger would: an empty project, the exact version from the registry, the readme's
   example. Then the registry's page, and the documentation page. docs.rs builds after the publish;
   a failed build can be started again on crates.io without a new version
   (https://docs.rs/about/builds).

## Go back

Publish a fixed patch version first, then take the bad one out of use:

| Registry | Out of use | Deleting |
|---|---|---|
| crates.io | `cargo yank`: no new dependents, existing ones go on working (https://doc.rust-lang.org/cargo/reference/publishing.html) | only a whole crate, under conditions (https://crates.io/policies) |
| npm | `npm deprecate` shows a warning (https://docs.npmjs.com/cli/v11/commands/npm-deprecate) | within 72 hours and without dependents; later, under more conditions (https://docs.npmjs.com/policies/unpublish) |
| PyPI | yank: installers skip it unless it is pinned (https://docs.pypi.org/project-management/yanking/) | possible, and final (https://docs.pypi.org/project-management/troubleshooting/) |

Yanking, deprecating and deleting are the user's decision.

## Cannot be undone

- A version number is used up, also after a deletion: crates.io and npm (pages above), and PyPI for
  every file name (https://docs.pypi.org/publishing/troubleshooting/).
- Published code stays readable. A key that went out is replaced at once; a yank does not hide it.

## What went wrong before

Not yet run on a real release.
