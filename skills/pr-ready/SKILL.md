---
name: pr-ready
description: Prepare the current branch for a pull request. Runs the project's checks and an independent review, captures screenshots for visible changes, drafts Conventional Commit messages, the PR title and the description, and asks before pushing.
disable-model-invocation: true
---

Prepare the current branch for a pull request, following sections 4 to 8 of the engineering standards.

1. **Check the branch.** It must not be `main` and must be named `<type>/<issue-number>-<short-slug>`. If not, stop and tell the owner.
2. **Run the checks** listed under "Stack and commands" in `AGENTS.md`: lint, format, type checks, tests and build, whichever apply to what changed. If anything fails, stop and report the actual output.
3. **Review the changes independently.** Use the `reviewer` agent if it is available, or review `git diff main...HEAD` against the standards yourself. Show the owner every "Must fix" finding before fixing it, and report the rest.
4. **Commits.** If there are uncommitted changes, propose Conventional Commit messages with a body that explains why. Keep formatting separate from behavior changes. Commit only after the owner agrees, with the owner's Git identity and no AI attribution of any kind, unless the owner confirms it for this commit or a written standing agreement in `AGENTS.md` covers it (section 7). Check `git log main..HEAD --format=%B` for trailers that a tool added by default, and point them out before pushing.
5. **Changelog.** If users will notice the change and the repository has a `CHANGELOG.md`, add an entry under Unreleased in this pull request.
6. **Screenshots.** Decide with the criteria in section 8 whether this change needs them. If it does, run the app locally on `main` and on this branch, capture before-and-after screenshots with fictional data (browser tools or the project's end-to-end tests), crop them, check them for personal data, and save them outside the repository. If the app cannot be run, say so and plan a placeholder for the owner.
7. **Draft the pull request:**
   * Title: a Conventional Commit, because the pull request is squash merged and the title becomes the commit on `main`.
   * Description: every section of the pull request template. A plain-language summary, `Closes #N` or `Refs #N`, the commands actually run and their results, the Before and After table for visible changes, and decisions and risks. No "Generated with" lines or other AI attribution (section 7).
   * Labels: the same `type:` label as the issue.
8. **Show the owner** the commit list, the title, the description, the labels and the screenshots.
9. Only when the owner says to, push the branch and open the pull request with `gh pr create`, adding each screenshot with `--attach '<path>#<alt text>'` so the references in the description point at the uploads. Open it as a draft if any check was skipped. Never merge. The owner reviews and merges.
