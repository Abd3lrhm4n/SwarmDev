# Shared helpers for the SwarmDev install/uninstall scripts.
# Dot-source this file: . (Join-Path $PSScriptRoot "lib.ps1")

function Resolve-SwarmDevTargets([string[]]$Target) {
    if ($Target -contains "all") { return @("copilot", "claude", "codex") }
    return @($Target | Select-Object -Unique)
}

function Get-SwarmDevTargetPaths {
    param(
        [Parameter(Mandatory)][string]$Target,
        [string]$Destination,
        [string]$SkillsDestination
    )

    switch ($Target) {
        "copilot" { $root = Join-Path $HOME ".copilot"; $skills = $null }
        "claude"  { $root = Join-Path $HOME ".claude";  $skills = $null }
        # Codex reads agents from ~/.codex/agents but skills from ~/.agents/skills.
        "codex"   { $root = Join-Path $HOME ".codex";   $skills = Join-Path (Join-Path $HOME ".agents") "skills" }
        default   { throw "Unknown target '$Target'." }
    }

    # An explicit -Destination owns both agents and skills, including for codex.
    if ($Destination) { $root = $Destination; $skills = $null }
    if (-not $skills) { $skills = Join-Path $root "skills" }
    if ($SkillsDestination) { $skills = $SkillsDestination }

    return [pscustomobject]@{
        Agents = Join-Path $root "agents"
        Skills = $skills
    }
}

function Get-SwarmDevReloadHint([string]$Target) {
    switch ($Target) {
        "copilot" { return "Reload the VS Code window so Copilot picks up the new agents and skills." }
        "claude"  { return "Restart Claude Code if ~/.claude/agents did not exist before this session." }
        "codex"   { return "Restart Codex so it picks up the new custom agents and skills." }
        default   { return "" }
    }
}

function Read-SwarmDevTargetMap([string]$Path) {
    if (-not (Test-Path $Path)) { throw "Missing platform mapping file: $Path" }
    $rows = @()
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith("#")) { continue }
        $c = $trimmed -split "\|"
        if ($c.Count -lt 9) { throw "Malformed row in ${Path}: $line" }
        $rows += [pscustomobject]@{
            Agent        = $c[0].Trim()
            Tier         = $c[1].Trim()
            ClaudeName   = $c[2].Trim()
            ClaudeModel  = $c[3].Trim()
            ClaudeTools  = $c[4].Trim()
            CodexName    = $c[5].Trim()
            CodexModel   = $c[6].Trim()
            CodexEffort  = $c[7].Trim()
            CodexSandbox = $c[8].Trim()
        }
    }
    return $rows
}

# Reads install/models.psv: the per-platform models offered by the picker.
function Read-SwarmDevModelCatalog([string]$Path) {
    if (-not (Test-Path $Path)) { throw "Missing model catalog file: $Path" }
    $rows = @()
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith("#")) { continue }
        $c = $trimmed -split "\|"
        if ($c.Count -lt 5) { throw "Malformed row in ${Path}: $line" }
        $rows += [pscustomobject]@{
            Target      = $c[0].Trim()
            Tier        = $c[1].Trim()
            Model       = $c[2].Trim()
            Extra       = $c[3].Trim()
            Description = $c[4].Trim()
        }
    }
    return $rows
}

function Get-SwarmDevTierGuidance([string]$Tier) {
    switch ($Tier) {
        "low"    { return "mechanical, high-volume work - favour speed and cost" }
        "medium" { return "balanced implementation and documentation work" }
        "high"   { return "deep reasoning for planning, design and review" }
        default  { return "no strong preference" }
    }
}

function Remove-SwarmDevYamlQuotes([string]$Value) {
    $v = $Value.Trim()
    if ($v.Length -ge 2) {
        $first = $v[0]; $last = $v[$v.Length - 1]
        if (($first -eq "'" -and $last -eq "'") -or ($first -eq '"' -and $last -eq '"')) {
            $v = $v.Substring(1, $v.Length - 2)
        }
    }
    return $v
}

# Splits an *.agent.md file into its frontmatter values and markdown body.
function Get-SwarmDevAgentParts([string]$Path) {
    $lines = [System.IO.File]::ReadAllLines($Path)
    if ($lines.Count -eq 0 -or $lines[0].Trim() -ne "---") {
        throw "$Path does not start with YAML frontmatter."
    }

    $end = -1
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -eq "---") { $end = $i; break }
    }
    if ($end -lt 0) { throw "$Path has no closing '---' for its frontmatter." }

    $name = ""
    $descriptionRaw = ""
    $modelRaw = ""
    for ($i = 1; $i -lt $end; $i++) {
        $line = $lines[$i]
        if (-not $name -and $line -match "^name:\s*(.+)$") {
            $name = Remove-SwarmDevYamlQuotes $Matches[1]
        }
        elseif (-not $descriptionRaw -and $line -match "^description:\s*(.+)$") {
            $descriptionRaw = $Matches[1].Trim()
        }
        elseif (-not $modelRaw -and $line -match "^model:\s*(.+)$") {
            $modelRaw = $Matches[1].Trim()
        }
    }
    if (-not $name) { throw "$Path has no 'name' in its frontmatter." }

    $body = ""
    if ($end + 1 -lt $lines.Count) {
        $body = ($lines[($end + 1)..($lines.Count - 1)] -join "`n").Trim()
    }

    return [pscustomobject]@{
        Name           = $name
        DescriptionRaw = $descriptionRaw
        Description    = Remove-SwarmDevYamlQuotes $descriptionRaw
        Model          = Get-SwarmDevPrimaryModel $modelRaw
        Body           = $body
    }
}

# Copilot allows `model: X` or `model: ['X', 'Y']`; the picker works on one value.
function Get-SwarmDevPrimaryModel([string]$Raw) {
    $v = $Raw.Trim()
    if (-not $v) { return "" }
    if ($v.StartsWith("[")) {
        $v = $v.TrimStart("[")
        $v = $v.TrimEnd("]")
        $v = ($v -split ",")[0]
    }
    return Remove-SwarmDevYamlQuotes $v
}

# Rewrites cross-agent references in a prompt body to the target platform's names.
function Convert-SwarmDevAgentNames {
    param([string]$Text, [object[]]$Map, [string]$Field)
    foreach ($row in $Map) {
        $to = $row.$Field
        # -cne: PowerShell's default -ne is case-insensitive, so "Averroes" would
        # compare equal to "averroes" and the rename would be skipped.
        if ($row.Agent -cne $to) { $Text = $Text.Replace($row.Agent, $to) }
    }
    return $Text
}

function ConvertTo-SwarmDevClaudeAgent {
    param([object]$Parts, [object]$Row, [object[]]$Map, [string]$ModelOverride)
    $body = Convert-SwarmDevAgentNames -Text $Parts.Body -Map $Map -Field "ClaudeName"
    $desc = if ($Parts.DescriptionRaw) { $Parts.DescriptionRaw } else { "'SwarmDev agent'" }
    $desc = Convert-SwarmDevAgentNames -Text $desc -Map $Map -Field "ClaudeName"
    $model = if ($ModelOverride) { $ModelOverride } else { $Row.ClaudeModel }
    $out = @"
---
name: $($Row.ClaudeName)
description: $desc
tools: $($Row.ClaudeTools)
model: $model
---

$body
"@
    return $out.Replace("`r`n", "`n").TrimEnd("`n") + "`n"
}

function ConvertTo-SwarmDevCodexAgent {
    param([object]$Parts, [object]$Row, [object[]]$Map, [string]$ModelOverride, [string]$EffortOverride)
    $body = Convert-SwarmDevAgentNames -Text $Parts.Body -Map $Map -Field "CodexName"
    if ($body.Contains("'''")) {
        throw "The body of agent '$($Parts.Name)' contains ''' which cannot be embedded in a TOML literal string."
    }
    $desc = Convert-SwarmDevAgentNames -Text $Parts.Description -Map $Map -Field "CodexName"
    $desc = $desc.Replace("\", "\\").Replace('"', '\"')
    $model  = if ($ModelOverride) { $ModelOverride } else { $Row.CodexModel }
    $effort = if ($EffortOverride) { $EffortOverride } else { $Row.CodexEffort }
    $out = @"
name = "$($Row.CodexName)"
description = "$desc"
model = "$model"
model_reasoning_effort = "$effort"
sandbox_mode = "$($Row.CodexSandbox)"
developer_instructions = '''
$body
'''
"@
    return $out.Replace("`r`n", "`n").TrimEnd("`n") + "`n"
}

# Rewrites the `model:` line of a Copilot *.agent.md file in place.
function Set-SwarmDevCopilotModel {
    param([string]$Content, [string]$Model)
    $lines = $Content -split "\r?\n"
    if ($lines.Count -eq 0 -or $lines[0].Trim() -ne "---") {
        throw "Agent content does not start with YAML frontmatter."
    }

    $out  = New-Object System.Collections.Generic.List[string]
    $out.Add($lines[0])
    $done = $false
    $i    = 1
    for (; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -eq "---") {
            if (-not $done) { $out.Add("model: $Model"); $done = $true }
            break
        }
        if (-not $done -and $lines[$i] -match "^model:") {
            $out.Add("model: $Model"); $done = $true; continue
        }
        $out.Add($lines[$i])
    }
    if ($i -ge $lines.Count) { throw "Agent content has no closing '---' for its frontmatter." }
    for (; $i -lt $lines.Count; $i++) { $out.Add($lines[$i]) }

    return ($out -join "`n").TrimEnd("`n") + "`n"
}

# Prompts once per agent for the model to use on a target.
# Returns a hashtable: agent name -> @{ Model; Extra }.
function Select-SwarmDevModels {
    param(
        [Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][object[]]$Map,
        [Parameter(Mandatory)][object[]]$Catalog,
        [string[]]$AgentNames,
        [hashtable]$Defaults = @{}
    )

    $choices = @($Catalog | Where-Object { $_.Target -eq $Target })
    if ($choices.Count -eq 0) { throw "models.psv lists no models for target '$Target'." }

    Write-Host ""
    Write-Host "==> Model selection for '$Target'" -ForegroundColor Cyan
    Write-Host "  Tier guide: low = fastest and cheapest, medium = balanced, high = deepest reasoning."
    Write-Host "  Press Enter to keep the recommended default shown in brackets."

    $selection = @{}
    foreach ($row in $Map) {
        if ($AgentNames -and ($AgentNames -notcontains $row.Agent)) { continue }

        $current = if ($Defaults.ContainsKey($row.Agent)) { $Defaults[$row.Agent] }
                   else {
                       switch ($Target) {
                           "claude" { $row.ClaudeModel }
                           "codex"  { $row.CodexModel }
                           default  { "" }
                       }
                   }

        $defaultIdx = 0
        for ($i = 0; $i -lt $choices.Count; $i++) {
            if ($choices[$i].Model -ne $current) { continue }
            if ($Target -eq "codex" -and $row.CodexEffort -and $choices[$i].Extra -ne $row.CodexEffort) { continue }
            $defaultIdx = $i + 1
            break
        }
        if ($defaultIdx -eq 0) {
            for ($i = 0; $i -lt $choices.Count; $i++) {
                if ($choices[$i].Tier -eq $row.Tier) { $defaultIdx = $i + 1; break }
            }
        }
        if ($defaultIdx -eq 0) { $defaultIdx = 1 }

        Write-Host ""
        Write-Host "  $($row.Agent) - recommended tier: $($row.Tier) ($(Get-SwarmDevTierGuidance $row.Tier))"
        for ($i = 0; $i -lt $choices.Count; $i++) {
            $c    = $choices[$i]
            $mark = if (($i + 1) -eq $defaultIdx) { " (default)" } else { "" }
            Write-Host ("    {0}) [{1}] {2} - {3}{4}" -f ($i + 1), $c.Tier.PadRight(6), $c.Model, $c.Description, $mark)
        }

        while ($true) {
            $answer = (Read-Host "  Model for $($row.Agent) [$defaultIdx]").Trim()
            if (-not $answer) { $answer = "$defaultIdx" }
            $n = 0
            if ([int]::TryParse($answer, [ref]$n) -and $n -ge 1 -and $n -le $choices.Count) {
                $pick = $choices[$n - 1]
                $selection[$row.Agent] = [pscustomobject]@{ Model = $pick.Model; Extra = $pick.Extra }
                break
            }
            Write-Host "  Enter a number between 1 and $($choices.Count)." -ForegroundColor Yellow
        }
    }

    return $selection
}

function Get-SwarmDevHookBinaryName {
    if ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) { return "scan-ledger.exe" }
    return "scan-ledger"
}

# rustup installs to ~/.cargo/bin, which is not on PATH until a new shell starts.
function Get-SwarmDevCargo {
    $cmd = Get-Command cargo -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $exe = if ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) { "cargo.exe" } else { "cargo" }
    $fallback = Join-Path (Join-Path (Join-Path $HOME ".cargo") "bin") $exe
    if (Test-Path $fallback) { return $fallback }
    return $null
}

# Builds hooks/scan-ledger in release mode and returns the binary path, or $null
# when cargo is unavailable or the build fails (the failure is printed).
function Build-SwarmDevHook([string]$HooksSrc) {
    $crate    = Join-Path $HooksSrc "scan-ledger"
    $manifest = Join-Path $crate "Cargo.toml"
    if (-not (Test-Path $manifest)) { return $null }

    $cargo = Get-SwarmDevCargo
    if (-not $cargo) { return $null }

    # Cargo reports progress on stderr; under 'Stop' Windows PowerShell would throw on it.
    $ErrorActionPreference = "Continue"
    $targetDir = Join-Path $crate "target"
    $output = & $cargo build --release --quiet --manifest-path $manifest --target-dir $targetDir 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  cargo build failed:" -ForegroundColor Yellow
        $output | ForEach-Object { Write-Host "    $_" -ForegroundColor Yellow }
        return $null
    }

    $binary = Join-Path (Join-Path $targetDir "release") (Get-SwarmDevHookBinaryName)
    if (Test-Path $binary) { return $binary }
    return $null
}

# File name an agent is installed under for a given target.
function Get-SwarmDevAgentFileName {
    param([string]$Target, [object]$Parts, [object]$Row, [string]$SourceFileName)
    switch ($Target) {
        "copilot" { return $SourceFileName }
        "claude"  { return "$($Row.ClaudeName).md" }
        "codex"   { return "$($Row.CodexName).toml" }
        default   { throw "Unknown target '$Target'." }
    }
}
