<#
.SYNOPSIS
    Removes SwarmDev agents and skills for GitHub Copilot, Claude Code, and/or Codex.

.DESCRIPTION
    Deletes the agent files and skill folders that this repository provides, using
    the same per-platform names the installer writes. Only items shipped by this
    repo are removed; other agents and skills you have are left untouched.

.PARAMETER Target
    One or more of: copilot, claude, codex, all. Defaults to copilot.

.PARAMETER Destination
    Root directory to clean, overriding the selected target's default.
    Only valid when a single target is selected.

.PARAMETER SkillsDestination
    Skills directory to clean, overriding the target's default.
    Only valid when a single target is selected.

.PARAMETER DryRun
    Show what would be removed without deleting anything.

.EXAMPLE
    ./install/uninstall.ps1 -Target all -DryRun
#>
[CmdletBinding()]
param(
    [ValidateSet("copilot", "claude", "codex", "all")]
    [string[]]$Target = @("copilot"),
    [string]$Destination,
    [string]$SkillsDestination,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "lib.ps1")

$repoRoot  = Split-Path -Parent $PSScriptRoot
$agentsSrc = Join-Path $repoRoot "agents"
$skillsSrc = Join-Path $repoRoot "skills"

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }

$targets = Resolve-SwarmDevTargets $Target
if (($Destination -or $SkillsDestination) -and $targets.Count -gt 1) {
    throw "-Destination and -SkillsDestination require exactly one -Target."
}

$map = Read-SwarmDevTargetMap (Join-Path $PSScriptRoot "targets.psv")

foreach ($t in $targets) {
    $paths      = Get-SwarmDevTargetPaths -Target $t -Destination $Destination -SkillsDestination $SkillsDestination
    $agentsDest = $paths.Agents
    $skillsDest = $paths.Skills

    Write-Step "Uninstalling SwarmDev for '$t'"
    Write-Host "  agents -> $agentsDest"
    Write-Host "  skills -> $skillsDest"
    if ($DryRun) { Write-Host "(dry run - nothing will be deleted)" -ForegroundColor Yellow }

    Write-Step "Agents"
    Get-ChildItem $agentsSrc -Filter "*.agent.md" -File | ForEach-Object {
        $parts = Get-SwarmDevAgentParts $_.FullName
        $row   = $map | Where-Object { $_.Agent -eq $parts.Name } | Select-Object -First 1
        if (-not $row -and $t -ne "copilot") { return }

        $fileName = Get-SwarmDevAgentFileName -Target $t -Parts $parts -Row $row -SourceFileName $_.Name
        $outPath  = Join-Path $agentsDest $fileName
        if (Test-Path $outPath) {
            if ($DryRun) { Write-Host "  would remove $fileName" }
            else { Remove-Item $outPath -Force; Write-Host "  removed $fileName" }
        }
    }

    Write-Step "Skills"
    $skillNames = @(Get-ChildItem $skillsSrc -Directory | ForEach-Object Name)
    # The generated /swarmdev command, Claude Code only.
    if ($t -eq "claude") { $skillNames += "swarmdev" }
    $skillNames | ForEach-Object {
        $outPath = Join-Path $skillsDest $_
        if (Test-Path $outPath) {
            if ($DryRun) { Write-Host "  would remove $_/" }
            else { Remove-Item $outPath -Recurse -Force; Write-Host "  removed $_/" }
        }
    }

    if ($t -eq "copilot") {
        $hooksDest = [System.IO.Path]::GetFullPath((Join-Path $paths.Agents "..\hooks"))
        if (Test-Path $hooksDest) {
            Write-Step "Hooks"
            # scan-ledger.ps1 is the PowerShell hook older installs wrote.
            foreach ($name in @("scan-ledger.exe", "scan-ledger", "scan-ledger.ps1")) {
                $hookFile = Join-Path $hooksDest $name
                if (Test-Path $hookFile) {
                    if ($DryRun) { Write-Host "  would remove $name" }
                    else { Remove-Item $hookFile -Force; Write-Host "  removed $name" }
                }
            }
            # Only remove hooks.json if it is ours; a hand-merged file is left alone.
            $configDest = Join-Path $hooksDest "hooks.json"
            if (Test-Path $configDest) {
                $content = [System.IO.File]::ReadAllText($configDest)
                if ($content -match "SwarmDev") {
                    if ($DryRun) { Write-Host "  would remove hooks.json" }
                    else { Remove-Item $configDest -Force; Write-Host "  removed hooks.json" }
                }
                else { Write-Host "  kept hooks.json (not written by SwarmDev)" -ForegroundColor Yellow }
            }
        }
    }
}

Write-Step "Done."
