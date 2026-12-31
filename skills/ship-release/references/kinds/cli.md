# Kind: command-line tool

A program that people run in a terminal and other programs run in scripts. Point of no return: the
publish command or the tag. Steps are those of `ship-release`. A tool that goes out through a package
registry takes "Publish and check", "Go back" and "Cannot be undone" from `library.md` too.

## Facts and state

- Every way to install that the docs name (registry, package manager, install script, download), and
  which of them this release updates by itself.
- The systems and processors it is built for.
- **What scripts rely on**: commands, options, exit codes, the text and JSON on standard output, the
  settings file, the environment variables. That is its public interface.

## Decisions

A change of that interface is a breaking change, also a changed default and a changed line of output
that others read.

## The package

One archive or package for each system, with its checksum; the licence is in it, and the program
reports the new version.

## Proof

1. **Install on a clean path**: a fresh folder, container or guest without the build tools and with no
   older copy on `PATH`. Run it by its name in a new terminal.
2. `--version`, `--help` and the help of each command: they name what exists, and nothing that is
   gone. **Every example of the docs, copied as written.**
3. Exit codes: 0 when it worked, another when not. Results on standard output, messages on the error
   stream, so that a pipe stays clean.
4. No terminal (in a pipe, in CI), no colour (`NO_COLOR`), a narrow terminal, Ctrl+C in the middle.
5. Messy input: nothing, a huge file, CRLF, non-ASCII names, a path with spaces, a folder without
   rights.
6. Every system it is published for; a workflow does what this machine cannot.

**For a pull request**: a terminal's text before and after for the change, with the exit code, and a
test that fails without it. Text, not a picture.

## Update from the previous version

Installed over the previous version by each documented way: one copy on `PATH`, the new version
answers, and the settings and caches of the old one are read. The previous README's examples still
work.

## Publish and check

1. Registry: as in `library.md`. Download: the archive from the release, its checksum, then item 1 of
   the proof.
2. Package managers take their own step after the release, and their result is "submitted" until it is
   merged: winget and Homebrew take a pull request
   (https://learn.microsoft.com/en-us/windows/package-manager/package/repository,
   https://docs.brew.sh/How-To-Open-a-Homebrew-Pull-Request); Scoop's manifests can update themselves
   (https://github.com/ScoopInstaller/Scoop/wiki/App-Manifest-Autoupdate).
3. The install line of the README, copied, in a clean place.

## Go back

A new patch version. A package manager's older version stays installable where it keeps versions; say
the command in the notes.

## Cannot be undone

As its registry; and scripts that ran with it.

## What went wrong before

Not yet run on a real release.
