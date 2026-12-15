#Requires -Version 7
<#
.SYNOPSIS
    Creates a new GitHub repository that follows the engineering standards from day one.

.DESCRIPTION
    1. Creates the repository with gh (with a LICENSE and .gitignore if asked) and clones it.
    2. Adds the starter files from templates/: AGENTS.md with the standards block, CLAUDE.md,
       README, CHANGELOG, .gitattributes, .editorconfig, Dependabot, release note categories,
       the PR title check, an ADR template and, with -Stack, a CI workflow.
    3. Commits them as the one allowed direct commit to main and pushes.
    4. Sets squash-only merging and branch deletion, the shared labels, Dependabot alerts,
       secret scanning (public only) and the ruleset that protects main (public only on
       GitHub Free).

    Issue forms, the pull request template, CONTRIBUTING and SECURITY are not copied: GitHub
    takes them from dpat0103/.github for every repository that has none of its own.

    With -DryRun nothing is created on GitHub: the starter files are written to a temporary
    folder so you can look at them, and every GitHub change is listed instead of made.

.EXAMPLE
    pwsh scripts/new-repo.ps1 -Name budget-buddy -Visibility public -Stack python -Description "Tracks shared expenses" -DryRun
    pwsh scripts/new-repo.ps1 -Name budget-buddy -Visibility public -Stack python -Description "Tracks shared expenses" -Topics python,fastapi
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9._-]+$')][string]$Name,
    [Parameter(Mandatory)][ValidateSet('public', 'private')][string]$Visibility,
    [string]$Description = '',
    [ValidateSet('none', 'python', 'node')][string]$Stack = 'none',
    [ValidateSet('mit', 'none')][string]$License = 'mit',
    [string[]]$Topics = @(),
    [string]$Owner = 'dpat0103',
    [string]$Path = (Get-Location).Path,
    # Require the CI job "checks" before merging. Use once CI exists (-Stack python or node).
    [switch]$RequireChecks,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Standards.psm1') -Force
Set-StandardsDryRun $DryRun.IsPresent

$root = Get-StandardsRoot
$templates = Join-Path $root 'templates'
$version = Get-StandardsVersion
$repo = "$Owner/$Name"

function Invoke-Git {
    param([Parameter(Mandatory, Position = 0)][string[]]$GitArgs)
    $out = & git @GitArgs 2>&1
    if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed: $($out | Out-String)" }
}

function Expand-Template([string]$RelativePath, [hashtable]$Values) {
    $text = [IO.File]::ReadAllText((Join-Path $templates $RelativePath))
    foreach ($key in $Values.Keys) { $text = $text.Replace("{{$key}}", $Values[$key]) }
    $text
}

# Preflight
Assert-GhReady
if (Get-RepoInfo $repo) { throw "$repo already exists on GitHub." }
$Topics = @($Topics -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($RequireChecks -and $Stack -eq 'none') { throw '-RequireChecks needs a CI workflow; pass -Stack python or -Stack node.' }

$dir = if ($DryRun) { Join-Path ([IO.Path]::GetTempPath()) "new-repo-preview-$Name" } else { Join-Path $Path $Name }
if (Test-Path -LiteralPath $dir) {
    if ($DryRun) { Remove-Item -LiteralPath $dir -Recurse -Force } else { throw "$dir already exists." }
}

Write-Host "Creating $repo ($Visibility) with engineering standards v$version`n"

# 1. Create and clone
$create = @('repo', 'create', $repo, "--$Visibility", '--clone')
if ($Description) { $create += @('--description', $Description) }
if ($License -ne 'none') { $create += @('--license', $License) }
$gitignore = @{ python = 'Python'; node = 'Node' }[$Stack]
if ($gitignore) { $create += @('--gitignore', $gitignore) }
Invoke-Change "create $repo on GitHub and clone it to $dir" {
    Push-Location $Path
    try { Invoke-Gh $create | Out-Null } finally { Pop-Location }
}
if ($DryRun) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Push-Location $dir; try { Invoke-Git @('init', '--quiet', '--initial-branch', 'main') } finally { Pop-Location }
}

# 2. Starter files
$values = @{ PROJECT = $Name; DESCRIPTION = $Description; STANDARDS_BLOCK = (Get-StandardsBlock) }
$dependabotStack = switch ($Stack) {
    'python' { "`n  - package-ecosystem: pip`n    directory: /`n    schedule:`n      interval: weekly`n      day: monday`n    labels: [""dependencies""]`n    commit-message:`n      prefix: chore`n      include: scope`n    groups:`n      python-minor-and-patch:`n        update-types: [minor, patch]" }
    'node' { "`n  - package-ecosystem: npm`n    directory: /`n    schedule:`n      interval: weekly`n      day: monday`n    labels: [""dependencies""]`n    commit-message:`n      prefix: chore`n      include: scope`n    groups:`n      npm-minor-and-patch:`n        update-types: [minor, patch]" }
    default { '' }
}
$values.DEPENDABOT_STACK = $dependabotStack

$files = [ordered]@{
    'AGENTS.md'                          = 'AGENTS.md'
    'CLAUDE.md'                          = 'CLAUDE.md'
    'README.md'                          = 'README.md'
    'CHANGELOG.md'                       = 'CHANGELOG.md'
    '.gitattributes'                     = '.gitattributes'
    '.editorconfig'                      = '.editorconfig'
    '.github/dependabot.yml'             = '.github/dependabot.yml'
    '.github/release.yml'                = '.github/release.yml'
    '.github/workflows/pr-title.yml'     = '.github/workflows/pr-title.yml'
    'docs/adr/0000-template.md'          = 'docs/adr/0000-template.md'
}
if ($Stack -ne 'none') { $files['.github/workflows/ci.yml'] = "ci/$Stack.yml" }

Write-Host "  write $($files.Count) starter files"
foreach ($target in $files.Keys) {
    $text = (Expand-Template $files[$target] $values).TrimEnd() + "`n"
    Write-TextFile -Path (Join-Path $dir $target) -Text $text
}

# 3. The one direct commit to main
$message = "chore: set up repository from engineering standards v$version"
$body = 'Adds the starter files from dpat0103/.github: agent instructions with the shared standards, README and CHANGELOG skeletons, line ending and editor settings, Dependabot, release note categories, the PR title check and the ADR template.'
Push-Location $dir
try {
    Invoke-Git @('add', '-A')
    Invoke-Git @('commit', '--quiet', '-m', $message, '-m', $body)
    Invoke-Git @('branch', '-M', 'main')
    Invoke-Change "push '$message' to main" { Invoke-Git @('push', '--quiet', '-u', 'origin', 'main') }
} finally { Pop-Location }

# 4. Repository settings
Set-RepoSettings $repo
if ($Topics) {
    Invoke-Change "add topics: $($Topics -join ', ')" { Invoke-Gh (@('repo', 'edit', $repo) + ($Topics | ForEach-Object { '--add-topic', $_ })) | Out-Null }
}
Sync-Labels $repo -RemoveDefaults
Set-SecurityFeatures $repo -IsPublic ($Visibility -eq 'public')
Set-MainRuleset $repo -RequiredChecks $(if ($RequireChecks) { @('checks') } else { @() })

Write-Host ''
if ($DryRun) {
    Write-Host "Dry run: nothing was created on GitHub. The starter files are in $dir" -ForegroundColor DarkYellow
} else {
    Write-Host "Done: https://github.com/$repo" -ForegroundColor Green
    Write-Host 'Next:'
    Write-Host '  - Fill in the "This project" sections of AGENTS.md and the README (in a pull request).'
    Write-Host "  - Create the first milestone: gh api repos/$repo/milestones -f title='v0.1.0'"
    if ($Stack -ne 'none' -and -not $RequireChecks) {
        Write-Host '  - After CI passes once, make it required before merging:'
        Write-Host "    pwsh -c `"Import-Module '$PSScriptRoot/Standards.psm1'; Set-MainRuleset $repo -RequiredChecks checks`""
    }
}
