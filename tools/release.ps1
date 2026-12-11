# ---------------------------------------------------------------------------
# release.ps1 — push current branch and create an auto-incremented release tag
#               which triggers .github/workflows/build_windows.yml.
#
# Usage:
#   pwsh tools/release.ps1                     # bump patch (v1.0.36 -> v1.0.37)
#   pwsh tools/release.ps1 -Part minor         # bump minor (v1.0.36 -> v1.1.0)
#   pwsh tools/release.ps1 -Part major         # bump major (v1.0.36 -> v2.0.0)
#   pwsh tools/release.ps1 -Target win         # tag win-v* (Windows-only build)
#   pwsh tools/release.ps1 -Target mac         # tag mac-v* (macOS-only build)
#   pwsh tools/release.ps1 -Target core        # tag core-v* (engine patch only)
#   pwsh tools/release.ps1 -Target patch       # tag patch-v* (engine patch)
#   pwsh tools/release.ps1 -DryRun             # print the plan, change nothing
#   pwsh tools/release.ps1 -NoPush             # create the tag locally only
# ---------------------------------------------------------------------------
param(
    [ValidateSet('patch', 'minor', 'major')]
    [string]$Part = 'patch',

    [ValidateSet('all', 'win', 'mac', 'core', 'patch')]
    [string]$Target = 'all',

    [string]$Remote = 'origin',
    [switch]$Yes,
    [switch]$DryRun,
    [switch]$AllowDirty,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'

function Die([string]$Message) {
    Write-Host "error: $Message" -ForegroundColor Red
    exit 1
}

function Info([string]$Message) {
    Write-Host $Message -ForegroundColor Cyan
}

$prefix = switch ($Target) {
    'all'   { 'v' }
    'win'   { 'win-v' }
    'mac'   { 'mac-v' }
    'core'  { 'core-v' }
    'patch' { 'patch-v' }
}

& git rev-parse --is-inside-work-tree *> $null
if ($LASTEXITCODE -ne 0) { Die 'not a git repository' }

$branch = [string](& git symbolic-ref --quiet --short HEAD)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($branch)) {
    Die 'HEAD is detached; checkout a branch first'
}
$branch = $branch.Trim()

if (-not $AllowDirty) {
    $dirty = (& git status --porcelain --untracked-files=no)
    if ($dirty) { Die 'working tree has uncommitted changes; commit/stash them or pass -AllowDirty' }
}

$latest = (& git tag --list "$prefix[0-9]*" --sort=-v:refname | Select-Object -First 1)
$basePrefix = $prefix
if ([string]::IsNullOrWhiteSpace($latest) -and $prefix -ne 'v') {
    $latest = (& git tag --list 'v[0-9]*' --sort=-v:refname | Select-Object -First 1)
    $basePrefix = 'v'
    if (-not [string]::IsNullOrWhiteSpace($latest)) {
        Info "No '$prefix' tags found; basing version on $($latest.Trim())"
    }
}
if ([string]::IsNullOrWhiteSpace($latest)) {
    $major = 1; $minor = 0; $patch = 0
    Info 'No release tags found; starting at 1.0.0'
}
else {
    $latest = $latest.Trim()
    $base = $latest.Substring($basePrefix.Length)
    $parts = $base.Split('.')
    if ($parts.Count -lt 3) { Die "cannot parse version from tag '$latest'" }
    $major = 0; $minor = 0; $patch = 0
    if (-not [int]::TryParse($parts[0], [ref]$major) -or
        -not [int]::TryParse($parts[1], [ref]$minor) -or
        -not [int]::TryParse($parts[2], [ref]$patch)) {
        Die "cannot parse version from tag '$latest'"
    }
    Info "Latest tag: $latest"
}

switch ($Part) {
    'major' { $major++; $minor = 0; $patch = 0 }
    'minor' { $minor++; $patch = 0 }
    'patch' { $patch++ }
}

$newTag = "$prefix$major.$minor.$patch"

& git rev-parse -q --verify "refs/tags/$newTag" *> $null
if ($LASTEXITCODE -eq 0) { Die "tag '$newTag' already exists locally" }

if (-not $NoPush) {
    & git ls-remote --exit-code --tags $Remote "refs/tags/$newTag" *> $null
    if ($LASTEXITCODE -eq 0) { Die "tag '$newTag' already exists on '$Remote'" }
    if ($LASTEXITCODE -ne 2) { Die "cannot query remote '$Remote' (git ls-remote exit $LASTEXITCODE)" }
}

$head = [string](& git rev-parse --short HEAD)
$head = $head.Trim()

Info 'Plan:'
Info "  branch : $branch ($head)"
Info "  tag    : $newTag"
Info "  remote : $Remote"
if ($DryRun) { Info '  mode   : dry run (no changes)' }

if ($DryRun) { exit 0 }

if (-not $Yes) {
    $answer = Read-Host "Create tag '$newTag' and push to $Remote? [y/N]"
    if ($answer -notmatch '^[Yy]$') { Info 'Aborted.'; exit 1 }
}

& git tag -a $newTag -m "release: $newTag"
if ($LASTEXITCODE -ne 0) { Die "failed to create tag '$newTag'" }
Info "Created tag $newTag"

if ($NoPush) {
    Info 'Skipping push (-NoPush). Push later with:'
    Info "  git push $Remote HEAD:refs/heads/$branch; git push $Remote $newTag"
    exit 0
}

& git push $Remote "HEAD:refs/heads/$branch"
if ($LASTEXITCODE -ne 0) { Die "failed to push branch '$branch'" }

& git push $Remote "refs/tags/$newTag"
if ($LASTEXITCODE -ne 0) { Die "failed to push tag '$newTag'" }

Info "Pushed $branch and $newTag to $Remote"

$url = [string](& git remote get-url $Remote 2>$null)
if ($url -match 'github\.com[:/]([^/]+)/([^/.]+)') {
    Info "CI: https://github.com/$($Matches[1])/$($Matches[2])/actions"
}
