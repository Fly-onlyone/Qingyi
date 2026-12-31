# What a Repository Ships

How a run finds what it is dealing with, from the repository itself. `ship-release` reads this in
step 1, `ship-pr` in section 1, where only the output that the change touches needs its row. Each kind then has a file of its own in `kinds/`; load the files of
the kinds this run ships or changes, and no others.

## Find the outputs

An **output** is one thing that somebody outside the repository gets: an installer, a website, a
crate. One repository can have several, each with its own kind and its own way out.

1. **Look at what goes out, then at the manifests.** In this order; the first that answers for an
   output wins:
   1. what was published before: `gh release list`, `gh release view <tag> --json assets`,
      `git ls-remote --tags origin`, the registry's page for the name, the live site. A version
      bump commit on the main branch can be the whole release (a plugin). A listing in a store may be
      named only in the project's notes or the memory: look there too;
   2. what the workflows publish: `on:` and the upload, deploy, push or publish steps of each file
      in `.github/workflows/`, with the conditions on them (`if:`, a repository variable);
   3. the project's instructions and its README ("Install", "Releasing", "Deploy");
   4. the manifests ("The signs" below).
2. **Write one row for each output**: the output, its kind, its way out, its last release (version,
   tag or commit, date), and whether its code or docs changed since then. Rows without a change
   stay in the list as "not shipped in this run", unless the project versions them together with one
   that ships. Compare what is published with
   everything that this run would ship: `origin`'s main branch, commits that wait in the local one,
   and the branches and worktrees that wait to be landed (step 2 lists them).
3. **Order them.** An output that uses another one goes after it: an action that downloads the
   released build, a guide that describes it, a package that depends on a sister package.
4. **Say it to the user in one or two sentences** before anything else: "This repository ships two
   things: a Windows app (a `v*` tag starts the release) and a guide site (live on every push to
   `main`). Both changed since 1.4.0."
5. **Nothing changed, and no branch waits to be landed?** Then there is nothing to ship. Say so with the proof
   (what is live is this commit), ask what was meant, and stop there. When only things changed that no
   user meets, say that too, and advise whether to release now or wait.
6. **Ask only** when nothing published, no workflow and no instruction names an output, or when two
   of them contradict each other and the history does not settle it. Say what was looked at.

A repository whose output is none of the kinds below: take the nearest file, use its headings as
the questions to answer, and say in the report that the kind has no file of its own.

## The signs

| Kind | It is this kind when | File |
|---|---|---|
| Windows app | an installer or a zip with programs is attached to releases; a packaging script (Inno Setup, WiX, Velopack, MSIX) | `kinds/windows-app.md` |
| Website | a build or a folder of pages is deployed (`deploy-pages`, a host's config file, a docs service that syncs from the repository) and no data of its users lives on it | `kinds/website.md` |
| Web application | a server with a database, accounts or stored files runs from this code, and migrations come with it | `kinds/web-app.md` |
| Library | other code depends on it: a crate, an npm or Python package, a package taken by git tag | `kinds/library.md` |
| Plugin, extension, theme or widget pack | a host program loads it: `.claude-plugin/`, `engines.vscode`, a browser's `manifest.json`, a `.rmskin` or another package format of the host | `kinds/host-plugin.md` |
| Container or service image | an image is pushed to a registry | `kinds/container.md` |
| GitHub Action | `action.yml` or `action.yaml` that others name with `uses:` | `kinds/github-action.md` |
| Command-line tool | a program that is run in a terminal, from a registry, a package manager or a release download | `kinds/cli.md` |
| Mobile app | an AAB, APK or IPA; `AndroidManifest.xml`, an Xcode project | `kinds/mobile-app.md` |

Two kinds in one output: load both files. A command-line tool published as a crate is `cli.md` for
its proof and `library.md` for its registry; a Windows app that also has a command-line program is
`windows-app.md` alone, which covers it.

## How it goes out

The way out is separate from the kind. It decides where the **point of no return** lies.

| Way out | Point of no return | What the run does |
|---|---|---|
| A tag starts a workflow that publishes | the push of the tag | push the commit, wait for its checks, push the tag, watch the workflow |
| A push or a merge to the main branch publishes | that push or merge | keep everything local or on a branch until then; there may be no tag and no version |
| A release pull request (release-please, Changesets) | the merge of that pull request | leave version and changelog to the tool; read what it proposes; build the candidate with that version beforehand (a dispatch of the packaging workflow); see whether the release is public before its files are attached; merge it as the project's rules say |
| A command by hand (`cargo publish`, `npm publish`, `gh release create`) | that command | dry run first; the version and the name are settled in step 3 |
| A store or a review stands between | the submission, then each wider stage of the rollout | submit, say what waits for whom; each wider stage is asked |
| Another person merges or deploys | the hand-over | end as "handed over to <role>", never as "released"; say what they have to do and how to check it |

One tag can publish several outputs at once. Their checks are then all closed before that one tag.
One push can too, and earlier than meant: the commit with the new version publishes a plugin or a
guide from the main branch before the tag has published the app they belong to. Then that push is the
point of no return for all of them, or it waits until the app is out; what goes out first must work
with the app's previous version.

An action's moving tag (`v1`) and an image's (`latest`) are moved last, after the look at what they
will point at.

## Traps

- **Tags of another project.** A fork carries the tags of the project it came from, and the newest
  by name can be one of those. Take the tags on `origin` that match the pattern of the release
  workflow, or those that have a release.
- **No tag does not mean never released**, and a version in a manifest or a commit named "release"
  does not mean released. Look at what is published.
- **A workflow that never publishes**: it is off, waits for a variable or a secret nobody set, or
  runs as a dry run on pull requests. Read the conditions and the last runs
  (`gh run list --workflow <file> --limit 5`).
- **A manifest that is only a tool.** `"private": true` with version `0.0.0`, a `package.json` for
  the linter, a `Dockerfile` for development, a workspace of crates whose product is a program.
- **A template beside the workflows** that looks like a deployment and is not in use.
- **Nothing was ever published.** Then there is no previous version: the update and "Bugs that got
  out" fall away, and the report says that this is the first release. It brings questions of its own for
  step 3: is it ready for strangers, its licence, the terms of the services it uses, how it is signed.
  Something that updates itself must be able to leave this version: try the update from it to a
  higher one built for the test.
- **A second checkout** of the same project beside this one is neither a user of it nor a second
  output.
