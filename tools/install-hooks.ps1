# ---------------------------------------------------------------------------
# install-hooks.ps1 — point this clone at the tracked .githooks directory.
#
# Usage:
#   pwsh tools/install-hooks.ps1              # enable .githooks for this clone
#   pwsh tools/install-hooks.ps1 -Uninstall   # restore git's default hooks path
#   pwsh tools/install-hooks.ps1 -DryRun      # show what would change
#
# Git for Windows runs the .githooks/post-commit shell hook with its bundled
# sh, so no extra runtime is required beyond Git.
# ---------------------------------------------------------------------------
param(
    [switch]$Uninstall,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

function Die([string]$Message) {
    Write-Host "error: $Message" -ForegroundColor Red
    exit 1
}

function Info([string]$Message) {
    Write-Host $Message -ForegroundColor Cyan
}

& git rev-parse --is-inside-work-tree *> $null
if ($LASTEXITCODE -ne 0) { Die 'not a git repository' }

if ($Uninstall) {
    $current = [string](& git config --get core.hooksPath)
    if ($DryRun) {
        if ([string]::IsNullOrWhiteSpace($current)) { $current = '<default>' }
        Info "Would unset core.hooksPath (currently: $($current.Trim()))"
        exit 0
    }
    & git config --unset core.hooksPath *> $null
    Info 'Unset core.hooksPath; git uses .git/hooks again'
    exit 0
}

$repoRoot = [string](& git rev-parse --show-toplevel)
$repoRoot = $repoRoot.Trim()
$hooksDir = Join-Path $repoRoot '.githooks'
if (-not (Test-Path -LiteralPath $hooksDir -PathType Container)) {
    Die "missing $hooksDir (run from a full checkout)"
}

if ($DryRun) {
    Info 'Would set core.hooksPath=.githooks and use these hooks:'
    Get-ChildItem -LiteralPath $hooksDir -File | ForEach-Object { Info "  $($_.FullName)" }
    exit 0
}

& git config core.hooksPath .githooks
if ($LASTEXITCODE -ne 0) { Die 'failed to set core.hooksPath' }

Info 'Enabled tracked hooks from .githooks:'
Get-ChildItem -LiteralPath $hooksDir -File | ForEach-Object { Info "  $($_.FullName)" }
Info 'Disable later with: pwsh tools/install-hooks.ps1 -Uninstall'
