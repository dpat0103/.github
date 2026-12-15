#Requires -Version 7
<#
.SYNOPSIS
    Makes Claude Code and Codex on this machine follow STANDARDS.md in every folder.

.DESCRIPTION
    - ~/.claude/CLAUDE.md gets a block that imports STANDARDS.md from this clone, so pulling
      this repository updates Claude Code straight away.
    - ~/.codex/AGENTS.md gets a block with a copy of STANDARDS.md, because Codex cannot
      import files. Run this script again after pulling a new version.
    - The skills in skills/ are copied to ~/.claude/skills and ~/.codex/skills, and the
      reviewer agent to ~/.claude/agents.
    - ~/.claude/settings.json turns off Claude Code's default attribution (the co-author
      trailer, the PR footer and session links), so you are the only credited author, and
      adds rules that stop Claude Code from force-pushing or pushing straight to main.

    Only the managed blocks and the named skills are changed; everything else in those files
    is kept. Files are backed up to ~/.claude/standards-backups before they are changed.
    Running it again is safe.

.EXAMPLE
    pwsh scripts/install-local.ps1 -DryRun
    pwsh scripts/install-local.ps1
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$SkipSkills,
    [switch]$SkipSettings,
    [string]$ClaudeHome = (Join-Path $HOME '.claude'),
    [string]$CodexHome = $(if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' })
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Standards.psm1') -Force
Set-StandardsDryRun $DryRun.IsPresent

$root = Get-StandardsRoot
$version = Get-StandardsVersion
$backupDir = Join-Path $ClaudeHome "standards-backups/$(Get-Date -Format 'yyyyMMdd-HHmmss')"

function Backup-File([string]$Path) {
    if ($DryRun -or -not (Test-Path -LiteralPath $Path)) { return }
    $relative = [IO.Path]::GetRelativePath($HOME, $Path) -replace '[\\/:]', '_'
    New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
    Copy-Item -LiteralPath $Path -Destination (Join-Path $backupDir $relative) -Recurse -Force
}

function Set-FileBlock([string]$Path, [string]$Block) {
    $original = Read-TextFile $Path
    $updated = Update-ManagedBlock -Text $original -Block $Block
    if ($original -and ($original -replace "`r`n", "`n") -eq $updated) {
        Write-Host "  $Path is already up to date"
        return
    }
    $action = if ($null -eq $original) { 'create' } elseif (Get-BlockVersion $original) { "update (was v$(Get-BlockVersion $original))" } else { 'add the standards block to' }
    Invoke-Change "$action $Path" {
        Backup-File $Path
        Write-TextFile -Path $Path -Text $updated -Original $original
    }
}

Write-Host "Engineering standards v$version from $root`n"

# 1. Claude Code: import STANDARDS.md from this clone.
Write-Host 'Claude Code instructions'
$standardsPath = (Join-Path $root 'STANDARDS.md') -replace '\\', '/'
$homePath = $HOME -replace '\\', '/'
$importPath = if ($standardsPath.StartsWith("$homePath/", [StringComparison]::OrdinalIgnoreCase)) { '~' + $standardsPath.Substring($homePath.Length) } else { $standardsPath }
$claudeBody = @"
## My engineering standards

These apply in every repository. A repository's own AGENTS.md or CLAUDE.md can add or override rules for that repository, and its copy of the standards wins where the two differ.

@$importPath
"@
Set-FileBlock (Join-Path $ClaudeHome 'CLAUDE.md') (Get-StandardsBlock -Body $claudeBody -Note 'managed by install-local.ps1 in dpat0103/.github')

# 2. Codex: a copy, because AGENTS.md cannot import other files.
Write-Host "`nCodex instructions"
$codexNote = "These apply in every repository. A repository's own AGENTS.md can add or override rules for that repository, and its copy of the standards wins where the two differ."
$codexBody = (Get-StandardsText) -replace '^## Engineering standards', "## My engineering standards`n`n$codexNote"
Set-FileBlock (Join-Path $CodexHome 'AGENTS.md') (Get-StandardsBlock -Body $codexBody -Note 'managed by install-local.ps1 in dpat0103/.github; edit STANDARDS.md there and run it again')

# 3. Skills and the reviewer agent.
if (-not $SkipSkills) {
    Write-Host "`nSkills and agents"
    foreach ($skill in Get-ChildItem (Join-Path $root 'skills') -Directory) {
        foreach ($target in @((Join-Path $ClaudeHome "skills/$($skill.Name)"), (Join-Path $CodexHome "skills/$($skill.Name)"))) {
            Invoke-Change "install the $($skill.Name) skill to $target" {
                Backup-File $target
                if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
                Copy-Item -LiteralPath $skill.FullName -Destination $target -Recurse
            }
        }
    }
    foreach ($agent in Get-ChildItem (Join-Path $root 'agents') -File -Filter *.md) {
        $target = Join-Path $ClaudeHome "agents/$($agent.Name)"
        Invoke-Change "install the $($agent.BaseName) agent to $target" {
            Backup-File $target
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
            Copy-Item -LiteralPath $agent.FullName -Destination $target -Force
        }
    }
}

# 4. Claude Code settings: commit trailer and push rules.
if (-not $SkipSettings) {
    Write-Host "`nClaude Code settings"
    $settingsPath = Join-Path $ClaudeHome 'settings.json'
    $raw = Read-TextFile $settingsPath
    try {
        $settings = if ($raw) { $raw | ConvertFrom-Json -AsHashtable } else { [ordered]@{} }
    } catch {
        Write-Warning "$settingsPath is not valid JSON, so it was left alone. Add the attribution and deny rules by hand."
        $settings = $null
    }
    if ($null -ne $settings) {
        $changes = @()
        # The owner takes the credit: Claude Code adds no trailer, footer or session link by default.
        # Attribution happens only when the owner confirms it (STANDARDS.md section 7).
        $attribution = [ordered]@{ commit = ''; pr = ''; sessionUrl = $false }
        $current = $settings['attribution']
        if (-not $current -or $current['commit'] -ne '' -or $current['pr'] -ne '' -or $current['sessionUrl'] -ne $false) {
            $settings['attribution'] = $attribution
            $changes += 'no Claude attribution on commits or pull requests (no co-author trailer, footer or session link)'
        }
        $deny = @(
            'Bash(git push --force *)', 'Bash(git push -f *)', 'Bash(git push origin main)', 'Bash(git push origin main *)',
            'PowerShell(git push --force *)', 'PowerShell(git push -f *)', 'PowerShell(git push origin main)', 'PowerShell(git push origin main *)'
        )
        if (-not $settings['permissions']) { $settings['permissions'] = [ordered]@{} }
        $existingDeny = @($settings['permissions']['deny'] | Where-Object { $_ })
        $missing = @($deny | Where-Object { $_ -notin $existingDeny })
        if ($missing.Count) {
            $settings['permissions']['deny'] = @($existingDeny + $missing)
            $changes += "deny rules for force-pushing and pushing straight to main ($($missing.Count) added)"
        }
        if ($changes.Count) {
            Invoke-Change "update $settingsPath with: $($changes -join '; ')" {
                Backup-File $settingsPath
                Write-TextFile -Path $settingsPath -Text (($settings | ConvertTo-Json -Depth 32) + "`n") -Original $raw
            }
        } else {
            Write-Host "  $settingsPath is already up to date"
        }
    }
}

Write-Host ''
if ($DryRun) {
    Write-Host 'Dry run: nothing was changed. Run again without -DryRun to apply.' -ForegroundColor DarkYellow
} else {
    if (Test-Path $backupDir) { Write-Host "Previous versions of changed files are in $backupDir" }
    Write-Host 'Done. Start a new Claude Code or Codex session to pick up the changes.' -ForegroundColor Green
}
