#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Install and uninstall round-trips.

    Everything goes into a temp directory via -Destination / -SkillsDestination,
    so no test touches the real ~/.copilot, ~/.claude, or ~/.codex.
#>

Describe 'install' {

    BeforeDiscovery {
        . (Join-Path (Split-Path -Parent $PSScriptRoot) 'install/lib.ps1')
        $script:HasCargo = [bool](Get-SwarmDevCargo)
    }

    BeforeAll {
        $script:RepoRoot  = Split-Path -Parent $PSScriptRoot
        $script:Install   = Join-Path $script:RepoRoot 'install/install.ps1'
        $script:Uninstall = Join-Path $script:RepoRoot 'install/uninstall.ps1'
        $script:AgentCount = (Get-ChildItem (Join-Path $script:RepoRoot 'agents') -Filter '*.agent.md' -File).Count
        $script:SkillCount = (Get-ChildItem (Join-Path $script:RepoRoot 'skills') -Directory).Count

        . (Join-Path $script:RepoRoot 'install/lib.ps1')
        $script:Targets = Read-SwarmDevTargetMap (Join-Path $script:RepoRoot 'install/targets.psv')

        function Invoke-Install {
            param([string]$Target, [string]$Root, [switch]$DryRun, [switch]$NoClobber)
            & $script:Install -Target $Target `
                -Destination $Root `
                -SkillsDestination (Join-Path $Root 'skills') `
                -DryRun:$DryRun -NoClobber:$NoClobber *> $null
        }

        function Invoke-Uninstall {
            param([string]$Target, [string]$Root)
            & $script:Uninstall -Target $Target `
                -Destination $Root `
                -SkillsDestination (Join-Path $Root 'skills') *> $null
        }

        function Get-AgentDir  { param([string]$Root) Join-Path $Root 'agents' }
        function Get-SkillDir  { param([string]$Root) Join-Path $Root 'skills' }
    }

    BeforeEach {
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) "swarmdev-install-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
    }

    AfterEach {
        Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue
    }

    Context 'copilot' {

        It 'writes every agent and skill' {
            Invoke-Install -Target copilot -Root $script:Root
            (Get-ChildItem (Get-AgentDir $script:Root) -Filter '*.agent.md').Count | Should -Be $script:AgentCount
            (Get-ChildItem (Get-SkillDir $script:Root) -Directory).Count           | Should -Be $script:SkillCount
            Join-Path (Get-AgentDir $script:Root) 'ticket-groomer.agent.md' | Should -Exist
            Join-Path (Get-SkillDir $script:Root) 'database-review/SKILL.md' | Should -Exist
        }

        It 'installs the hook binary next to the agents' -Skip:(-not $script:HasCargo) {
            Invoke-Install -Target copilot -Root $script:Root
            Join-Path $script:Root "hooks/$(Get-SwarmDevHookBinaryName)" | Should -Exist
            Join-Path $script:Root 'hooks/hooks.json' | Should -Exist
        }

        It 'removes the legacy PowerShell hook on upgrade' -Skip:(-not $script:HasCargo) {
            New-Item -ItemType Directory -Path (Join-Path $script:Root 'hooks') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $script:Root 'hooks/scan-ledger.ps1') -Value '# old'
            Invoke-Install -Target copilot -Root $script:Root
            Join-Path $script:Root 'hooks/scan-ledger.ps1' | Should -Not -Exist
        }

        It 'rewrites the hook command to an absolute path' -Skip:(-not $script:HasCargo) {
            Invoke-Install -Target copilot -Root $script:Root
            $config = Get-Content (Join-Path $script:Root 'hooks/hooks.json') -Raw
            $config | Should -Not -Match '\$\{HOME\}'
            $config | Should -Match ([regex]::Escape(($script:Root -replace '\\', '/')))
            $config | Should -Match ([regex]::Escape((Get-SwarmDevHookBinaryName)))
        }

        It 'is idempotent' {
            Invoke-Install -Target copilot -Root $script:Root
            { Invoke-Install -Target copilot -Root $script:Root } | Should -Not -Throw
            (Get-ChildItem (Get-AgentDir $script:Root) -Filter '*.agent.md').Count | Should -Be $script:AgentCount
        }

        It 'writes nothing with -DryRun' {
            Invoke-Install -Target copilot -Root $script:Root -DryRun
            Get-AgentDir $script:Root | Should -Not -Exist
        }

        It 'leaves existing files alone with -NoClobber' {
            Invoke-Install -Target copilot -Root $script:Root
            $victim = Join-Path (Get-AgentDir $script:Root) 'planner.agent.md'
            Set-Content -LiteralPath $victim -Value 'edited by hand'
            Invoke-Install -Target copilot -Root $script:Root -NoClobber
            Get-Content $victim -Raw | Should -Match 'edited by hand'
        }
    }

    Context 'claude' {

        It 'writes one markdown file per agent, under the claude name' {
            Invoke-Install -Target claude -Root $script:Root
            foreach ($row in $script:Targets) {
                Join-Path (Get-AgentDir $script:Root) "$($row.ClaudeName).md" | Should -Exist
            }
        }

        It 'rewrites cross-agent references to claude names' {
            Invoke-Install -Target claude -Root $script:Root
            $text = Get-Content (Join-Path (Get-AgentDir $script:Root) 'orchestrator.md') -Raw
            $text | Should -MatchExactly 'averroes'
            $text | Should -Not -MatchExactly 'Averroes'
            $text | Should -MatchExactly 'ticket-groomer'
        }
    }

    Context 'codex' {

        It 'writes one toml file per agent, under the codex name' {
            Invoke-Install -Target codex -Root $script:Root
            foreach ($row in $script:Targets) {
                Join-Path (Get-AgentDir $script:Root) "$($row.CodexName).toml" | Should -Exist
            }
        }

        It 'carries the reasoning effort and sandbox from targets.psv' {
            Invoke-Install -Target codex -Root $script:Root
            $row  = $script:Targets | Where-Object Agent -eq 'implementer'
            $text = Get-Content (Join-Path (Get-AgentDir $script:Root) "$($row.CodexName).toml") -Raw
            $text | Should -Match ([regex]::Escape($row.CodexEffort))
            $text | Should -Match ([regex]::Escape($row.CodexSandbox))
        }

        It 'rewrites the groomer reference to its codex name' {
            Invoke-Install -Target codex -Root $script:Root
            $text = Get-Content (Join-Path (Get-AgentDir $script:Root) 'orchestrator.toml') -Raw
            $text | Should -MatchExactly 'ticket_groomer'
        }
    }

    Context 'uninstall' {

        It 'removes everything it installed' {
            Invoke-Install -Target copilot -Root $script:Root
            Invoke-Uninstall -Target copilot -Root $script:Root

            @(Get-ChildItem (Get-AgentDir $script:Root) -Filter '*.agent.md' -ErrorAction SilentlyContinue).Count | Should -Be 0
            @(Get-ChildItem (Get-SkillDir $script:Root) -Directory -ErrorAction SilentlyContinue).Count           | Should -Be 0
            Join-Path $script:Root "hooks/$(Get-SwarmDevHookBinaryName)" | Should -Not -Exist
        }

        It 'keeps a hooks.json it did not write' {
            New-Item -ItemType Directory -Path (Join-Path $script:Root 'hooks') -Force | Out-Null
            Invoke-Install -Target copilot -Root $script:Root
            $config = Join-Path $script:Root 'hooks/hooks.json'
            Set-Content -LiteralPath $config -Value '{ "hooks": { "PreToolUse": [] } }'
            Invoke-Uninstall -Target copilot -Root $script:Root
            $config | Should -Exist
        }

        It 'leaves unrelated agents alone' {
            Invoke-Install -Target copilot -Root $script:Root
            $stranger = Join-Path (Get-AgentDir $script:Root) 'someone-elses.agent.md'
            Set-Content -LiteralPath $stranger -Value 'not ours'
            Invoke-Uninstall -Target copilot -Root $script:Root
            $stranger | Should -Exist
        }
    }
}
