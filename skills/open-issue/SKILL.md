---
name: open-issue
description: Draft a feature, bug or decision issue that follows the engineering standards, show it to the owner, and create it on GitHub only after approval.
argument-hint: "[feature|bug|decision] short description"
disable-model-invocation: true
---

Draft a GitHub issue for: $ARGUMENTS

Follow section 2 of the engineering standards (`AGENTS.md` in this repository, or the global standards).

1. **Work out the type** (feature, bug or decision) from the request. If it is unclear, ask.
2. **Gather facts before writing.** Read the relevant code, existing issues (`gh issue list --search`) and docs. If a matching open issue exists, say so and stop instead of creating a duplicate.
3. **For a bug, reproduce it first.** Find the smallest set of steps or the smallest failing test. Do not fix anything in this step.
4. **Draft the issue** with the sections of the matching form in `.github/ISSUE_TEMPLATE/` (or the shared forms in dpat0103/.github):
   * Feature: problem or user story, two to five testable acceptance criteria as a checklist, out of scope, context.
   * Bug: what happened with evidence, steps to reproduce, what should happen, version or commit. Leave the root cause for later.
   * Decision: the question in plain language, why it matters, two or three options with strengths and weaknesses. Do not choose.
5. **Pick the labels and milestone:** exactly one `type:` label, an `area:` label if the repository has a fitting one, and the open milestone it belongs to. Use `gh label list` and `gh api repos/{owner}/{repo}/milestones` to see what exists.
6. **Screenshots.** If the bug is visible, or a screenshot of the current screen would make a feature request clearer, capture it with fictional data, crop it and check it for personal data (section 8 of the standards). Paste logs and errors as text, not images.
7. **Check the size.** If it will not fit in one reviewable pull request, propose an epic with sub-issues instead.
8. **Show the owner** the title, body, labels, milestone and any screenshots. Use fictional data only, and add no AI attribution to the issue (section 7).
9. Only after the owner approves, create it with `gh issue create`, adding screenshots with `--attach '<path>#<alt text>'`, and report the link.
