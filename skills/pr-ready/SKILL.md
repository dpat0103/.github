---
name: pr-ready
description: Take the current branch through a pull request to merge. Runs the project's checks and an independent review, captures screenshots for visible changes, drafts Conventional Commit messages, the PR title and the description, then pushes, opens the pull request and merges it when the standards allow.
disable-model-invocation: true
---

Take the current branch through a pull request to merge, following sections 4 to 8 of the engineering standards. If the owner asked to review first or not to merge, stop at that point.

1. **Check the branch.** It must not be `main` and must be named `<type>/<issue-number>-<short-slug>`. If not, stop and tell the owner.
2. **Changelog.** If users will notice the change and the repository has a `CHANGELOG.md`, add an entry under Unreleased in this pull request.
3. **Run the checks** listed under "Stack and commands" in `AGENTS.md`: lint, format, type checks, tests and build, whichever apply to what changed. If anything fails, stop and report the actual output.
4. **Review the changes independently.** Use the `reviewer` agent, Claude Code's `/code-review` or Codex review on every change since `main`, including uncommitted ones. Reading your own diff does not count. Fix every "Must fix" finding, run the affected checks again, and report all findings to the owner. If no independent review is available, leave the pull request open at step 10 and say so.
5. **Commits.** If there are uncommitted changes, commit them with Conventional Commit messages and a body that explains why. Keep formatting separate from behavior changes. Commit with the owner's Git identity and no AI attribution of any kind, unless the owner confirms it for this commit or a written standing agreement in `AGENTS.md` covers it (section 7). Check `git log main..HEAD --format=%B` for trailers that a tool added by default, and remove them before pushing. If they are in commits that are already pushed, stop and tell the owner.
6. **Screenshots.** Decide with the criteria in section 8 whether this change needs them. If it does, run the app locally on `main` and on this branch, capture before-and-after screenshots with fictional data (browser tools or the project's end-to-end tests), crop them, check them for personal data, and save them outside the repository. If the app cannot be run, say so and plan a placeholder for the owner.
7. **Draft the pull request:**
   * Title: a Conventional Commit, because the pull request is squash merged and the title becomes the commit on `main`.
   * Description: every section of the pull request template. A plain-language summary, `Closes #N` or `Refs #N`, the commands actually run and their results, the Before and After table for visible changes, and decisions and risks. No "Generated with" lines or other AI attribution (section 7).
   * Labels: the same `type:` label as the issue.
8. **Tell the owner, then continue:** report the commit list, the title, the description, the labels and the screenshots.
9. Push the branch and open the pull request with `gh pr create`, adding each screenshot with `--attach '<path>#<alt text>'` so the references in the description point at the uploads. Open it as a draft if any check was skipped.
10. **Merge** when every condition in section 6 is met: wait for CI (`gh pr checks <number> --watch`), then run `gh pr merge <number> --squash` and give the owner the link. If a condition is not met, leave the pull request open and say what is missing. A draft stays open until its skipped checks have run and passed; then mark it ready with `gh pr ready <number>`.
