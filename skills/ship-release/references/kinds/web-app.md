# Kind: web application

A server with accounts, a database or stored files. Point of no return: the deployment, and before
it the first migration on real data. Often another person merges or deploys; the run then ends as
"handed over". Steps are those of `ship-release`.

## Facts and state

- **Who merges, who deploys, and how**: a workflow, a command, a person. A deployment file that is
  only a template deploys nothing.
- **Every site or tenant this code serves**, with its address, theme, language and database. One
  change can show on all of them.
- **What the servers run now**: the commit or tag that is live, not the newest one on the main
  branch. When nobody and nothing says it, ask who deploys; for a pull request, take the base and
  say so.
- **Migrations since that commit**, what they do to existing rows, and how long they take on tables
  of real size.
- **Settings the new code needs** (environment variables, queues, scheduled jobs, storage links): they
  are set on the server before the deployment.
- Backups: the newest one, and whether a restore was ever tried.

## Decisions

| Decision | Usual answer |
|---|---|
| Who deploys | what the project's rules say. Never deploy to a live server on a guess |
| A migration that drops or rewrites data | a release of its own, after the one that stopped using the data |
| A time of low use, a maintenance page | ask when a migration locks a table people use |

## The package

The exact commit that is deployed, with the assets built as the server builds them.

## Proof

1. The project's checks, with the lockfile's versions.
2. **Migrations** three ways: from nothing; from the schema that is live, on data of that version
   with messy and missing values; and where the project has a way down, down and up again. Use a
   copy or made-up data, never the live database. A site with a database of its own gets each of
   the three, and only the changes meant for it.
3. **Each changed page on every site the code serves** that shows it, at a phone and a desktop width,
   as the roles that see it and one that must not. `qingyi:finish-check` for the visible change.
4. The paths behind the page: a wrong input, a repeated submit, a missing permission, an expired
   session, an empty list, a long list.
5. Work outside the request: the queue, the scheduled jobs, the mails, each run once.
6. The log of the test server holds no new error.

**For a pull request**: 1, and 2 to 5 for what the change touches; pictures before and after of the
same page with the same data. The project's rules for pictures decide widths, places and format.

## Update from the previous version

While a deployment runs, old code meets the new schema or new code the old one. Expand first: add
the new column and copy the data; contract in a later release, when nothing reads the old one
(https://www.prisma.io/docs/guides/database/data-migration). Prove it: the live version's code runs
against the migrated database. Sessions, cached pages, queued jobs and API clients of the old
version still work.

## Publish and check

1. Backup, then deploy as the project does, or hand over: the commit or tag, the settings to set,
   the migrations with their expected time, how to check, how to go back.
2. On every site: the health address, the changed page, a sign-in, one action that writes, with an
   account the user names for this.
3. The error tracker and the server's log for the first minutes, against the time before.

Deployed by someone else: what they were given and the open checks go into the final message. It
says "merged" or "handed over"; "released" is only what was seen live.

## Go back

Deploy the previous commit, as long as it runs on the present schema: that is what "expand first" is
for. A migration's way down on live data loses what was written since; it is the user's decision,
and so is a restore from a backup.

## Cannot be undone

Dropped or rewritten data without a backup; mails, payments and calls to other systems that were
sent.

## What went wrong before

Not yet run on a real release.
