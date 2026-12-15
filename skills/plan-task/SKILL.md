---
name: plan-task
description: Produce a reviewable plan for an issue or task before any code is written, covering approach, alternatives, tests, size and the branch name.
argument-hint: "[issue number or task description]"
disable-model-invocation: true
---

Plan the work for: $ARGUMENTS

Do not write code in this step. If the argument is an issue number, read it with `gh issue view <number> --comments`. Read `AGENTS.md` and any related ADRs in `docs/adr/`.

Produce a plan with these sections:

1. **Goal in plain language:** two or three sentences a non-technical reader would understand.
2. **Approach:** how you would implement it, step by step.
3. **Alternatives considered:** at least one other reasonable approach and why you are not recommending it.
4. **Files to create or change:** with a one-line purpose for each.
5. **Tests:** which tests will prove it works, including edge cases and failure paths. For a bug, the regression test that fails before the fix.
6. **Dependencies:** any new package, with the reason and the alternative. Prefer none.
7. **Open decisions:** anything the owner has not decided yet. Do not choose for the owner.
8. **Size check:** if this will not fit in one pull request of roughly 400 changed lines, propose how to split it.
9. **Branch name:** `<type>/<issue-number>-<short-slug>`, following the standards.

End by asking the owner to approve, change or reject the plan.
