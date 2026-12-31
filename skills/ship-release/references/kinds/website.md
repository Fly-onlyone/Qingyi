# Kind: website

Pages that visitors read: a portfolio, a landing page, a docs or guide site. No data of its users
lives on it. Point of no return: the push or merge that deploys; there is often no tag and no
version. Steps are those of `ship-release`.

## Facts and state

- **What deploys**: the workflow with `deploy-pages` or the host's action, the host's own
  integration (a push hook, a docs service that syncs a folder), and the branch it listens to. Read
  the last runs: `gh run list --workflow <file> --limit 5`.
- **The live address and its base path** (`https://<user>.github.io/<repo>/` serves under
  `/<repo>/`), the custom domain, and the languages and themes the site has.
- **What the last release was**: the commit of the last successful deployment. What differs between
  it and the main branch goes live too, also work that is not from this run. List it.
- **Local commits on the deploying branch**: any push of that branch publishes all of them.
- **Personal data on the pages** (addresses, phone numbers, documents to download): what is new
  since the last release is named to the owner before it goes live.
- A rule that the owner looks at the local build first.

## Decisions

| Decision | Usual answer |
|---|---|
| The owner looks at the local build before it goes live | only where the project says so: ask when the build is served and its sheet of pictures is ready |
| Unfinished work already on the main branch | hold it back on a branch, or finish it; it goes live with the rest |

## The package

The production build, made with the project's command from the committed state and with the lockfile
CI uses (with two lockfiles, the one the workflow installs from). A development server is not it.

## Proof

1. The project's checks, the ones CI does not run too (a `lint` script nobody calls).
2. **Serve the production build under its real base path**, and open every page from an address, not
   only by a click: a deep link, a reload on a sub-page, an address that does not exist.
3. No failed request and no error in the browser's console on any page. Every internal link, anchor,
   picture, font and download answers.
4. **Each changed page as pictures**: a phone, a tablet and a desktop width (375, 768 and 1440 pixels
   where the project names none), in each theme and each language. The visible change goes through `qingyi:finish-check`. Every text exists in
   every language.
5. By keyboard alone, and with reduced motion, where the change is something one operates.
6. Title, description, preview picture, `sitemap.xml` and `robots.txt`, when pages were added,
   renamed or removed.

**For a pull request**: 1 to 5 for the pages the change touches, before (the base's build) and after
(the branch's build), at the same widths. There is no package: the commit and the name of the built
script file say which build is shown. The merge publishes, so the owner's look at the local build
comes before it.

## Update from the previous version

Addresses are what others hold on to. Every address the old site answered still answers or
redirects: compare the old and the new list of pages. A site with a service worker or long cache
times: open it once in a browser profile that visited the old version, and see the new one.

## Publish and check

1. Push or merge as the project does, then wait for the deployment itself, not only for the build:
   `gh run watch <id> --exit-status`. For GitHub Pages the newest deployment names the commit that is
   live: `gh api "repos/<owner>/<repo>/deployments?environment=github-pages&per_page=1"`, then
   `.../deployments/<id>/statuses`. `pages/builds/latest` speaks only of sites that publish from a
   branch; on one that a workflow deploys it shows an old build as "built".
2. Open the live page in a fresh profile. It can take up to 10 minutes to change
   (https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-github-pages-site).
   Look for something only the new version has: a changed text, the new file name of a script.
   A page that answers 200 can still be the old one.
3. Steps 2 to 4 of the proof once more on the live address, for the changed pages and the start page.

## Go back

`git revert` of the commits and a push: the deployment runs again with the old content. GitHub Pages
documents no rollback of its own. Where the host has one (it keeps earlier deployments), it is
faster; revert in the repository too, or the next push brings the fault back. A site that is broken
for its visitors is reverted at once, then fixed.

## Cannot be undone

What visitors, search engines and archives have already taken. A secret or a private picture that
was live counts as public: replace the secret.

## What went wrong before

Not yet run on a real release.
