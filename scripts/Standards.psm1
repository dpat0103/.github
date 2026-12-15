# Shared helpers for install-local.ps1, new-repo.ps1 and sync.ps1.
# Requires PowerShell 7 and, for GitHub work, an authenticated GitHub CLI (gh).

Set-StrictMode -Version Latest

$script:DryRun = $false
$script:Root = Split-Path -Parent $PSScriptRoot
$script:BlockPattern = '(?s)<!-- standards:start[^>]*-->.*?<!-- standards:end -->'

function Set-StandardsDryRun([bool]$Enabled) { $script:DryRun = $Enabled }

function Get-StandardsRoot { $script:Root }

function Get-StandardsVersion {
    (Get-Content -Raw (Join-Path $script:Root 'VERSION')).Trim()
}

function Get-StandardsText {
    # STANDARDS.md with every heading one level deeper, so it nests under a file's own title.
    $inFence = $false
    $lines = foreach ($line in (Get-Content (Join-Path $script:Root 'STANDARDS.md'))) {
        if ($line -match '^\s*```') { $inFence = -not $inFence }
        if (-not $inFence -and $line -match '^#{1,5} ') { "#$line" } else { $line }
    }
    ($lines -join "`n").Trim()
}

function Get-StandardsBlock {
    # The managed block placed in each repository's AGENTS.md.
    param([string]$Body = (Get-StandardsText), [string]$Note)
    $version = Get-StandardsVersion
    if (-not $Note) { $Note = 'synced from dpat0103/.github; edit STANDARDS.md there, not here' }
    "<!-- standards:start v$version | $Note -->`n`n$Body`n`n<!-- standards:end -->"
}

function Get-BlockVersion([string]$Text) {
    if ($Text -match '<!-- standards:start v([0-9][^ |]*)') { return $Matches[1] }
    return $null
}

function Update-ManagedBlock {
    # Replaces the managed block in $Text, or appends it at the end when there is none yet.
    param([string]$Text, [string]$Block)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "$Block`n" }
    $normalized = $Text -replace "`r`n", "`n"
    if ($normalized -match $script:BlockPattern) {
        return [regex]::Replace($normalized, $script:BlockPattern, { param($m) $Block }, 'None', [TimeSpan]::FromSeconds(5))
    }
    return $normalized.TrimEnd() + "`n`n" + $Block + "`n"
}

function Read-TextFile([string]$Path) {
    if (Test-Path -LiteralPath $Path) { return [IO.File]::ReadAllText($Path) }
    return $null
}

function Write-TextFile {
    # Writes UTF-8 without a BOM and keeps the file's existing line endings (LF by default).
    param([string]$Path, [string]$Text, [string]$Original)
    $text = $Text -replace "`r`n", "`n"
    if ($Original -and $Original.Contains("`r`n")) { $text = $text -replace "`n", "`r`n" }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($Path, $text, [Text.UTF8Encoding]::new($false))
}

function Invoke-Change {
    # Runs a change, or only describes it in a dry run.
    param([string]$What, [scriptblock]$Do)
    if ($script:DryRun) { Write-Host "  [dry run] would $What" -ForegroundColor DarkYellow; return }
    Write-Host "  $What"
    & $Do
}

function Invoke-Gh {
    # Runs gh with an array of arguments and throws with its output when it fails.
    # Pass -Allow to accept failure; -InputText is sent on standard input.
    param([Parameter(Mandatory, Position = 0)][string[]]$GhArgs, [string]$InputText, [switch]$Allow)
    $out = if ($PSBoundParameters.ContainsKey('InputText')) { $InputText | & gh @GhArgs 2>&1 } else { & gh @GhArgs 2>&1 }
    $code = $LASTEXITCODE
    $text = ($out | Out-String).Trim()
    if ($code -ne 0 -and -not $Allow) { throw "gh $($GhArgs -join ' ') failed ($code): $text" }
    [pscustomobject]@{ ExitCode = $code; Output = $text }
}

function Assert-GhReady {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'The GitHub CLI (gh) is not installed.' }
    $status = Invoke-Gh @('auth', 'status') -Allow
    if ($status.ExitCode -ne 0) { throw "gh is not signed in. Run: gh auth login`n$($status.Output)" }
}

function Get-RepoInfo([string]$Repo) {
    $r = Invoke-Gh @('api', "repos/$Repo") -Allow
    if ($r.ExitCode -ne 0) { return $null }
    $r.Output | ConvertFrom-Json
}

function Set-RepoSettings {
    # Squash merge only, squash commits keep the PR title and body, branches deleted on merge.
    param([string]$Repo)
    $json = Get-Content -Raw (Join-Path $script:Root 'config/repo-settings.json')
    Invoke-Change "set merge settings on $Repo (squash only, delete branches on merge)" {
        Invoke-Gh @('api', '-X', 'PATCH', "repos/$Repo", '--input', '-') -InputText $json | Out-Null
    }
}

function Set-SecurityFeatures {
    param([string]$Repo, [bool]$IsPublic)
    Invoke-Change "turn on Dependabot alerts and security updates for $Repo" {
        Invoke-Gh @('api', '-X', 'PUT', "repos/$Repo/vulnerability-alerts") -Allow | Out-Null
        Invoke-Gh @('api', '-X', 'PUT', "repos/$Repo/automated-security-fixes") -Allow | Out-Null
    }
    if ($IsPublic) {
        $body = '{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}'
        Invoke-Change "turn on secret scanning, push protection and private vulnerability reporting for $Repo" {
            $r = Invoke-Gh @('api', '-X', 'PATCH', "repos/$Repo", '--input', '-') -InputText $body -Allow
            if ($r.ExitCode -ne 0) { Write-Warning "Secret scanning was not turned on: $($r.Output)" }
            # Under the CLI's default API version this PUT returns 204 without changing anything,
            # so pin the version and read the setting back.
            $pvr = @('-H', 'X-GitHub-Api-Version: 2022-11-28')
            Invoke-Gh (@('api', '-X', 'PUT', "repos/$Repo/private-vulnerability-reporting") + $pvr) -Allow | Out-Null
            $enabled = (Invoke-Gh (@('api', "repos/$Repo/private-vulnerability-reporting", '--jq', '.enabled') + $pvr) -Allow).Output
            if ($enabled -ne 'true') { Write-Warning "Private vulnerability reporting is still off for $Repo. Turn it on under Settings > Security." }
        }
    } else {
        Write-Host '  Secret scanning and private vulnerability reporting need a public repository (or a paid plan); skipped.' -ForegroundColor DarkGray
    }
}

function Sync-Labels {
    # Creates or updates the shared labels. With -RemoveDefaults, deletes GitHub's default
    # labels; only new-repo.ps1 uses that, on a repository with no issues yet.
    param([string]$Repo, [switch]$RemoveDefaults)
    $labels = Get-Content -Raw (Join-Path $script:Root 'config/labels.json') | ConvertFrom-Json
    Invoke-Change "create or update $($labels.Count) shared labels on $Repo" {
        foreach ($l in $labels) {
            Invoke-Gh @('label', 'create', $l.name, '--repo', $Repo, '--color', $l.color, '--description', $l.description, '--force') | Out-Null
        }
    }
    if ($RemoveDefaults) {
        $defaults = 'accessibility', 'bug', 'documentation', 'duplicate', 'enhancement', 'good first issue', 'help wanted', 'invalid', 'question', 'wontfix'
        Invoke-Change "remove GitHub's default labels from $Repo" {
            foreach ($d in $defaults) { Invoke-Gh @('label', 'delete', $d, '--repo', $Repo, '--yes') -Allow | Out-Null }
        }
    }
}

function Set-MainRuleset {
    # Creates or updates the "Protect main" ruleset. Rulesets need a public repository on
    # GitHub Free; for a private one this warns and moves on.
    param([string]$Repo, [string[]]$RequiredChecks = @())
    $ruleset = Get-Content -Raw (Join-Path $script:Root 'config/ruleset-main.json') | ConvertFrom-Json -AsHashtable
    if ($RequiredChecks.Count -gt 0) {
        $ruleset.rules += @{
            type       = 'required_status_checks'
            parameters = @{
                strict_required_status_checks_policy = $false
                required_status_checks               = @($RequiredChecks | ForEach-Object { @{ context = $_ } })
            }
        }
    }
    $what = "protect main on $Repo (pull request required, squash only, no force-push or deletion"
    $what += if ($RequiredChecks) { ", required checks: $($RequiredChecks -join ', '))" } else { ')' }
    Invoke-Change $what {
        $existing = Invoke-Gh @('api', "repos/$Repo/rulesets") -Allow
        if ($existing.ExitCode -ne 0) {
            Write-Warning "Rulesets are not available for $Repo (a private repository on GitHub Free). Protect it by making it public, upgrading to GitHub Pro, or relying on the push rules install-local.ps1 adds to Claude Code."
            return
        }
        $id = ($existing.Output | ConvertFrom-Json) | Where-Object { $_.name -eq $ruleset.name } | Select-Object -First 1 -ExpandProperty id
        $method, $path = if ($id) { 'PUT', "repos/$Repo/rulesets/$id" } else { 'POST', "repos/$Repo/rulesets" }
        $r = Invoke-Gh @('api', '-X', $method, $path, '--input', '-') -InputText ($ruleset | ConvertTo-Json -Depth 10) -Allow
        if ($r.ExitCode -ne 0 -and $r.Output -match 'allowed_merge_methods') {
            # Older API versions do not know allowed_merge_methods; the repository settings already enforce squash.
            ($ruleset.rules | Where-Object { $_.type -eq 'pull_request' }).parameters.Remove('allowed_merge_methods')
            $r = Invoke-Gh @('api', '-X', $method, $path, '--input', '-') -InputText ($ruleset | ConvertTo-Json -Depth 10) -Allow
        }
        if ($r.ExitCode -ne 0) { Write-Warning "The ruleset was not saved: $($r.Output)" }
    }
}

Export-ModuleMember -Function Set-StandardsDryRun, Get-StandardsRoot, Get-StandardsVersion, Get-StandardsText,
    Get-StandardsBlock, Get-BlockVersion, Update-ManagedBlock, Read-TextFile, Write-TextFile, Invoke-Change,
    Invoke-Gh, Assert-GhReady, Get-RepoInfo, Set-RepoSettings, Set-SecurityFeatures, Sync-Labels, Set-MainRuleset
