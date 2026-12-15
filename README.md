# dpat0103/.github

The engineering standards for every dpat0103 repository, and the tools that apply them.
[STANDARDS.md](STANDARDS.md) is the single source of truth: how issues, branches, commits,
pull requests, releases, decisions and AI assistance work. Edit the rules here and nowhere
else.

## How the standards reach each place

| Where | How | Updates |
| --- | --- | --- |
| Claude Code on your machine | `~/.claude/CLAUDE.md` imports `STANDARDS.md` from your clone of this repository | Automatically after `git pull` |
| Codex on your machine | `~/.codex/AGENTS.md` holds a copy | Run `install-local.ps1` again |
| GitHub issue forms, PR template, CONTRIBUTING, SECURITY | GitHub uses the files in this repository for every repository without its own | Immediately, nothing to copy |
| Each repository's `AGENTS.md` (read by cloud agents, `@claude`, `@codex` and people) | A managed block between `standards:start` and `standards:end` markers | `sync.ps1` opens a pull request per repository |
| Labels, merge settings, protection for `main` | `new-repo.ps1` for new repositories; `sync.ps1 -Labels -Settings` for existing ones | When you run them |

A repository's own section of `AGENTS.md` can add rules or override one for that project,
as long as it says so.

## Layout

```
STANDARDS.md            the rules
VERSION, CHANGELOG.md   the version of the rules and what changed in each
.github/                issue forms and PR template that GitHub applies to all repositories
CONTRIBUTING.md         applied to all repositories without their own
SECURITY.md             applied to all repositories without their own
config/                 labels, the ruleset for main, merge settings, the repositories to sync
templates/              starter files for new repositories
skills/, agents/        Claude Code and Codex skills, and the reviewer agent
scripts/                install-local.ps1, new-repo.ps1, sync.ps1 and their shared module
```

## Setting up a machine

Needs PowerShell 7, Git and the GitHub CLI signed in (`gh auth login`).

```powershell
git clone https://github.com/dpat0103/.github "$HOME/code/.github"
pwsh "$HOME/code/.github/scripts/install-local.ps1" -DryRun
pwsh "$HOME/code/.github/scripts/install-local.ps1"
```

This sets up:

- The standards in `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`.
- The `open-issue`, `plan-task`, `pr-ready` and `decide` skills for both tools, and the
  `reviewer` agent for Claude Code.
- Claude Code with its default attribution turned off (no co-author trailer, no
  "Generated with Claude Code" footer, no session links), so you are the only credited
  author unless you confirm otherwise.
- Rules that stop Claude Code from force-pushing or pushing straight to `main`. This
  matters for private repositories, where GitHub Free cannot protect `main`.

Only the managed blocks, the named skills and those settings change. Everything else in
those files is kept, and the previous versions are saved in `~/.claude/standards-backups`.
Use `-SkipSkills` or `-SkipSettings` to leave those parts out.

## Starting a new repository

```powershell
pwsh scripts/new-repo.ps1 -Name my-project -Visibility public -Stack python -Description "One line about it" -DryRun
pwsh scripts/new-repo.ps1 -Name my-project -Visibility public -Stack python -Description "One line about it" -Topics python,fastapi
```

`-Stack` is `python`, `node` or `none` and picks the CI workflow, `.gitignore` and
Dependabot entry. `-DryRun` writes the starter files to a temporary folder for you to read
and lists the GitHub changes without making them. Afterwards, fill in the "This project"
sections of `AGENTS.md` in the first pull request, and add the repository to
`config/repos.txt`.

## Changing the standards

1. Edit `STANDARDS.md` in a pull request, the same way as any other change.
2. Bump `VERSION` and add the change to `CHANGELOG.md`: patch for wording, minor for a new
   or changed rule, major for a change that existing repositories must catch up with.
3. Merge, then pull on your machine. Claude Code has the new rules straight away. Run
   `install-local.ps1` again for Codex and the skills.
4. Update the repositories:

```powershell
pwsh scripts/sync.ps1 -DryRun
pwsh scripts/sync.ps1
```

Each repository gets a `chore: sync engineering standards to vX.Y.Z` pull request. Before
merging it, read that repository's own sections of `AGENTS.md` and remove anything the
standards now cover or contradict.

## Limits

- This repository must be public for GitHub to apply its templates to other repositories.
- A repository with its own `.github/ISSUE_TEMPLATE` folder uses only its own forms, and
  one with its own pull request template uses only that. Delete them to inherit these.
- GitHub does not share labels between repositories, so the scripts create them.
- On GitHub Free, rulesets and secret scanning work only on public repositories.
- For Codex, the rule in `~/.codex/AGENTS.md` is what keeps attribution out. If your Codex
  version has its own commit attribution option, turn it off too. The `reviewer` agent and
  `pr-ready` skill check branches for stray attribution before a push.
- Attaching screenshots from the command line needs a recent GitHub CLI with `--attach`
  (`gh pr create --help` lists it). Update gh if it is missing.
