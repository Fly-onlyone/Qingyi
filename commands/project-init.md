---
description: Write or clean up a project's agent files (CLAUDE.md, .claude/rules/) so that they hold only what an agent cannot find by itself. Use PROACTIVELY when starting work on a new project.
allowed-tools: Read, Write, Edit, Glob, Grep, Bash(git ls-files *), Bash(git log *), Bash(git check-ignore *), AskUserQuestion
---

# Project Init

Write the agent files of the current project, or bring the existing ones in line.

## What an agent file holds

Three kinds of line:

- **Commands** an agent runs to build or check its work.
- **Rules** it would break unless told, each with its reason in a clause.
- **Pointers** to the file that holds a topic.

Each line passes all three tests:

1. **Not found by looking.** The manifest, the directory tree and the code already show the language, dependencies,
   layout and naming. Commands are the exception: an agent gets a line for each one it needs to check its work.
2. **Sourced.** It comes from a file in this repository or from the user. A rule or reason you only infer is a
   question for the user.
3. **One home.** Where a document (README, contributing guide, `docs/`) already explains it, write a pointer to that
   document.

A section with nothing to say is left out, so a finished file has no placeholder, TODO or empty heading.

## Step 1: Read the project

- **Agent files:** `CLAUDE.md`, `.claude/CLAUDE.md`, `AGENTS.md`, `.claude/rules/**/*.md`, and
  `.claude/commands/commit.md`.
- **Sources:** build files and manifests, script folders, CI workflows, README and `docs/`, lint and format configs,
  other tools' instruction files (`.cursorrules`, `.cursor/rules/`, `.github/copilot-instructions.md`), and comments
  that forbid something ("generated", "do not edit").

Done when every command you mean to write is traced to one of these files. A project type alone names no command.

## Step 2: Pick the mode

- **New** (no `CLAUDE.md`, `.claude/CLAUDE.md` or `AGENTS.md`): Step 3.
- **Existing** (any of them): Step 4. An `AGENTS.md` without a `CLAUDE.md` is the project's agent file: check and edit
  it, and create no `CLAUDE.md`, because Claude Code would then stop reading `AGENTS.md`.

## Step 3: New project

1. Ask once, with `AskUserQuestion`, what an agent would get wrong here: traps, rules and their reasons. Offer what
   Step 1 turned up as the choices. When nobody can answer, write only the sourced lines and put the open questions in
   the report.
2. Write `CLAUDE.md` in the shape of `${CLAUDE_PLUGIN_ROOT}/templates/CLAUDE.md`.
3. When two or more rules matter only in one part of the code, put them in `.claude/rules/<area>.md`, in the shape of
   `${CLAUDE_PLUGIN_ROOT}/templates/rule.md`. Its `paths:` keeps it out of other sessions; a rules file without
   `paths:` loads in every session, so everything else stays in `CLAUDE.md`.

Skip a file that git would ignore, and say so in the report.

## Step 4: Existing files

Judge every line of every agent file:

| Finding | Meaning |
|---|---|
| **Dead** | A command, path or link that does not exist in the repository |
| **Repeated** | A fact that the manifest, the tree, the code or another document already holds |
| **Old template text** | Unchanged text from an earlier version of this command (below) |
| **Missing** | A command, rule or pointer that passes the three tests and is not there |

Show the findings as `file:line`, grouped. Then ask with `AskUserQuestion`, one question per group that has findings,
and change only what the user approves. When nobody can answer, change nothing and report the findings.

Make each change in place, so that new text replaces old. Text the user wrote or edited is theirs: report a problem
with it, and keep it unless they approve the change. Offer to delete a file that is left with headings only.

Before you edit or delete a file, copy it to `<name>.backup-YYYYMMDD-HHMMSS`. When the copy fails, leave the file.

### Old template text

A section counts when it matches the old template apart from filled-in placeholders. Edited sections are the user's.

| File | Text the command used to generate |
|---|---|
| `CLAUDE.md` | "This file provides guidance to Claude Code when working with this project."; `## Project Overview` ("**name** is a … project.", Language, Framework, Package Manager); `## Key Dependencies`; `## Project Rules` with links to `.claude/rules/`; `## Commands` linking `/.claude/commands/commit.md`; the `**Last Synced Commit**` line |
| `.claude/rules/architecture.md` | The Presentation, Application, Domain, Infrastructure diagram; "Request Entry, Processing, Response"; Key Components, State Management, External Integrations and Module Dependencies still holding TODO; Testing Strategy with `tests/unit/` |
| `.claude/rules/code-guide.md` | The directory tree with "# UI components"; the naming table with `UserService`; the patterns Service Singleton, Repository, Factory, Error Handling, Configuration Object; "When NOT to Use Patterns"; Imports Order, File Organization, Best Practices |
| `.claude/rules/documentation-style.md` | Core Principles, Documentation by Element, Skip Documentation For, Section Comments, Words to Avoid, README Checklist |
| Any agent file | `<!-- TODO … -->` and unfilled `{{…}}` |
| `.claude/commands/commit.md` | The whole file, when it is the generated "Create a conventional commit and push to GitHub". It adds a co-author trailer for Claude; the `qingyi:commit` skill replaces it |

## Step 5: Report

Your last message is the report itself: the files written, changed and deleted, the backups, and the questions still
open. The run is done when the user can read all four there.
