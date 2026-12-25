# Changelog

Changes to the engineering standards in `STANDARDS.md`, newest first. Versions follow
[Semantic Versioning](https://semver.org/): a patch clarifies wording, a minor adds or
changes a rule that existing repositories can adopt without rework, and a major changes a
rule in a way that existing repositories must catch up with.

After a release, run `scripts/sync.ps1` to open a pull request in each project repository.

## [Unreleased]

## [1.1.0] - 2026-12-24

### Changed

- Assistants may now push working branches, open pull requests and squash merge them on the
  owner's behalf without asking each time, once CI and the independent review pass.
  A deployment the repository already runs when `main` changes counts as part of the merge.
  Other deployments, releases, repository settings and cloud resources still need a
  specific request, and the owner is still the only credited author.
- The `pr-ready` skill commits, pushes, opens the pull request and merges it under the same
  conditions.

## [1.0.0] - 2026-12-14

### Added

- First version of the standards, based on the Git and GitHub workflow from
  lifecycle-hub's AGENTS.md, flare-and-tell's CONTRIBUTING.md and RU SnipeZ's release
  process.
- Shared issue forms, pull request template, CONTRIBUTING and SECURITY files that GitHub
  applies to every repository without its own.
- The shared label set and the ruleset that protects `main`.
- Credit rules: the owner is the only credited author, and AI attribution is added only
  with the owner's confirmation or a written standing agreement for a specific process.
- Criteria for screenshots in issues and pull requests, and how assistants attach them.
- `install-local.ps1`, `new-repo.ps1` and `sync.ps1`.
- The `open-issue`, `plan-task`, `pr-ready` and `decide` skills and the `reviewer` agent.
