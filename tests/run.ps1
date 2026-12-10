<#
.SYNOPSIS
    Runs the SwarmDev test suite.

.DESCRIPTION
    Deterministic checks only - no model is invoked and no tokens are spent:

      ScanLedger   behaviour of the read-deduplication hook
      Manifests    agent and skill frontmatter, cross references, cost rules
      Install      install and uninstall round-trips into a temp directory

    Agent behaviour itself cannot be unit tested. Measure that after the fact with
    tools/Measure-Session.ps1, which scores a real session against a budget in
    tests/scenarios/budgets.json.

.PARAMETER Name
    Run only suites whose file name matches this wildcard, e.g. -Name ScanLedger.

.PARAMETER CI
    Exit non-zero on failure and emit NUnit results to tests/results.xml.

.EXAMPLE
    ./tests/run.ps1

.EXAMPLE
    ./tests/run.ps1 -Name Manifests -Detailed
#>
[CmdletBinding()]
param(
    [string]$Name = '*',
    [switch]$Detailed,
    [switch]$CI
)

$ErrorActionPreference = 'Stop'

$pester = Get-Module -ListAvailable Pester |
    Where-Object Version -ge ([version]'5.5.0') |
    Sort-Object Version -Descending |
    Select-Object -First 1

if (-not $pester) {
    Write-Error "Pester 5.5+ is required. Install it with: Install-Module Pester -Scope CurrentUser -Force -SkipPublisherCheck"
    exit 2
}
Import-Module $pester.Path -Force

$files = @(Get-ChildItem $PSScriptRoot -Filter "$Name.Tests.ps1" -File)
if (-not $files) {
    Write-Error "No test files matching '$Name' in $PSScriptRoot."
    exit 2
}

$config = New-PesterConfiguration
$config.Run.Path       = $files.FullName
$config.Run.PassThru   = $true
$config.Output.Verbosity = if ($Detailed) { 'Detailed' } else { 'Normal' }

if ($CI) {
    $config.TestResult.Enabled      = $true
    $config.TestResult.OutputPath   = Join-Path $PSScriptRoot 'results.xml'
    $config.TestResult.OutputFormat = 'NUnit2.5'
}

$result = Invoke-Pester -Configuration $config

Write-Host ''
Write-Host ("{0} passed, {1} failed, {2} skipped in {3:N1}s" -f
    $result.PassedCount, $result.FailedCount, $result.SkippedCount, $result.Duration.TotalSeconds) `
    -ForegroundColor $(if ($result.FailedCount) { 'Red' } else { 'Green' })

if ($result.FailedCount -gt 0) {
    Write-Host ''
    $result.Failed | ForEach-Object { Write-Host "  $($_.ExpandedPath)" -ForegroundColor Red }
    exit 1
}

exit 0
