# Kind: plugin, extension, theme or widget pack

Something a host program loads: a Claude Code plugin, an editor or browser extension, a skin or
widget pack. Point of no return: what makes the host's users get it: the push that carries a new
version number, the upload to the host's store, the tag that builds the package. Steps are those of
`ship-release`.

## Facts and state

- **How the host finds a new version.** This decides whether a release reaches anybody:

  | Host | A new version reaches users when |
  |---|---|
  | Claude Code | the `version` in `plugin.json` changes (it wins over the one in `marketplace.json`) and is pushed. With an unchanged version everyone keeps the cached copy, however many commits follow. Without any `version`, a plugin from a git source updates by commit. Automatic updates are off for most marketplaces (https://code.claude.com/docs/en/plugins/loading) |
  | VS Code | a higher version is published with `vsce publish`; pre-releases go out with `--pre-release` and need a version of their own (https://code.visualstudio.com/api/working-with-extensions/publishing-extension) |
  | Chrome | an upload with a larger version number has passed review (https://developer.chrome.com/docs/webstore/update) |
  | a host without a store (skins, themes) | users download the package again; say so in the notes |

- **Every place that holds the version**: the manifest, the marketplace file (which can hold it
  twice), a badge, the package script. A plugin can be released for years without one tag: the last
  release is then the last commit that changed the version.
- **The host versions it supports**, and the newest one.
- What the plugin needs beside the host (a runtime, a command, another plugin), and what it does
  without it.
- **Where the user's own copy comes from**: their installed plugin is the published version, not the
  working copy.
- **Stores beside the public source**, each with its own package, review and version.

## Decisions

The version always changes, also for a change of one text: without it nobody gets the change, and new installs get the new content under the old number. A
renamed or removed command, skill, setting or widget is a breaking change.

## The package

What the host takes: the folder at the released commit, `vsce package`'s `.vsix`, the zip, the
`.rmskin`. List its files: nothing private, nothing missing that a file inside points to. A Claude Code
plugin whose marketplace entry has `"source": "./"` ships every tracked file of the repository, local
settings and notes too.

## Proof

1. The host's own validator: `claude plugin validate .` (`--strict` makes warnings fail), the
   packaging tool's checks, the store's rules.
2. **Load it in the host from the package or the working copy, beside no installed copy**, and see
   that the new one is what loaded:
   - Claude Code: `claude --plugin-dir <folder>` for one session; it replaces an installed plugin of
     the same name. Ask for something only the new text or command has;
   - VS Code: `code --install-extension <file>.vsix`, in a profile of its own;
   - others: a clean profile or a clean machine; a host with a window and an installer goes into the
     guest of `qingyi:clean-vm-test`.
3. **Each new or changed part does its job in the host**, called the way a user calls it. For a skill
   or a prompt: a fresh session gets a request in a user's words and picks and follows it. A hook gets
   a sample of its input, and one that it must refuse.
4. The parts that did not change still load: the host's list of commands, skills or widgets against
   the previous version's.
5. Visible parts photographed in the host, in its light and dark theme and at its scalings:
   `qingyi:finish-check`.
6. The host's log holds no new error.
7. The hunt, for a plugin made of text: requests in other words, in repositories the text did not think
   of (no remote, a fork, two kinds, nothing to do).

**For a pull request**: 1 to 3 for the change, 5 when it shows.

## Update from the previous version

A clean profile with the previous version installed from the public source, prepared before the
release, and its settings changed from the defaults. After the release (or with the new package,
where the host installs from a file) run the host's update there: the new version loads, the
settings are kept, nothing of the old version is left active. For Claude Code the clean profile is
an empty folder in `CLAUDE_CONFIG_DIR`:

```
claude plugin marketplace add https://github.com/<owner>/<repo>.git
claude plugin install <plugin>@<marketplace>
# after the release:
claude plugin marketplace update <marketplace>
claude plugin update <plugin>@<marketplace>
claude plugin list
```

`marketplace add` with a local folder loads the plugin in place and proves nothing about an update.

## Publish and check

1. Push, upload or tag, as the way out says.
2. Run the update above. The number the host reports is the new one, and one new part works.
3. Install once from nothing, by the README's own lines.
4. The page of the store or marketplace shows the new version, text and pictures. A store's review
   can take days: the result is then "submitted", not "released".

## Go back

A higher version number with the old content; hosts do not go down by themselves. VS Code: a deleted
version's number cannot be used again (same page as above). Chrome: the dashboard's rollback puts the
previous version back without a review, under a new number, and discards pending submissions
(https://developer.chrome.com/docs/webstore/rollback).

## Cannot be undone

A used version number. Settings or files that the new version rewrote on users' machines.

## What went wrong before

Not yet run on a real release.
