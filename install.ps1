# agent-toolkit installer for Windows (PowerShell). See install.sh for the
# macOS/Linux equivalent and the authoritative command set; this script
# mirrors it but has not been run against a live Claude Code/Codex install —
# treat it as best-effort and report back anything that doesn't match.
#
# Usage:
#   .\install.ps1 link -Provider claude-code [-Apply]
#   .\install.ps1 status
#
# Creating a symlink on Windows requires Developer Mode enabled, or running
# this from an elevated (Administrator) PowerShell.

param(
    [Parameter(Position = 0)][ValidateSet("link", "status")]
    [string]$Command = "status",
    [string]$Provider = "claude-code",
    [switch]$Apply
)

$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Registry = Join-Path $RepoRoot "registry.json"
$Items = (Get-Content $Registry -Raw | ConvertFrom-Json).items

function Get-TargetDir($Type, $Provider) {
    switch ("$Provider`:$Type") {
        "claude-code:skill"    { return "$HOME\.claude\skills" }
        "claude-code:rule"     { return "$HOME\.claude\rules" }
        "claude-code:agent"    { return "$HOME\.claude\agents" }
        "claude-code:workflow" { return "$HOME\.claude\workflows" }
        "claude-code:hook"     { return "$HOME\.claude\hooks" }
        "codex:skill"          { return "$HOME\.codex\skills" }
        default                { return $null }
    }
}

# Must match install.sh's sha256_of_dir: sha256 of the sorted concatenation
# of each file's own sha256.
function Get-DirHash($Path) {
    $files = Get-ChildItem -Path $Path -Recurse -File | Where-Object { $_.Name -ne ".DS_Store" } | Sort-Object FullName
    $concat = ($files | ForEach-Object { (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower() }) -join "`n"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($concat + "`n")
    $sha = [System.Security.Cryptography.SHA256]::Create()
    -join ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("x2") })
}

if ($Command -eq "status") {
    foreach ($it in $Items) {
        $src = Join-Path $RepoRoot $it.path
        $actual = if (Test-Path -PathType Container $src) { Get-DirHash $src } else { (Get-FileHash $src -Algorithm SHA256).Hash.ToLower() }
        $expected = $it.hash -replace "^sha256:", ""
        if ($actual -eq $expected) {
            Write-Host "OK      $($it.id) ($($it.version))"
        } else {
            Write-Host "DRIFT   $($it.id): registry.json has $($it.hash) but content hashes to sha256:$actual"
        }
    }
    exit 0
}

function Link-Item($it) {
    if ($it.harness -and $it.harness.Count -gt 0 -and ($it.harness -notcontains $Provider)) {
        Write-Host "SKIP    $($it.id) (not listed for $Provider)"
        return
    }
    $dir = Get-TargetDir $it.type $Provider
    if (-not $dir) {
        Write-Host "SKIP    $($it.id) (no known target dir for $Provider/$($it.type))"
        return
    }
    $name = if ($it.type -eq "skill") { $it.id } else { Split-Path -Leaf $it.path }
    $link = Join-Path $dir $name
    $src = Join-Path $RepoRoot $it.path
    if (Test-Path $link) {
        Write-Host "EXISTS  $($it.id) -> $link (left untouched)"
    } else {
        Write-Host "LINK    $($it.id) -> $link"
        if ($Apply) {
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            New-Item -ItemType SymbolicLink -Path $link -Target $src | Out-Null
        }
    }
    foreach ($companionId in $it.companions) {
        $companion = $Items | Where-Object { $_.id -eq $companionId }
        if ($companion) { Link-Item $companion }
        else { Write-Host "WARN    $($it.id) names companion '$companionId' which is not in registry.json" }
    }
}

if ($Command -eq "link") {
    foreach ($it in $Items) { Link-Item $it }
    if (-not $Apply) { Write-Host "DRY RUN - pass -Apply to create symlinks" }
}
