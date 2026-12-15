---
name: decide
description: Present the options for an open design decision with honest tradeoffs, then record the owner's choice as an ADR.
argument-hint: "[decision issue number or question]"
disable-model-invocation: true
---

Help the owner make this decision: $ARGUMENTS

If the argument is an issue number, read it with `gh issue view <number> --comments`. Read `AGENTS.md` and the existing ADRs in `docs/adr/`.

**Part 1: present the options. Do not choose.**

1. Restate the decision in plain language and explain why it matters for this project.
2. List the realistic options, usually two or three. For each one: how it works, its strengths, its weaknesses and failure modes, and what it means for the code, tests, cost and operations.
3. Say honestly what you are unsure about and what should be checked in official documentation. Do not invent behavior, limits or prices.
4. Name the questions the owner should answer to choose.
5. If asked for a recommendation, give one with reasons, and say clearly that the decision is the owner's.

Wait for the owner's decision and reasoning.

**Part 2: record it, after the owner decides.**

1. Draft an ADR in `docs/adr/` from `docs/adr/0000-template.md`, numbered after the highest existing ADR, using the owner's reasoning in the owner's words where possible. Create the folder and template if they do not exist.
2. If `AGENTS.md` lists the decision as open, move it to the decisions made, with a one-line summary and a link to the ADR.
3. Show the owner both changes before committing. The pull request closes the decision issue.
