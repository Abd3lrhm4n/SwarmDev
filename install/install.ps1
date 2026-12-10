<#
.SYNOPSIS
    Installs the SwarmDev agents and skills for GitHub Copilot, Claude Code, and/or Codex.

.DESCRIPTION
    Agents are authored once in ./agents as VS Code Copilot "*.agent.md" files and
    translated at install time into each platform's native format:

        copilot   agents -> ~/.copilot/agents/<file>.agent.md   skills -> ~/.copilot/skills/
        claude    agents -> ~/.claude/agents/<name>.md          skills -> ~/.claude/skills/
        codex     agents -> ~/.codex/agents/<name>.toml         skills -> ~/.agents/skills/

    Skills use the Agent Skills SKILL.md format and are copied unchanged for every
    platform. Prompts written for one platform live in platforms/<target>/ and win
    over ./agents there. Models, tools, and sandboxes come from install/targets.psv;
    the models offered come from install/models.psv.

    At a terminal, the installer asks which tool to install for (unless -Target is
    given) and which model each agent should use, once per tool. Press Enter to keep
    the recommended one. Use -Defaults to skip the questions.

    Existing files are overwritten unless -NoClobber is supplied. Use -DryRun to
    preview changes without writing anything.

.PARAMETER Target
    One or more of: copilot, claude, codex, all. Asked for when omitted; copilot when
    nothing can be asked.

.PARAMETER Interactive
    Ask even when input is redirected.

.PARAMETER Defaults
    Ask nothing; use the recommended model for every agent.

.PARAMETER Destination
    Root directory to install into, overriding the selected target's default.
    Only valid when a single target is selected.

.PARAMETER SkillsDestination
    Directory to install skill folders into, overriding the target's default.
    Only valid when a single target is selected.

.PARAMETER DryRun
    Show what would be written without making changes.

.PARAMETER NoClobber
    Skip files that already exist at the destination.

.EXAMPLE
    ./install/install.ps1

.EXAMPLE
    ./install/install.ps1 -Target all -Defaults

.EXAMPLE
    ./install/install.ps1 -Target claude -DryRun
#>
[CmdletBinding()]
param(
    [ValidateSet("copilot", "claude", "codex", "all")]
    [string[]]$Target,
    [switch]$Interactive,
    [switch]$Defaults,
    [string]$Destination,
    [string]$SkillsDestination,
    [switch]$DryRun,
    [switch]$NoClobber
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "lib.ps1")

$repoRoot  = Split-Path -Parent $PSScriptRoot
$agentsSrc = Join-Path $repoRoot "agents"
$skillsSrc = Join-Path $repoRoot "skills"
$hooksSrc  = Join-Path $repoRoot "hooks"

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }

if (-not (Test-Path $agentsSrc) -or -not (Test-Path $skillsSrc)) {
    throw "Could not find 'agents' and 'skills' folders next to the repo root ($repoRoot)."
}

if ($Interactive -and $Defaults) { throw "-Interactive and -Defaults cannot be combined." }
$ask = [bool]$Interactive -or (-not $Defaults -and (Test-SwarmDevInteractive))
if (-not $Target) { $Target = if ($ask) { @(Select-SwarmDevTargets) } else { @("copilot") } }

$targets = @(Resolve-SwarmDevTargets $Target)
if (($Destination -or $SkillsDestination) -and $targets.Count -gt 1) {
    throw "-Destination and -SkillsDestination require exactly one -Target."
}

$map  = Read-SwarmDevTargetMap (Join-Path $PSScriptRoot "targets.psv")
$utf8 = New-Object System.Text.UTF8Encoding($false)

$catalog = @()
if ($ask) { $catalog = Read-SwarmDevModelCatalog (Join-Path $PSScriptRoot "models.psv") }

$agentInfo = @()
foreach ($file in Get-ChildItem $agentsSrc -Filter "*.agent.md" -File) {
    $agentInfo += [pscustomobject]@{ File = $file; Parts = (Get-SwarmDevAgentParts $file.FullName) }
}
$agentNames = @($agentInfo | ForEach-Object { $_.Parts.Name })

foreach ($t in $targets) {
    $paths      = Get-SwarmDevTargetPaths -Target $t -Destination $Destination -SkillsDestination $SkillsDestination
    $agentsDest = $paths.Agents
    $skillsDest = $paths.Skills

    Write-Step "Installing SwarmDev for '$t'"
    Write-Host "  agents -> $agentsDest"
    Write-Host "  skills -> $skillsDest"
    if ($DryRun) { Write-Host "(dry run - no files will be written)" -ForegroundColor Yellow }

    $selection = @{}
    if ($ask) {
        $modelDefaults = @{}
        if ($t -eq "copilot") {
            foreach ($info in $agentInfo) { $modelDefaults[$info.Parts.Name] = $info.Parts.Model }
        }
        $selection = Select-SwarmDevModels -Target $t -Map $map -Catalog $catalog -AgentNames $agentNames -Defaults $modelDefaults
    }

    foreach ($dir in @($agentsDest, $skillsDest)) {
        if (-not (Test-Path $dir)) {
            if ($DryRun) { Write-Host "  would create $dir" }
            else { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        }
    }

    # Agents
    Write-Step "Agents"
    foreach ($info in $agentInfo) {
        $srcFile = $info.File
        $parts   = $info.Parts
        $row     = $map | Where-Object { $_.Agent -eq $parts.Name } | Select-Object -First 1
        if (-not $row -and $t -ne "copilot") {
            Write-Host "  skip ($($parts.Name) has no row in targets.psv) $($srcFile.Name)" -ForegroundColor Yellow
            continue
        }

        $pick = $selection[$parts.Name]
        $modelOverride  = if ($pick) { $pick.Model } else { "" }
        $effortOverride = if ($pick) { $pick.Extra } else { "" }

        switch ($t) {
            "copilot" {
                $content = [System.IO.File]::ReadAllText($srcFile.FullName)
                if ($modelOverride) { $content = Set-SwarmDevCopilotModel -Content $content -Model $modelOverride }
            }
            "claude" {
                $platform = Get-SwarmDevPlatformParts -Path $srcFile.FullName -Target $t
                $content = ConvertTo-SwarmDevClaudeAgent -Parts $platform -Row $row -Map $map -ModelOverride $modelOverride -EffortOverride $effortOverride
            }
            "codex" {
                $platform = Get-SwarmDevPlatformParts -Path $srcFile.FullName -Target $t
                $content = ConvertTo-SwarmDevCodexAgent -Parts $platform -Row $row -Map $map -ModelOverride $modelOverride -EffortOverride $effortOverride
            }
        }

        $fileName = Get-SwarmDevAgentFileName -Target $t -Parts $parts -Row $row -SourceFileName $srcFile.Name
        $outPath  = Join-Path $agentsDest $fileName
        if ($NoClobber -and (Test-Path $outPath)) { Write-Host "  skip (exists) $fileName"; continue }
        if ($DryRun) { Write-Host "  would write $fileName" }
        else { [System.IO.File]::WriteAllText($outPath, $content, $utf8); Write-Host "  installed $fileName" }
    }

    # Skills
    Write-Step "Skills"
    Get-ChildItem $skillsSrc -Directory | ForEach-Object {
        $outPath = Join-Path $skillsDest $_.Name
        if ($NoClobber -and (Test-Path $outPath)) { Write-Host "  skip (exists) $($_.Name)/"; return }
        if ($DryRun) { Write-Host "  would copy skill $($_.Name)/" }
        else {
            if (Test-Path $outPath) { Remove-Item $outPath -Recurse -Force }
            Copy-Item $_.FullName -Destination $outPath -Recurse -Force
            Write-Host "  installed $($_.Name)/"
        }
    }

    if ($t -eq "claude") {
        $outPath = Join-Path (Join-Path $skillsDest "swarmdev") "SKILL.md"
        if ($NoClobber -and (Test-Path $outPath)) { Write-Host "  skip (exists) swarmdev/" }
        elseif ($DryRun) { Write-Host "  would write skill swarmdev/" }
        else {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outPath) | Out-Null
            $platform = Get-SwarmDevPlatformParts -Path (Join-Path $agentsSrc "orchestrator.agent.md") -Target $t
            [System.IO.File]::WriteAllText($outPath, (ConvertTo-SwarmDevClaudeSkill $platform), $utf8)
            Write-Host "  installed swarmdev/ (the /swarmdev command)"
        }
    }

    # Hooks (Copilot only). The read-deduplication hook is a Rust binary built from source.
    if ($t -eq "copilot" -and (Test-Path $hooksSrc)) {
        Write-Step "Hooks"
        $hooksDest = Join-Path $paths.Agents "..\hooks" | ForEach-Object { [System.IO.Path]::GetFullPath($_) }

        $binary = $null
        if ($DryRun) { Write-Host "  would build scan-ledger with cargo and install hooks -> $hooksDest" }
        else {
            $binary = Build-SwarmDevHook $hooksSrc
            if (-not $binary) {
                Write-Host "  skip hooks (cargo not found or the build failed)." -ForegroundColor Yellow
                Write-Host "  install Rust from https://rustup.rs and re-run to enable read deduplication." -ForegroundColor Yellow
            }
        }

        if ($binary) {
            if (-not (Test-Path $hooksDest)) { New-Item -ItemType Directory -Force -Path $hooksDest | Out-Null }

            $binaryDest = Join-Path $hooksDest (Split-Path $binary -Leaf)
            Copy-Item $binary -Destination $binaryDest -Force
            Write-Host "  installed $(Split-Path $binary -Leaf)"

            # The PowerShell hook this binary replaces.
            $legacy = Join-Path $hooksDest "scan-ledger.ps1"
            if (Test-Path $legacy) { Remove-Item $legacy -Force; Write-Host "  removed legacy scan-ledger.ps1" }

            $configDest = Join-Path $hooksDest "hooks.json"
            $existing   = if (Test-Path $configDest) { [System.IO.File]::ReadAllText($configDest) } else { "" }

            if ($existing -and $existing -notmatch "SwarmDev") {
                Write-Host "  skip hooks.json (already exists and was not written by SwarmDev)" -ForegroundColor Yellow
                Write-Host "  merge $hooksSrc\hooks.json into it by hand to enable read deduplication." -ForegroundColor Yellow
            }
            elseif ($NoClobber -and $existing) {
                Write-Host "  skip (exists) hooks.json"
            }
            else {
                # Bake in the absolute binary path so the command needs no shell expansion.
                $config = [System.IO.File]::ReadAllText((Join-Path $hooksSrc "hooks.json"))
                $config = $config.Replace('${HOME}/.copilot/hooks/scan-ledger', ($binaryDest -replace '\\', '/'))
                [System.IO.File]::WriteAllText($configDest, $config, $utf8)
                Write-Host "  installed hooks.json"
            }
        }
    }

    Write-Host (Get-SwarmDevReloadHint $t) -ForegroundColor Green
}

Write-Step "Done."
