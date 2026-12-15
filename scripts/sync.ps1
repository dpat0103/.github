#Requires -Version 7
<#
.SYNOPSIS
    Brings each project repository's copy of the standards up to date through a pull request.

.DESCRIPTION
    For each repository (config/repos.txt, or -Repo):
    - In AGENTS.md, replaces the block between the standards:start and standards:end markers
      with the current STANDARDS.md. If there is no block yet, it is added at the end and the
      project's own text is left as it is. If there is no AGENTS.md, one is created from
      templates/AGENTS.md.
    - Makes sure CLAUDE.md imports AGENTS.md (creates it, or adds "@AGENTS.md" at the top).
    - Commits on chore/sync-standards-v<version>, pushes, and opens a pull request for you to
      review and merge. Nothing is pushed to main.

    -Labels and -Settings also apply the shared labels (create or update only, never delete)
    and the squash-only merge settings directly to the repository. They are off by default.

    With -DryRun the repositories are cloned and changed in a temporary folder only, so you
    can read the result; nothing is pushed.

.EXAMPLE
    pwsh scripts/sync.ps1 -DryRun
    pwsh scripts/sync.ps1 -Repo dpat0103/CivicLens
    pwsh scripts/sync.ps1 -Labels -Settings
#>
[CmdletBinding()]
param(
    [string[]]$Repo,
    [switch]$Labels,
    [switch]$Settings,
    [switch]$DryRun,
    [string]$WorkDir = (Join-Path ([IO.Path]::GetTempPath()) "standards-sync-$(Get-Date -Format 'yyyyMMdd-HHmmss')")
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Standards.psm1') -Force
Set-StandardsDryRun $DryRun.IsPresent

$root = Get-StandardsRoot
$version = Get-StandardsVersion
$block = Get-StandardsBlock
$branch = "chore/sync-standards-v$version"

if (-not $Repo) {
    $Repo = Get-Content (Join-Path $root 'config/repos.txt') | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }
}

function Invoke-Git {
    param([Parameter(Mandatory, Position = 0)][string[]]$GitArgs, [switch]$Allow)
    $out = & git @GitArgs 2>&1
    $code = $LASTEXITCODE
    if ($code -ne 0 -and -not $Allow) { throw "git $($GitArgs -join ' ') failed: $($out | Out-String)" }
    [pscustomobject]@{ ExitCode = $code; Output = ($out | Out-String).Trim() }
}

function Get-ReleaseNotes {
    # The CHANGELOG section for this version, for the pull request description.
    $changelog = [IO.File]::ReadAllText((Join-Path $root 'CHANGELOG.md')) -replace "`r`n", "`n"
    $pattern = "(?s)## \[$([regex]::Escape($version))\][^\n]*\n(.*?)(?=\n## \[|\z)"
    if ($changelog -match $pattern) { return $Matches[1].Trim() -replace '(?m)^### ', '#### ' }
    return '_No changelog entry for this version._'
}

Assert-GhReady
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
Write-Host "Syncing engineering standards v$version to $($Repo.Count) repositories`n"
$results = @()

foreach ($r in $Repo) {
    Write-Host $r -ForegroundColor Cyan
    try {
        $info = Get-RepoInfo $r
        if (-not $info) { throw 'not found, or no access' }
        if ($info.archived) { throw 'archived' }
        $default = $info.default_branch

        if ($Labels) { Sync-Labels $r }
        if ($Settings) { Set-RepoSettings $r }

        $dir = Join-Path $WorkDir ($r -replace '/', '__')
        Invoke-Gh @('repo', 'clone', $r, $dir, '--', '--depth', '1', '--quiet') | Out-Null
        Push-Location $dir
        try {
            if ((Invoke-Git @('ls-remote', '--exit-code', '--heads', 'origin', $branch) -Allow).ExitCode -eq 0) {
                Write-Host "  $branch already exists; merge or close its pull request first"
                $results += [pscustomobject]@{ Repo = $r; Result = 'skipped: sync branch exists' }
                continue
            }
            Invoke-Git @('switch', '--quiet', '-c', $branch) | Out-Null
            $changes = @()

            # AGENTS.md
            $agentsPath = Join-Path $dir 'AGENTS.md'
            $agents = Read-TextFile $agentsPath
            if ($null -eq $agents) {
                $text = ([IO.File]::ReadAllText((Join-Path $root 'templates/AGENTS.md'))).Replace('{{PROJECT}}', $info.name).Replace('{{STANDARDS_BLOCK}}', $block)
                Write-TextFile -Path $agentsPath -Text $text
                $changes += 'AGENTS.md: created from the template, with the standards block and empty project sections to fill in.'
            } else {
                $updated = Update-ManagedBlock -Text $agents -Block $block
                if ($updated -ne ($agents -replace "`r`n", "`n")) {
                    $was = Get-BlockVersion $agents
                    Write-TextFile -Path $agentsPath -Text $updated -Original $agents
                    $changes += if ($was) { "AGENTS.md: updated the standards block from v$was to v$version." } else { 'AGENTS.md: added the standards block at the end. The project''s own text above it is unchanged.' }
                }
            }

            # CLAUDE.md
            $claudePath = Join-Path $dir 'CLAUDE.md'
            $claude = Read-TextFile $claudePath
            if ($null -eq $claude) {
                Write-TextFile -Path $claudePath -Text ([IO.File]::ReadAllText((Join-Path $root 'templates/CLAUDE.md')))
                $changes += 'CLAUDE.md: created so Claude Code reads AGENTS.md.'
            } elseif ($claude -notmatch '(?m)^@AGENTS\.md\s*$') {
                Write-TextFile -Path $claudePath -Text ("@AGENTS.md`n`n" + ($claude -replace "`r`n", "`n")) -Original $claude
                $changes += 'CLAUDE.md: added "@AGENTS.md" at the top so Claude Code reads the shared standards.'
            }

            if (-not $changes) {
                Write-Host '  already up to date'
                $results += [pscustomobject]@{ Repo = $r; Result = 'up to date' }
                continue
            }
            $changes | ForEach-Object { Write-Host "  $_" }

            $title = "chore: sync engineering standards to v$version"
            $why = 'Keeps the shared engineering standards that assistants read in this repository the same as the source of truth in dpat0103/.github.'
            Invoke-Git @('add', '-A') | Out-Null
            Invoke-Git @('commit', '--quiet', '-m', $title, '-m', $why) | Out-Null

            if ($DryRun) {
                $stat = (Invoke-Git @('--no-pager', 'diff', '--stat', 'HEAD~1', 'HEAD')).Output
                Write-Host ($stat -replace '(?m)^', '    ') -ForegroundColor DarkGray
                Write-Host "  [dry run] would push $branch and open a pull request; the result is in $dir" -ForegroundColor DarkYellow
                $results += [pscustomobject]@{ Repo = $r; Result = 'dry run: changes ready' }
                continue
            }

            Invoke-Git @('push', '--quiet', '-u', 'origin', $branch) | Out-Null
            $prBody = @"
## Summary

Brings this repository's copy of the shared engineering standards to v$version, so every assistant working here follows the same rules as the rest of the portfolio. No code changes.

## What changed and why

$(($changes | ForEach-Object { "- $_" }) -join "`n")

The block between the ``standards:start`` and ``standards:end`` markers is managed by ``scripts/sync.ps1`` in [dpat0103/.github](https://github.com/dpat0103/.github). Edit STANDARDS.md there rather than here.

### What's new in v$version

$(Get-ReleaseNotes)

## How it was tested

Generated by ``scripts/sync.ps1``. Documentation only.

## Decisions, risks and follow-ups

- [ ] Read this repository's own sections of AGENTS.md and remove or update rules that the standards now cover or contradict (for example merge method, branch names, commit style or AI attribution). Where this project deliberately differs, say so in its own section. If this repository should keep adding AI attribution for a specific process, write that agreement in its "Project rules" section; otherwise none is added.

"@
            $create = @('pr', 'create', '--repo', $r, '--base', $default, '--head', $branch, '--title', $title, '--body', $prBody)
            $labelNames = (Invoke-Gh @('label', 'list', '--repo', $r, '--limit', '200', '--json', 'name', '--jq', '.[].name')).Output -split "`n"
            if ('type:chore' -in $labelNames) { $create += @('--label', 'type:chore') }
            $url = (Invoke-Gh $create).Output
            Write-Host "  opened $url" -ForegroundColor Green
            $results += [pscustomobject]@{ Repo = $r; Result = $url }
        } finally { Pop-Location }
    } catch {
        Write-Warning "${r}: $($_.Exception.Message)"
        $results += [pscustomobject]@{ Repo = $r; Result = "failed: $($_.Exception.Message)" }
    }
}

Write-Host ''
$results | Format-Table -AutoSize | Out-String | Write-Host
if (-not $DryRun) { Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue }
