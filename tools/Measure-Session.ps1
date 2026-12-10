<#
.SYNOPSIS
    Measures the cost and latency of a Copilot Chat session from its debug logs.

.DESCRIPTION
    Reads the JSONL debug logs Copilot Chat writes per session and reports where
    the time and the tokens actually went: per-agent token and tool-call totals,
    the delegation timeline, hook overhead, and terminal commands that stalled.

    This is the scoring half of the cost harness. Agent behaviour cannot be unit
    tested, but it can be measured after the fact and compared against a budget,
    which is what -BudgetFile does.

    Logs live under the editor's user storage, not the workspace:
        %APPDATA%/Code/User/workspaceStorage/<ws>/GitHub.copilot-chat/debug-logs/<sessionId>/

.PARAMETER Latest
    Analyse the most recently written session. This is the default.

.PARAMETER SessionId
    Analyse a specific session id, or any unique prefix of one.

.PARAMETER LogPath
    Analyse an explicit session log directory.

.PARAMETER BudgetFile
    A JSON file of named budgets. With -BudgetId, the measured session is checked
    against that budget and the script exits non-zero when any limit is exceeded.

.PARAMETER StallSeconds
    Terminal commands longer than this are examined for stalls. Default 120.

.EXAMPLE
    ./tools/Measure-Session.ps1

.EXAMPLE
    ./tools/Measure-Session.ps1 -SessionId 866fb2e7

.EXAMPLE
    ./tools/Measure-Session.ps1 -BudgetFile tests/scenarios/budgets.json -BudgetId add-tests-one-file
#>
[CmdletBinding(DefaultParameterSetName = 'Latest')]
param(
    [Parameter(ParameterSetName = 'Latest')]
    [switch]$Latest,

    [Parameter(ParameterSetName = 'Id', Mandatory, Position = 0)]
    [string]$SessionId,

    [Parameter(ParameterSetName = 'Path', Mandatory)]
    [string]$LogPath,

    [string]$BudgetFile,
    [string]$BudgetId,
    [int]$StallSeconds = 120,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

# UI-only child logs; they describe the chat surface, not the work.
$script:NoiseLogs = '^(title|categorization|summarize)-'

function Get-DebugLogRoot {
    $candidates = @()
    if ($env:APPDATA) { $candidates += Join-Path $env:APPDATA 'Code/User/workspaceStorage' }
    if ($IsMacOS)   { $candidates += Join-Path $HOME 'Library/Application Support/Code/User/workspaceStorage' }
    if ($IsLinux)   { $candidates += Join-Path $HOME '.config/Code/User/workspaceStorage' }

    $roots = foreach ($c in $candidates) {
        if (Test-Path $c) {
            Get-ChildItem $c -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName 'GitHub.copilot-chat/debug-logs' } |
                Where-Object { Test-Path $_ }
        }
    }
    if (-not $roots) { throw "No Copilot Chat debug logs found. Enable chat debug logging and run a session first." }
    $roots
}

function Resolve-SessionDirectory {
    if ($LogPath) {
        if (-not (Test-Path $LogPath)) { throw "No such log directory: $LogPath" }
        return (Get-Item $LogPath)
    }

    $sessions = Get-DebugLogRoot | ForEach-Object { Get-ChildItem $_ -Directory -ErrorAction SilentlyContinue }
    if (-not $sessions) { throw "No sessions found under the debug-logs directories." }

    if ($SessionId) {
        $match = @($sessions | Where-Object { $_.Name -like "$SessionId*" })
        if ($match.Count -eq 0) { throw "No session matching '$SessionId'." }
        if ($match.Count -gt 1) { throw "'$SessionId' matches $($match.Count) sessions: $($match.Name -join ', ')" }
        return $match[0]
    }

    $sessions |
        Sort-Object { (Get-ChildItem $_.FullName -Filter 'main.jsonl' | Select-Object -First 1).LastWriteTime } -Descending |
        Select-Object -First 1
}

function Read-SessionEvents {
    param([string]$Directory)

    $files = Get-ChildItem $Directory -Filter '*.jsonl' -File | Where-Object { $_.Name -notmatch $script:NoiseLogs }
    if (-not $files) { throw "No usable .jsonl logs in $Directory." }

    foreach ($file in $files) {
        # Streamed: a long session's logs can run to tens of megabytes.
        foreach ($line in [System.IO.File]::ReadLines($file.FullName)) {
            if (-not $line) { continue }
            try { $e = $line | ConvertFrom-Json } catch { continue }
            Add-Member -InputObject $e -NotePropertyName '_log'   -NotePropertyValue $file.Name -Force
            Add-Member -InputObject $e -NotePropertyName '_agent' -NotePropertyValue (Get-AgentName $file.Name) -Force
            $e
        }
    }
}

function Get-AgentName([string]$LogName) {
    if ($LogName -eq 'main.jsonl') { return '(top level)' }
    if ($LogName -match '^runSubagent-(.+)-[^-]+\.jsonl$') { return $Matches[1] }
    if ($LogName -match '^searchSubagent-') { return 'searchSubagent' }
    return [IO.Path]::GetFileNameWithoutExtension($LogName)
}

function Measure-Agents([object[]]$Events) {
    $Events | Group-Object _log | ForEach-Object {
        $g    = $_.Group
        $llm  = @($g | Where-Object type -eq 'llm_request')
        $tool = @($g | Where-Object type -eq 'tool_call')

        [pscustomobject]@{
            Agent   = $g[0]._agent
            Turns   = @($g | Where-Object type -eq 'turn_start').Count
            LLM     = $llm.Count
            InTok   = [long](($llm.attrs.inputTokens  | Measure-Object -Sum).Sum)
            OutTok  = [long](($llm.attrs.outputTokens | Measure-Object -Sum).Sum)
            Tools   = $tool.Count
            ToolSec = [math]::Round((($tool.dur | Measure-Object -Sum).Sum) / 1000, 1)
            Err     = @($g | Where-Object { $_.status -eq 'error' }).Count
        }
    }
}

# A session can be resumed days later, so the span from first to last event says
# nothing about how long the work took. Time is measured per user request, and
# bounded by work events only - discovery and session_start fire on resume, long
# after the previous request finished.
function Measure-Requests([object[]]$Events) {
    $work = 'llm_request', 'tool_call', 'agent_response', 'hook', 'turn_end', 'subagent'
    $requests = @($Events | Where-Object type -eq 'user_message' | Sort-Object ts)
    if (-not $requests) { return @() }

    for ($i = 0; $i -lt $requests.Count; $i++) {
        $from = $requests[$i].ts
        $to   = if ($i + 1 -lt $requests.Count) { $requests[$i + 1].ts } else { [long]::MaxValue }
        $span = @($Events | Where-Object { $_.ts -ge $from -and $_.ts -lt $to -and $_.type -in $work })
        $end  = if ($span) { ($span | ForEach-Object { $_.ts + ($_.dur ?? 0) } | Measure-Object -Maximum).Maximum } else { $from }
        $llm  = @($span | Where-Object type -eq 'llm_request')

        [pscustomobject]@{
            Index   = $i + 1
            Minutes = [math]::Round(($end - $from) / 60000, 1)
            InTok   = [long](($llm.attrs.inputTokens | Measure-Object -Sum).Sum)
            Prompt  = $(
                $text = ($requests[$i].attrs.content -replace '\s+', ' ').Trim()
                if ($text.Length -gt 48) { $text.Substring(0, 45) + '...' } else { $text }
            )
        }
    }
}

# A command whose identical twin ran far faster in the same session did not get
# slower - the terminal tool failed to notice it had finished.
function Find-StalledCommands([object[]]$Events) {
    $terminal = @($Events | Where-Object { $_.type -eq 'tool_call' -and $_.name -eq 'run_in_terminal' })
    if (-not $terminal) { return @() }

    $byCommand = $terminal | Group-Object { (($_.attrs.args | ConvertFrom-Json -ErrorAction SilentlyContinue).command) }

    foreach ($group in $byCommand) {
        $slowest = ($group.Group | Sort-Object dur -Descending)[0]
        if ($slowest.dur -lt ($StallSeconds * 1000)) { continue }

        $fastest = ($group.Group | Sort-Object dur)[0]
        $ratio   = if ($fastest.dur -gt 0) { [math]::Round($slowest.dur / $fastest.dur, 1) } else { $null }

        [pscustomobject]@{
            Command     = if ($group.Name.Length -gt 34) { $group.Name.Substring(0, 31) + '...' } else { $group.Name }
            Agent       = $slowest._agent
            Runs        = $group.Count
            SlowSec     = [math]::Round($slowest.dur / 1000, 1)
            FastSec     = [math]::Round($fastest.dur / 1000, 1)
            Ratio       = $ratio
            LikelyStall = ($group.Count -gt 1 -and $ratio -ge 5)
        }
    }
}

# ------------------------------------------------------------------- measure
$dir    = Resolve-SessionDirectory
$events = @(Read-SessionEvents -Directory $dir.FullName)
if (-not $events) { throw "No events parsed from $($dir.FullName)." }

$start = ($events.ts | Measure-Object -Minimum).Minimum
$end   = ($events | ForEach-Object { $_.ts + ($_.dur ?? 0) } | Measure-Object -Maximum).Maximum

$llm       = @($events | Where-Object type -eq 'llm_request')
$toolCalls = @($events | Where-Object type -eq 'tool_call')
$hooks     = @($events | Where-Object type -eq 'hook')
$subagents = @($toolCalls | Where-Object name -eq 'runSubagent')
$requests  = @(Measure-Requests -Events $events)

$report = [pscustomobject]@{
    SessionId      = $dir.Name
    LogPath        = $dir.FullName
    StartedUtc     = [DateTimeOffset]::FromUnixTimeMilliseconds($start).UtcDateTime
    SpanMinutes    = [math]::Round(($end - $start) / 60000, 1)
    ActiveMinutes  = [math]::Round((($requests.Minutes | Measure-Object -Sum).Sum), 1)
    LongestRequest = [math]::Round((($requests.Minutes | Measure-Object -Maximum).Maximum), 1)
    UserMessages   = $requests.Count
    LlmRequests    = $llm.Count
    InputTokens    = [long](($llm.attrs.inputTokens  | Measure-Object -Sum).Sum)
    OutputTokens   = [long](($llm.attrs.outputTokens | Measure-Object -Sum).Sum)
    ToolCalls      = $toolCalls.Count
    Subagents      = $subagents.Count
    HookRuns       = $hooks.Count
    HookSeconds    = [math]::Round((($hooks.dur | Measure-Object -Sum).Sum) / 1000, 1)
    Errors         = @($events | Where-Object { $_.status -eq 'error' }).Count
    Requests       = $requests
    Agents         = @(Measure-Agents -Events $events | Sort-Object InTok -Descending)
    Delegations    = @($subagents | Sort-Object ts | ForEach-Object {
                        $a = $_.attrs.args | ConvertFrom-Json -ErrorAction SilentlyContinue
                        [pscustomobject]@{
                            Agent       = $a.agentName
                            Seconds     = [math]::Round($_.dur / 1000, 1)
                            Status      = $_.status
                            Description = $a.description
                        }
                     })
    Stalls         = @(Find-StalledCommands -Events $events)
}

if ($Json) { $report | ConvertTo-Json -Depth 6; exit 0 }

# -------------------------------------------------------------------- render
Write-Host ""
Write-Host "Session $($report.SessionId)  started $($report.StartedUtc.ToString('u'))" -ForegroundColor Cyan
Write-Host ("  {0,-18} {1,12:N1} min over {2} request(s), longest {3:N1} min" -f 'active time', $report.ActiveMinutes, $report.UserMessages, $report.LongestRequest)
Write-Host ("  {0,-18} {1,12:N0}" -f 'input tokens',   $report.InputTokens)
Write-Host ("  {0,-18} {1,12:N0}" -f 'output tokens',  $report.OutputTokens)
Write-Host ("  {0,-18} {1,12:N0}   Copilot premium-request billing unit" -f 'llm requests', $report.LlmRequests)
Write-Host ("  {0,-18} {1,12:N0}" -f 'tool calls',     $report.ToolCalls)
Write-Host ("  {0,-18} {1,12:N0}" -f 'subagent calls', $report.Subagents)
Write-Host ("  {0,-18} {1,12:N0}   {2:N0}s of latency" -f 'hook runs', $report.HookRuns, $report.HookSeconds)
if ($report.Errors) { Write-Host ("  {0,-18} {1,12:N0}" -f 'errors', $report.Errors) -ForegroundColor Yellow }

if ($report.UserMessages -gt 1) {
    Write-Host "`nPer request" -ForegroundColor Cyan
    $report.Requests | Format-Table Index, Minutes, InTok, Prompt -AutoSize | Out-String -Width 160 | Write-Host
}

Write-Host "Per agent" -ForegroundColor Cyan
$report.Agents | Format-Table Agent, Turns, LLM, InTok, OutTok, Tools, ToolSec, Err -AutoSize | Out-String -Width 160 | Write-Host

if ($report.Delegations) {
    Write-Host "Delegations" -ForegroundColor Cyan
    $report.Delegations | Format-Table Agent, Seconds, Status, Description -AutoSize | Out-String -Width 160 | Write-Host
}

if ($report.Stalls) {
    Write-Host "Slow terminal commands" -ForegroundColor Cyan
    $report.Stalls | Format-Table `
        @{ Name = 'Command'; Expression = 'Command'; Width = 34 },
        @{ Name = 'Agent';   Expression = 'Agent';   Width = 14 },
        @{ Name = 'Runs';    Expression = 'Runs';    Width = 5 },
        @{ Name = 'SlowSec'; Expression = 'SlowSec'; Width = 9 },
        @{ Name = 'FastSec'; Expression = 'FastSec'; Width = 9 },
        @{ Name = 'Ratio';   Expression = 'Ratio';   Width = 6 },
        @{ Name = 'Stall';   Expression = 'LikelyStall'; Width = 6 } | Out-String -Width 160 | Write-Host
    if ($report.Stalls | Where-Object LikelyStall) {
        Write-Host "  Stall: an identical command completed far faster in this same session." -ForegroundColor Yellow
        Write-Host "  That is the terminal tool failing to detect completion, not the command slowing down." -ForegroundColor Yellow
    }
}

# -------------------------------------------------------------------- budget
if (-not $BudgetFile) { exit 0 }

if (-not (Test-Path $BudgetFile)) { throw "No such budget file: $BudgetFile" }
$budgets = (Get-Content $BudgetFile -Raw | ConvertFrom-Json).scenarios
$budget  = $budgets | Where-Object id -eq $BudgetId | Select-Object -First 1
if (-not $budget) { throw "No budget '$BudgetId' in $BudgetFile. Available: $($budgets.id -join ', ')" }

$checks = @(
    @{ Name = 'active minutes';   Actual = $report.ActiveMinutes;  Max = $budget.maxActiveMinutes }
    @{ Name = 'longest request';  Actual = $report.LongestRequest; Max = $budget.maxRequestMinutes }
    @{ Name = 'input tokens';     Actual = $report.InputTokens;    Max = $budget.maxInputTokens }
    @{ Name = 'llm requests';     Actual = $report.LlmRequests;    Max = $budget.maxLlmRequests }
    @{ Name = 'tool calls';       Actual = $report.ToolCalls;      Max = $budget.maxToolCalls }
    @{ Name = 'subagents';        Actual = $report.Subagents;      Max = $budget.maxSubagents }
    @{ Name = 'hook runs';        Actual = $report.HookRuns;       Max = $budget.maxHookRuns }
    @{ Name = 'implementer calls'; Max = $budget.maxImplementerCalls
       Actual = @($report.Delegations | Where-Object Agent -eq 'implementer').Count }
    @{ Name = 'test runner calls'; Max = $budget.maxTestRunnerCalls
       Actual = @($report.Delegations | Where-Object Agent -eq 'unit-test-runner').Count }
)

Write-Host "`nBudget '$BudgetId'" -ForegroundColor Cyan
$failed = $false
foreach ($check in $checks) {
    if ($null -eq $check.Max) { continue }
    $ok = $check.Actual -le $check.Max
    if (-not $ok) { $failed = $true }
    Write-Host ("  {0} {1,-18} {2,10:N0} / {3:N0}" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $check.Name, $check.Actual, $check.Max) `
        -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
}

if ($failed) { exit 1 }
exit 0
