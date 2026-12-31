# What Went Wrong Before

What earlier pull requests met. Each entry is the reason for a rule of `SKILL.md`. Read it once
before the first change; add a new failure here, and its rule to the section that needs it.

- One PR held a plain fix and a change that needed an owner decision. The bot blocked the whole PR on the decision. After the split, the plain fix was merged by a maintainer in twelve days, and the other part was still waiting.
- The proof screenshots came from one build that held two PRs, on an older base. The label was "needs proof" although there were eleven screenshots. A run per branch, from its own head, cleared it.
- A branch could not show its fix alone, because the choice it fixes appears only when another PR's feature is present. Setting that state up by hand in the test machine, and saying so, was accepted.
- The evidence script of the last guest run returned nothing, and the guest was restored before anyone looked. That run has no log excerpt. Check the output before the teardown.
- Git commands chained with `;` ran on after a `git switch` that failed on a stale lock, and a soft reset moved the wrong branch. The commits were still there, but only because nothing had been pushed.
- An issue comment said the bug was reproduced on the main branch's build. It had been seen only on the fix branches' builds. The comment was edited; write only what was observed, the first time.
- A draft PR stacked on another went stale and into conflict the day its base PR was merged. Rebase a stacked PR as soon as its base lands.
- A maintainer merged the base branch into the PR branch. The local branch was then behind, and a force push would have removed their commit. Fetch before any work on an open PR.
- After a rebase the tests ran without a package restore. Four tests of code the branch never touched failed, because the base had moved a dependency to a new version. A restore and a full rerun passed; the PR lists both runs.
- A scripted proof run replayed the click positions of the last run. The app's list had changed with a new version of a dependency, so the clicks opened another dialog, and the pictures showed the wrong case. Look at the screen before each click that decides the case.
- "Copilot was unable to review this pull request" was listed as a review. It is a quota message.
- On a fork's PR only the dispatch checks ran until a maintainer approved the workflows. It looked like CI had passed or was broken; it had not run.
- The GitHub connector's token read the upstream PR but was refused on the edit (403). `gh` did it.
- A design proposal that copied a login across an account boundary got a clear answer from the maintainer only because it was a draft that listed its own risks and open questions: keep the feature, change the handoff, ask for consent, prove retry after an interruption.
- An account could neither create a branch in a team's repository nor fork it. It was found when everything was finished, and the user had to be told that no pull request of their own was possible. The way out is found in section 2, with a dry run of the push.
- The project wanted its pictures side by side, before and after, at two widths, and again in the tracker. The rules for pictures are read before the first one is taken.
