#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Behaviour tests for the scan-ledger hook (hooks/scan-ledger, a Rust crate).

    The hook is a separate process that takes a JSON payload on stdin and either
    stays silent (allow) or prints a deny decision, so it is tested by invoking the
    release binary exactly as Copilot does. Each test uses a unique session id,
    which is what the ledger is keyed on, so tests isolate without touching $HOME.

    The crate is built once with cargo; the suite is skipped when cargo is absent.
#>

BeforeDiscovery {
    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'install/lib.ps1')
    $script:HasCargo = [bool](Get-SwarmDevCargo)
}

Describe 'scan-ledger' -Skip:(-not $script:HasCargo) {

    BeforeAll {
        $repoRoot = Split-Path -Parent $PSScriptRoot
        . (Join-Path $repoRoot 'install/lib.ps1')
        $script:HookPath = Build-SwarmDevHook (Join-Path $repoRoot 'hooks')
        if (-not $script:HookPath) { throw 'cargo build of hooks/scan-ledger failed' }

        function Get-LedgerPath { Join-Path $HOME ".copilot/scan-ledger/$($script:SessionId).json" }

        function New-Payload {
            param(
                [string]$Path,
                [nullable[int]]$Start,
                [nullable[int]]$End,
                [string]$Event = 'PreToolUse',
                [string]$Tool  = 'read_file'
            )
            $toolInput = @{ filePath = $Path }
            if ($null -ne $Start) { $toolInput.startLine = $Start }
            if ($null -ne $End)   { $toolInput.endLine   = $End }

            @{
                session_id      = $script:SessionId
                hook_event_name = $Event
                tool_name       = $Tool
                tool_input      = $toolInput
            }
        }

        # Returns the hook's stdout: empty means allow, JSON means deny.
        function Invoke-Hook {
            param([hashtable]$Payload, [string]$RawInput)

            $stdin = if ($PSBoundParameters.ContainsKey('RawInput')) { $RawInput }
                     else { $Payload | ConvertTo-Json -Compress -Depth 6 }

            ($stdin | & $script:HookPath) -join ''
        }

        function Invoke-Read {
            param([string]$Path, [nullable[int]]$Start, [nullable[int]]$End)
            Invoke-Hook -Payload (New-Payload -Path $Path -Start $Start -End $End)
        }

        function Invoke-Deny {
            param([string]$Path)
            Invoke-Read -Path $Path -Start 1 -End 20 | Out-Null
            (Invoke-Read -Path $Path -Start 1 -End 20 | ConvertFrom-Json).hookSpecificOutput
        }
    }

    BeforeEach {
        $script:SessionId = "pester-$([guid]::NewGuid())"
        $script:File = [IO.Path]::Combine([IO.Path]::GetTempPath(), "scan-ledger-$([guid]::NewGuid()).txt")
        Set-Content -LiteralPath $script:File -Value (1..200 | ForEach-Object { "line $_" })
    }

    AfterEach {
        Remove-Item -LiteralPath (Get-LedgerPath) -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $script:File -ErrorAction SilentlyContinue
    }

    Context 'deduplication' {

        It 'allows the first read of a region' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Should -BeNullOrEmpty
        }

        It 'records the first read, so no second hook invocation is needed' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            Get-LedgerPath | Should -Exist
        }

        It 'denies an exact duplicate read' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            $result = Invoke-Read -Path $script:File -Start 1 -End 20 | ConvertFrom-Json
            $result.hookSpecificOutput.permissionDecision | Should -Be 'deny'
        }

        It 'denies a narrower read already covered by the recorded span' {
            Invoke-Read -Path $script:File -Start 1 -End 100 | Out-Null
            $result = Invoke-Read -Path $script:File -Start 40 -End 60 | ConvertFrom-Json
            $result.hookSpecificOutput.permissionDecision | Should -Be 'deny'
        }

        It 'allows a read that extends beyond the recorded span' {
            Invoke-Read -Path $script:File -Start 10 -End 20 | Out-Null
            Invoke-Read -Path $script:File -Start 10 -End 120 | Should -BeNullOrEmpty
        }

        It 'treats a whole-file read as covering every later range' {
            Invoke-Read -Path $script:File | Out-Null
            $result = Invoke-Read -Path $script:File -Start 5 -End 10 | ConvertFrom-Json
            $result.hookSpecificOutput.permissionDecision | Should -Be 'deny'
        }

        It 'widens the recorded span instead of storing overlapping rows' {
            Invoke-Read -Path $script:File -Start 1  -End 20 | Out-Null
            Invoke-Read -Path $script:File -Start 21 -End 40 | Out-Null
            $entry = (Get-Content (Get-LedgerPath) -Raw | ConvertFrom-Json).PSObject.Properties.Value
            $entry.start | Should -Be 1
            $entry.end   | Should -Be 40
        }

        It 'keeps sessions isolated from one another' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            $first = $script:SessionId
            try {
                $script:SessionId = "pester-$([guid]::NewGuid())"
                Invoke-Read -Path $script:File -Start 1 -End 20 | Should -BeNullOrEmpty
                Remove-Item -LiteralPath (Get-LedgerPath) -ErrorAction SilentlyContinue
            }
            finally { $script:SessionId = $first }
        }
    }

    Context 'escape valves' {

        It 'never denies the same region twice in a row' {
            1..2 | ForEach-Object { Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null }
            Invoke-Read -Path $script:File -Start 1 -End 20 | Should -BeNullOrEmpty
        }

        It 'allows a re-read once the file has changed on disk' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            (Get-Item -LiteralPath $script:File).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddMinutes(5)
            Invoke-Read -Path $script:File -Start 1 -End 20 | Should -BeNullOrEmpty
        }
    }

    Context 'scope' {
        # VS Code ignores the matcher field in hooks.json and fires the hook for
        # every tool call, so the script has to filter itself.

        It 'ignores tools other than read_file' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            Invoke-Hook -Payload (New-Payload -Path $script:File -Start 1 -End 20 -Tool 'grep_search') |
                Should -BeNullOrEmpty
        }

        It 'ignores events other than PreToolUse' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            Invoke-Hook -Payload (New-Payload -Path $script:File -Start 1 -End 20 -Event 'PostToolUse') |
                Should -BeNullOrEmpty
        }

        It 'does not record reads from tools it ignores' {
            Invoke-Hook -Payload (New-Payload -Path $script:File -Start 1 -End 20 -Tool 'grep_search') | Out-Null
            Invoke-Read -Path $script:File -Start 1 -End 20 | Should -BeNullOrEmpty
        }

        # It runs on every tool call, so its startup is paid ~500 times a session.
        # The PowerShell version measured ~2.9s; anything near that is a regression.
        It 'answers an ignored tool call in well under a second' {
            $stdin = New-Payload -Path $script:File -Start 1 -End 20 -Tool 'grep_search' | ConvertTo-Json -Compress -Depth 6
            $stdin | & $script:HookPath | Out-Null
            $elapsed = Measure-Command { 1..5 | ForEach-Object { $stdin | & $script:HookPath | Out-Null } }
            ($elapsed.TotalMilliseconds / 5) | Should -BeLessThan 500
        }
    }

    Context 'fails open' {
        # A hook that denied on error would wedge every agent, so every unexpected
        # input must fall through to allow.

        It 'allows when stdin is empty' {
            Invoke-Hook -RawInput '' | Should -BeNullOrEmpty
        }

        It 'allows when stdin is not JSON' {
            Invoke-Hook -RawInput 'not json at all' | Should -BeNullOrEmpty
        }

        It 'allows when the payload has no tool_input' {
            Invoke-Hook -RawInput '{"session_id":"x","hook_event_name":"PreToolUse","tool_name":"read_file"}' |
                Should -BeNullOrEmpty
        }

        It 'allows when the target file does not exist' {
            Invoke-Read -Path (Join-Path ([IO.Path]::GetTempPath()) 'definitely-not-here.txt') -Start 1 -End 20 |
                Should -BeNullOrEmpty
        }

        It 'exits zero even when it denies' {
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            Invoke-Read -Path $script:File -Start 1 -End 20 | Out-Null
            $LASTEXITCODE | Should -Be 0
        }
    }

    Context 'deny payload' {

        It 'names the event it is responding to' {
            (Invoke-Deny -Path $script:File).hookEventName | Should -Be 'PreToolUse'
        }

        It 'gives a reason that identifies the file and the covered range' {
            $deny = Invoke-Deny -Path $script:File
            $deny.permissionDecisionReason | Should -Match ([regex]::Escape((Split-Path $script:File -Leaf)))
            $deny.permissionDecisionReason | Should -Match 'lines 1-20'
        }

        It 'tells the agent where to find what it already read' {
            (Invoke-Deny -Path $script:File).additionalContext | Should -Match 'scan-index|context bundle'
        }
    }
}
