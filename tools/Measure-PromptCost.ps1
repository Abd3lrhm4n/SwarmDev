<#
.SYNOPSIS
    Reports the fixed prompt cost of every agent and skill, and fails when one
    exceeds its budget.

.DESCRIPTION
    An agent's .agent.md is its system prompt. It is sent on every invocation and
    resent on every turn that agent takes, so its size is multiplied by turns and
    by invocations before any work happens. This measures that fixed cost without
    spending a token, using the budgets in tools/prompt-budgets.psd1.

    The projected column shows what the prompt alone costs over a typical run:
    tokens x TurnsPerInvocation x Invocations.

.PARAMETER FailOnOver
    Exit non-zero if any file exceeds its budget. Intended for the test suite.

.PARAMETER TurnsPerInvocation
    Turns to assume when projecting. Default 8, near the measured average.

.PARAMETER Invocations
    Invocations to assume when projecting. Default 3, i.e. a three-slice run.

.EXAMPLE
    ./tools/Measure-PromptCost.ps1

.EXAMPLE
    ./tools/Measure-PromptCost.ps1 -FailOnOver
#>
[CmdletBinding()]
param(
    [switch]$FailOnOver,
    [int]$TurnsPerInvocation = 8,
    [int]$Invocations = 3,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

$repoRoot   = Split-Path -Parent $PSScriptRoot
$budgetFile = Join-Path $PSScriptRoot 'prompt-budgets.psd1'
if (-not (Test-Path $budgetFile)) { throw "Missing budget file: $budgetFile" }
$budgets = Import-PowerShellDataFile -Path $budgetFile

function Measure-PromptFile {
    param([System.IO.FileInfo]$File, [string]$Kind, [int]$Budget)

    $text   = [System.IO.File]::ReadAllText($File.FullName)
    $tokens = [int][math]::Round($text.Length / $budgets.CharsPerToken)

    [pscustomobject]@{
        Kind      = $Kind
        Name      = if ($Kind -eq 'skill') { $File.Directory.Name } else { $File.BaseName -replace '\.agent$', '' }
        Tokens    = $tokens
        Budget    = $Budget
        Headroom  = $Budget - $tokens
        Projected = $tokens * $TurnsPerInvocation * $Invocations
        Over      = $tokens -gt $Budget
        Path      = [IO.Path]::GetRelativePath($repoRoot, $File.FullName)
    }
}

$results = @()

foreach ($file in Get-ChildItem (Join-Path $repoRoot 'agents') -Filter '*.agent.md' -File) {
    $name   = $file.BaseName -replace '\.agent$', ''
    $budget = if ($budgets.Agents.ContainsKey($name)) { $budgets.Agents[$name] } else { $budgets.DefaultAgent }
    $results += Measure-PromptFile -File $file -Kind 'agent' -Budget $budget
}

# Prompts written for one platform, reported as e.g. claude/planner.
foreach ($file in Get-ChildItem (Join-Path $repoRoot 'platforms') -Filter '*.md' -File -Recurse) {
    $result = Measure-PromptFile -File $file -Kind 'native' -Budget $budgets.DefaultNative
    $result.Name = "$($file.Directory.Name)/$($result.Name)"
    $results += $result
}

foreach ($file in Get-ChildItem (Join-Path $repoRoot 'skills') -Filter 'SKILL.md' -File -Recurse) {
    $results += Measure-PromptFile -File $file -Kind 'skill' -Budget $budgets.DefaultSkill
}

$results = $results | Sort-Object Kind, @{ Expression = 'Tokens'; Descending = $true }

if ($Json) {
    $results | ConvertTo-Json -Depth 4
}
else {
    $results | Format-Table Kind, Name, Tokens, Budget, Headroom, Projected, Over -AutoSize | Out-String -Width 160 | Write-Host

    $agentTotal = ($results | Where-Object Kind -eq 'agent' | Measure-Object Tokens -Sum).Sum
    Write-Host ("Agent prompts total {0:N0} tokens. A 3-slice run pays the implementer alone ~{1:N0}." -f
        $agentTotal,
        (($results | Where-Object Name -eq 'implementer').Projected))
}

$over = @($results | Where-Object Over)
if ($over) {
    Write-Host ''
    Write-Host "Over budget:" -ForegroundColor Red
    $over | ForEach-Object { Write-Host ("  {0} {1} - {2} tokens, budget {3}" -f $_.Kind, $_.Name, $_.Tokens, $_.Budget) -ForegroundColor Red }
    if ($FailOnOver) { exit 1 }
}

exit 0
