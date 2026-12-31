# The Docs of a Release

Step 8 of `ship-release`. First the steps, then the surfaces with when each may change and how it is
checked. Section names in quotes are those of `SKILL.md`; `<skill>` is its base directory. For an output that goes out
without a tag, read "the tag" as the point of no return.

## Steps

1. **The docs list**, made when the last worktree has landed, before the quick look, and kept in the work-state list: one row for each change a user or an agent will meet, with every surface that must show it (changelog line, README, guide page, picture, agent instructions), or "no docs" and why. A fix that changes what a user sees adds a row.
2. **Text while the tests run; pictures from the full proof**, read by the reader like the others. A fix that changes what a picture shows retakes it in its rerun.
3. **Replace what became wrong**: the status line, the sentence, the example. No new paragraph for each release; what the run found belongs to the changelog and the commit.
4. **Generated docs last**, after the last code commit, and again after a later fix.
5. **Run the check** after the generated docs, and again after any later commit: `pwsh -NoProfile -File <skill>/scripts/docs-check.ps1 -Repo <repo root> -Version <version>`, with the switches the facts give. Without `-Version` (a website) it leaves the version lists out; `-Previous` names the last version where the tags do not (no tags, or tags of another project). It lists text that still names an old version as the current one, pictures older than the code they show or used by no page, and generated docs behind the code, and it names each list it could not make for want of a switch. It only reads; `-Ref <tag>` checks a release that is already out. Each entry is changed, or gets its reason in the docs table. For a picture, the only reason is that the changes listed did not touch what it shows; the cost of a retake is none. Pictures committed on a branch, or after later commits to the code, look older than they are: pass `-PictureBuild <the commit of the build they were taken from>`, and the list holds only the changes after that build.
6. **Commit each kind of doc on its own, before the point of no return**, the release's own entry in the changelog or the roadmap too: it says what the release holds, and that is true at the tag.
7. **After the tag, in the same run**: one commit with only what did not exist before it: the tag's commit, the date and the result of the check on the published thing. No other text waits for that commit, and text written earlier says nothing that has not happened yet. Where that commit would change what is published (a site's own page, a plugin that ships the whole repository), there is none: the record goes into the release's notes or the work-state list. A site that publishes from the main branch is opened once after the push of step 9.
8. **When the project's instructions put a doc after the tag** (a guide that publishes on merge and must not describe a version nobody can download), the project's rule holds for that surface, and only the merge waits: the doc is written, checked with `docs-check.ps1 -Ref <its branch>` and committed on its branch before the tag, and this run merges it after the check on the published thing, before the final message. Its row in the docs list quotes the rule.
9. **The docs table** in the final message, with the columns Surface, What changed, Commit, How it was checked. One row for each surface the facts name and one for the release notes; a surface that did not change says why.

## The surfaces

One fact for each surface the project has. "When" is one of four:

- **In the tagged commit**: committed before the tag. This is the rule for every surface.
- **After the tag**: what is only true then, written in the same run, before the final message.
- **Merged after the check**: only where the project's instructions say so. Written, checked
  and committed on a branch before the tag; merged in the same run after the check on the
  published thing.
- **Live on push**: a site that publishes from the main branch shows a page as soon as it is
  pushed, so the page is right in the pushed commit and is opened once after the push.

| Surface | What a release changes | When | How it is checked |
|---|---|---|---|
| Changelog, or the highlights that head the release notes | a line for each change a user meets | in the tagged commit | each row of the docs list has its line |
| Text that names the version: a README status line, badges, install and `git tag` examples, "as in `1.2.0`" | the new version | in the tagged commit, with the bump when the file is one of the version files | `docs-check.ps1`, lists 1 and 2 |
| README features and usage | the new or changed feature | in the tagged commit | the docs list |
| Agent instructions (`AGENTS.md`, `CLAUDE.md`) | the rule a later agent needs for the new parts, in the place of the one it replaces | in the tagged commit | the paths and switches it names exist |
| User guide and its pictures | the pages of what changed; pictures from the candidate build, taken in the full proof | in the tagged commit; live on push when a site publishes it | `docs-check.ps1` lists a picture committed before the last commit to the code it shows, and one no page uses; the page opened after the push |
| Generated docs (a wiki, an API reference) | regenerated after the last code commit | in the tagged commit | `docs-check.ps1 -Generated` |
| Roadmap or status page | what is now built and verified | in the tagged commit | the docs list |
| The record of the release: the tag's commit, the date, the check on the published thing | written once the release is out | after the tag | no text left that says "not tagged yet" |

Find the surfaces in what earlier releases touched: `git log --stat v<the one before>..v<previous>
-- '*.md'`, and the docs commits of the days after each tag, which were the late ones. The
switches of `docs-check.ps1` are facts too: the picture folders, the code the pictures show,
the generated folders and their code, and the docs that name old versions by design. The
build the pictures came from (`-PictureBuild`) is the run's to give, not a fact. The
script says which list it left out for want of a switch; a project that has pictures or
generated docs gives the switch.

## What went wrong before

- One project's release notes were right in all twelve releases, and the docs around them were not: the README named the previous version as the current one at three tags, the roadmap and the guide were written after the tag, pictures in the old look were listed as leftovers, a guide to merge was left to the user. Nothing checked them. See step 8.
- A release held its own roadmap entry back for "the record commit" after the tag, and merged its guide and 28 pictures after the tag because the project's instructions said so; the run never named that the skill said otherwise. It also set aside the check's list of 31 old pictures: they had been committed on a branch, and the check counted from the wrong commit. The entry belongs to the tagged commit, a project's rule moves only the merge, and `-PictureBuild` names the build.
