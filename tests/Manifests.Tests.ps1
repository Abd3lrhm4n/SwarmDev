#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Static checks on the agent and skill manifests, and on the cost rules that
    earlier sessions were burned by.

    None of this runs a model. It catches the failures that are silent at runtime:
    a skill whose name does not match its folder is simply never loaded, an agent
    that references a delegate which does not exist just fails to delegate, and a
    cost rule that gets edited away comes back as a 17-minute stall nobody notices
    until the bill arrives.
#>

Describe 'manifests' {

    BeforeDiscovery {
        $repoRoot = Split-Path -Parent $PSScriptRoot

        $script:AgentFiles = Get-ChildItem (Join-Path $repoRoot 'agents') -Filter '*.agent.md' -File |
            ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } }

        $script:SkillFiles = Get-ChildItem (Join-Path $repoRoot 'skills') -Filter 'SKILL.md' -File -Recurse |
            ForEach-Object { @{ Name = $_.Directory.Name; Path = $_.FullName; Folder = $_.Directory.Name } }
    }

    BeforeAll {
        $script:RepoRoot = Split-Path -Parent $PSScriptRoot
        . (Join-Path $script:RepoRoot 'install/lib.ps1')

        $script:Targets = Read-SwarmDevTargetMap (Join-Path $script:RepoRoot 'install/targets.psv')
        $script:Models  = Read-SwarmDevModelCatalog (Join-Path $script:RepoRoot 'install/models.psv')

        $script:AgentNames = @(Get-ChildItem (Join-Path $script:RepoRoot 'agents') -Filter '*.agent.md' -File |
            ForEach-Object { (Get-SwarmDevAgentParts $_.FullName).Name })

        $script:SkillNames = @(Get-ChildItem (Join-Path $script:RepoRoot 'skills') -Directory | ForEach-Object Name)

        function Get-Frontmatter([string]$Path) {
            $lines = [System.IO.File]::ReadAllLines($Path)
            $end = -1
            for ($i = 1; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq '---') { $end = $i; break } }
            if ($end -lt 0) { return @{} }

            $map = @{}
            for ($i = 1; $i -lt $end; $i++) {
                if ($lines[$i] -match '^([A-Za-z-]+):\s*(.*)$') { $map[$Matches[1]] = $Matches[2].Trim() }
            }
            $map
        }

        # 'a', "b", c -> @('a','b','c'); also accepts a bare scalar.
        function ConvertFrom-YamlList([string]$Raw) {
            if ([string]::IsNullOrWhiteSpace($Raw)) { return @() }
            $v = $Raw.Trim()
            if ($v.StartsWith('[')) { $v = $v.Substring(1, [Math]::Max(0, $v.Length - 2)) }
            if ([string]::IsNullOrWhiteSpace($v)) { return @() }
            @($v -split ',' | ForEach-Object { Remove-SwarmDevYamlQuotes $_ } | Where-Object { $_ })
        }

        function Get-ReferencedSkills([string]$Path) {
            $text = [System.IO.File]::ReadAllText($Path)
            @([regex]::Matches($text, '(?m)^-\s+`([a-z0-9]+(?:-[a-z0-9]+)+)`\s+—') |
                ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        }
    }

    Context 'agent frontmatter' {

        It '<Name> parses as an agent definition' -ForEach $script:AgentFiles {
            { Get-SwarmDevAgentParts $Path } | Should -Not -Throw
        }

        It '<Name> declares a description' -ForEach $script:AgentFiles {
            (Get-SwarmDevAgentParts $Path).Description | Should -Not -BeNullOrEmpty
        }

        It '<Name> declares a model that exists in models.psv for copilot' -ForEach $script:AgentFiles {
            $model = (Get-SwarmDevAgentParts $Path).Model
            $model | Should -Not -BeNullOrEmpty
            @($script:Models | Where-Object { $_.Target -eq 'copilot' }).Model | Should -Contain $model
        }

        It '<Name> has a row in targets.psv, so it can be installed for claude and codex' -ForEach $script:AgentFiles {
            $script:Targets.Agent | Should -Contain (Get-SwarmDevAgentParts $Path).Name
        }

        It '<Name> delegates only to agents that exist' -ForEach $script:AgentFiles {
            foreach ($delegate in ConvertFrom-YamlList (Get-Frontmatter $Path)['agents']) {
                $script:AgentNames | Should -Contain $delegate -Because "$Name lists '$delegate' in its agents:"
            }
        }

        It 'every targets.psv row has a matching agent file' {
            foreach ($row in $script:Targets) {
                $script:AgentNames | Should -Contain $row.Agent -Because "targets.psv maps '$($row.Agent)'"
            }
        }

        It 'targets.psv uses unique per-platform agent names' {
            @($script:Targets.ClaudeName | Sort-Object -Unique).Count | Should -Be $script:Targets.Count
            @($script:Targets.CodexName  | Sort-Object -Unique).Count | Should -Be $script:Targets.Count
        }
    }

    Context 'skills' {

        # A SKILL.md whose name differs from its folder is discovered and then
        # dropped, with no error anywhere the user can see.
        It '<Name> declares a name matching its folder' -ForEach $script:SkillFiles {
            (Get-Frontmatter $Path)['name'] | Should -Be $Folder
        }

        It '<Name> declares a description' -ForEach $script:SkillFiles {
            Remove-SwarmDevYamlQuotes ((Get-Frontmatter $Path)['description']) | Should -Not -BeNullOrEmpty
        }

        It '<Name> uses a kebab-case folder name' -ForEach $script:SkillFiles {
            $Folder | Should -MatchExactly '^[a-z0-9]+(-[a-z0-9]+)*$'
        }
    }

    Context 'cross references' {

        It '<Name> only recommends skills that exist' -ForEach $script:AgentFiles {
            foreach ($skill in Get-ReferencedSkills $Path) {
                $script:SkillNames | Should -Contain $skill -Because "$Name recommends '$skill'"
            }
        }

        It 'docs/skills.md mentions every shipped skill' {
            $docs = [System.IO.File]::ReadAllText((Join-Path $script:RepoRoot 'docs/skills.md'))
            foreach ($skill in $script:SkillNames) {
                $docs | Should -Match ([regex]::Escape($skill)) -Because "'$skill' ships but is undocumented"
            }
        }

        It 'ships no obsolete project names in source paths or content' {
            $legacyNames = @(('ma' + 'estro'), ('cim' + 'pl'))
            $sourceDirs = 'agents', 'skills', 'install', 'docs', 'tests', 'tools'
            $files = foreach ($dir in $sourceDirs) {
                Get-ChildItem (Join-Path $script:RepoRoot $dir) -File -Recurse |
                    Where-Object { $_.Extension -in '.md', '.ps1', '.psv', '.psd1', '.sh', '.sql', '.json' -and $_.Name -ne 'results.xml' }
            }
            $files += Get-Item (Join-Path $script:RepoRoot 'README.md')
            foreach ($file in $files) {
                $relativePath = [IO.Path]::GetRelativePath($script:RepoRoot, $file.FullName)
                $content = [IO.File]::ReadAllText($file.FullName)
                foreach ($name in $legacyNames) {
                    $relativePath | Should -Not -Match ([regex]::Escape($name))
                    $content | Should -Not -Match ([regex]::Escape($name)) -Because "$relativePath should be project-neutral"
                }
            }
        }
    }

    Context 'hooks' {

        BeforeAll {
            $script:HookConfigPath = Join-Path $script:RepoRoot 'hooks/hooks.json'
            $script:HookConfig = Get-Content $script:HookConfigPath -Raw | ConvertFrom-Json
        }

        It 'hooks.json is valid JSON with a hooks block' {
            $script:HookConfig.hooks | Should -Not -BeNullOrEmpty
        }

        # VS Code ignores `matcher` and fires every registration on every tool
        # call, so each one costs a process start per call. The hook records on
        # Pre, so a PostToolUse pair would double that.
        It 'registers exactly one hook event' {
            @($script:HookConfig.hooks.PSObject.Properties).Count | Should -Be 1
        }

        It 'registers that hook on PreToolUse' {
            $script:HookConfig.hooks.PSObject.Properties.Name | Should -Be 'PreToolUse'
        }

        It 'points at the scan-ledger binary and sets a timeout' {
            $hook = $script:HookConfig.hooks.PreToolUse[0].hooks[0]
            $hook.command | Should -Match 'scan-ledger'
            $hook.command | Should -Not -Match '(?i)powershell|pwsh|\.ps1'
            $hook.timeout | Should -BeGreaterThan 0
        }

        It 'ships the hook as a Rust crate' {
            Join-Path $script:RepoRoot 'hooks/scan-ledger/Cargo.toml'  | Should -Exist
            Join-Path $script:RepoRoot 'hooks/scan-ledger/src/main.rs' | Should -Exist
            Join-Path $script:RepoRoot 'hooks/scan-ledger.ps1'         | Should -Not -Exist
        }
    }
}

Describe 'cost rules' {
    # Regression guards for fixes made after a session that spent 33 minutes and
    # 1.6M input tokens adding five unit tests. Each assertion maps to one cause.

    BeforeAll {
        $script:RepoRoot = Split-Path -Parent $PSScriptRoot
        . (Join-Path $script:RepoRoot 'install/lib.ps1')
        function Get-Agent([string]$Name) {
            [System.IO.File]::ReadAllText((Join-Path $script:RepoRoot "agents/$Name.agent.md"))
        }
    }

    Context 'commands cannot hang the run' {
        # A dotnet build whose own reported compile time was 8.8s blocked the
        # terminal tool for 17 minutes, consuming half the session.

        It 'implementer requires an explicit build timeout' {
            Get-Agent 'implementer' | Should -Match '(?s)Running builds.*timeout.*180000'
        }

        It 'unit-test-runner requires an explicit test timeout' {
            Get-Agent 'unit-test-runner' | Should -Match 'timeout.*300000'
        }

        It 'Averroes requires a timeout on terminal commands' {
            Get-Agent 'Averroes' | Should -Match 'timeout.*60000'
        }
    }

    Context 'build output stays out of context' {
        # Hundreds of warnings from untouched files entered context and were
        # resent on every later turn.

        It 'implementer specifies quiet build flags' {
            Get-Agent 'implementer' | Should -Match '-clp:ErrorsOnly'
        }

        It 'unit-test-runner keeps runner output narrow' {
            Get-Agent 'unit-test-runner' | Should -Match 'quiet'
        }
    }

    Context 'slicing has a floor' {
        # Five test methods in one file were split across three cold implementer
        # invocations, costing 1.08M input tokens.

        It 'planner states the floor' {
            Get-Agent 'planner' | Should -Match 'Slicing has a floor'
        }

        It 'planner no longer defaults to 3-6 slices' {
            Get-Agent 'planner' | Should -Not -Match 'Aim for 3.6 slices'
        }

        It 'orchestrator defers verification when slices share a target' {
            Get-Agent 'orchestrator' | Should -Match 'carry the names forward'
        }
    }

    Context 'memory reads are targeted' {
        # Each cold invocation opened all six /memories/repo/ entries first.

        It '<_> forbids enumerating the whole repo memory folder' -ForEach @('implementer', 'planner', 'Averroes') {
            Get-Agent $_ | Should -Match "(?i)(not|never|don't|no).{0,40}(enumerat|every file|whole folder)"
        }
    }

    Context 'specialists drive discovery' {
        # An up-front broad Averroes round (3 calls, 3.2M tokens) was re-asked
        # narrower by the planner in the next two rounds.

        It 'orchestrator routes plan and implement chains to planner first' {
            Get-Agent 'orchestrator' | Should -Match 'delegate to `planner` \*\*first\*\*'
        }

        It 'orchestrator no longer runs an up-front Averroes stage' {
            Get-Agent 'orchestrator' | Should -Not -Match 'Delegate to `Averroes` (for|to gather) a focused context bundle'
        }

        It 'orchestrator does not count the discovery request as a round' {
            Get-Agent 'orchestrator' | Should -Match '(?s)first\*\* request.{0,120}does not count'
        }

        It 'planner seeds discovery asks with names from the request' {
            Get-Agent 'planner' | Should -Match 'Seed each ask with the names in the request'
        }
    }

    Context 'grooming is opt-in' {
        # A "fix the bug PROJECT-123" request was rewritten to "Please groom ... Do not
        # implement code" and routed to ticket-groomer (CLI ignored the agents: allowlist).

        It 'orchestrator never injects grooming intent while normalizing' {
            Get-Agent 'orchestrator' | Should -Match 'Never inject "groom"'
        }

        It 'orchestrator routes to ticket-groomer only on an explicit grooming ask' {
            Get-Agent 'orchestrator' | Should -Match '\*\*Grooming a ticket\*\* . the user \*\*explicitly\*\* asks'
        }

        It 'orchestrator restricts delegation to its allowlist in the body' {
            Get-Agent 'orchestrator' | Should -Match 'Delegate only to `Averroes`, `planner`, `implementer`, `unit-test-runner`, and `ticket-groomer`'
        }
    }

    Context 'scratch space is host-portable' {
        # In Copilot CLI there is no vscode/memory: planner returned "Plan: unavailable" and
        # the chain stopped, while Averroes wrote bundles to a literal C:\memories folder.

        It 'orchestrator passes the CLI session folder as Scratch' {
            Get-Agent 'orchestrator' | Should -Match 'Scratch: <that folder>/files/swarmdev'
        }

        It 'orchestrator treats inline results as success' {
            Get-Agent 'orchestrator' | Should -Match '`Plan: inline` and `Bundle: inline` are normal results, not failures'
        }

        It '<_> honors a Scratch: directory and never invents a disk path' -ForEach @('planner', 'Averroes', 'implementer') {
            $text = Get-Agent $_
            $text | Should -Match 'that directory replaces `/memories/session/`'
            $text | Should -Match 'Never invent a disk path'
        }

        It 'planner falls back to an inline plan' {
            Get-Agent 'planner' | Should -Match 'first line `Plan: inline`'
        }

        It 'Averroes falls back to an inline bundle' {
            Get-Agent 'Averroes' | Should -Match 'first line `Bundle: inline`'
        }
    }

    Context 'retracted claims are not reintroduced' {
        # 5,011 chars was the debug logger's attribute limit, not a platform cap
        # on subagent output. Agents must not plan around a limit that is not real.

        It '<Name> does not assert a 5,000-character output cap' -ForEach $script:AgentFiles {
            [System.IO.File]::ReadAllText($Path) | Should -Not -Match '(?i)(capped|truncated) at (about |roughly )?~?5,?000'
        }
    }

    # Guards below come from one 81-minute, 513-tool-call run of a ~10-file change
    # (an API mirroring an existing one): 5 planner runs, 9 implementer runs,
    # 18 Averroes runs, 114 memory calls, 3 question rounds, and a false BLOCKED
    # that stopped the loop before its last slice.

    Context 'planner and implementer can look things up' {
        # Without search, every missing signature was a full orchestrator round-trip.

        It '<_> has the search tool' -ForEach @('planner', 'implementer') {
            Get-Agent $_ | Should -Match '(?m)^tools:.*\bsearch\b'
        }

        It 'planner keeps broad discovery on Averroes' {
            Get-Agent 'planner' | Should -Match 'Broad discovery'
        }
    }

    Context 'direct mode' {

        It 'orchestrator routes pattern-following changes straight to implementer' {
            Get-Agent 'orchestrator' | Should -Match '\*\*Direct mode\*\* → `implementer` with `Mode: direct`'
        }

        It 'implementer runs its own tests in direct mode' {
            Get-Agent 'implementer' | Should -Match '(?s)\*\*Direct and fast-path modes:\*\* run the targeted tests yourself'
        }
    }

    Context 'tests run in the background' {

        It 'orchestrator runs the runner beside the next implementer' {
            Get-Agent 'orchestrator' | Should -Match 'same parallel batch as slice `n\+1`'
        }

        It 'nothing depends on a background run' {
            Get-Agent 'orchestrator' | Should -Match 'Nothing depends on a background run'
        }

        It 'orchestrator ends with one authoritative foreground run' {
            Get-Agent 'orchestrator' | Should -Match '\*\*one foreground\*\* `unit-test-runner` call'
        }

        It 'background runner builds into an isolated output' {
            Get-Agent 'unit-test-runner' | Should -Match '(?s)Background runs.*--artifacts-path'
        }

        It 'runner retries an exit-0 run that printed no summary' {
            Get-Agent 'unit-test-runner' | Should -Match 'Exit code 0 with no test summary is a reporting problem'
        }
    }

    Context 'orchestrator is cheap' {

        It 'runs on a low-tier model from the catalog' {
            $model = (Get-SwarmDevAgentParts (Join-Path $script:RepoRoot 'agents/orchestrator.agent.md')).Model
            $row = Read-SwarmDevModelCatalog (Join-Path $script:RepoRoot 'install/models.psv') |
                Where-Object { $_.Target -eq 'copilot' -and $_.Model -eq $model }
            $row.Tier | Should -Be 'low'
        }

        It 'does not reprint every implementer report' {
            Get-Agent 'orchestrator' | Should -Match 'Do not reprint earlier reports in full'
        }
    }

    Context 'memory is read by exact path' {

        It '<_> never lists the memory folders' -ForEach @('planner', 'implementer', 'Averroes') {
            Get-Agent $_ | Should -Match '(?i)never list'
        }

        It 'orchestrator forwards every pointer line' {
            Get-Agent 'orchestrator' | Should -Match '`Plan:`, `Decisions:`, `Bundle:`'
        }
    }

    Context 'answers are recorded once' {
        # The planner asked the same route question three times across restarts.

        It '<_> reads and writes the decisions file' -ForEach @('planner', 'implementer') {
            Get-Agent $_ | Should -Match 'decisions-<topic>\.md'
        }

        It 'planner returns the Decisions pointer' {
            Get-Agent 'planner' | Should -Match 'put `Decisions: <path>` on the second line'
        }

        It 'decisions work without an ask tool (Copilot CLI)' {
            Get-Agent 'planner' | Should -Match '(?s)no ask tool.*marked `assumed`'
        }
    }

    Context 'slices are few' {

        It 'planner defaults to one slice and never splits by layer' {
            $text = Get-Agent 'planner'
            $text | Should -Match 'Default to one slice'
            $text | Should -Match 'never by layer'
            $text | Should -Not -Match '(?i)ceiling[^.]*six'
        }
    }

    Context 'planning is fast' {
        # The planner was the slowest stage: a top-tier model at high effort, copying
        # source into the plan, one lookup per turn, and a cold restart per request.

        It 'planner runs at medium effort' {
            Get-Agent 'planner' | Should -Match '(?m)^reasoning-effort: medium'
            $row = Read-SwarmDevTargetMap (Join-Path $script:RepoRoot 'install/targets.psv') | Where-Object Agent -eq 'planner'
            $row.ClaudeEffort | Should -Be 'medium'
            $row.CodexEffort  | Should -Be 'medium'
        }

        It 'planner batches its lookups' {
            Get-Agent 'planner' | Should -Match 'issue every independent search and read of a round together'
        }

        It 'planner writes a short plan without source code in it' {
            $text = Get-Agent 'planner'
            $text | Should -Match 'Never paste code into the plan'
            $text | Should -Match 'under 80 lines'
        }
    }

    Context 'reference code is fetched once' {

        It '<_> diffs a named reference once' -ForEach @('planner', 'Averroes', 'implementer') {
            Get-Agent $_ | Should -Match ([regex]::Escape('git diff HEAD...<ref>'))
        }

        It 'planner points slices at the reference bundle' {
            Get-Agent 'planner' | Should -Match '`Reference` section \*\*points to\*\* that bundle'
        }
    }

    Context 'Jira and user decisions do not stall the chain' {
        # A CLI session stopped 4 times with zero product code:
        # jira-mcp failed "requires authentication" at depth 2 but worked at depth 1;
        # the orchestrator could not ask the user; a slice gated on a DB rollback probe;
        # the plan held "TRAN34" open although source had TRN34.

        It 'planner reads Jira itself and never delegates it' {
            $text = Get-Agent 'planner'
            $text | Should -Match "(?m)^tools:.*'jira-mcp/\*'"
            $text | Should -Match 'Never delegate Jira'
        }

        It 'orchestrator sends Jira asks to ticket-groomer' {
            Get-Agent 'orchestrator' | Should -Match 'Jira asks to `ticket-groomer`'
        }

        It 'orchestrator asks the user to unblock a stage instead of stopping' {
            $text = Get-Agent 'orchestrator'
            $text | Should -Match "(?m)^tools:.*vscode/askQuestions"
            $text | Should -Match 'A stage blocked on the user'
            $text | Should -Not -Match 'never ask the user a clarifying question'
        }

        It 'planner never gates a slice on an unavailable environment' {
            Get-Agent 'planner' | Should -Match 'Never gate on a database, URL, browser, or credential'
        }

        It 'planner treats a near-match identifier as a typo' {
            Get-Agent 'planner' | Should -Match 'is a typo: plan against the match'
        }

        It 'implementer does not block on a missing environment' {
            Get-Agent 'implementer' | Should -Match 'never blocks a slice'
        }
    }

    Context 'implementer can verify in a browser' {
        # The user asked for Playwright verification, but the implementer's
        # tool list had no browser tools, so it reported "Playwright unavailable".

        It 'implementer has the Playwright MCP tools' {
            Get-Agent 'implementer' | Should -Match "(?m)^tools:.*'microsoft/playwright-mcp/\*'"
        }

        It 'implementer never persists credentials from a browser check' {
            Get-Agent 'implementer' | Should -Match 'never write them to files, plans, memory, or reports'
        }
    }
}

Describe 'prompt budgets' {
    # An agent's prompt is its fixed cost: sent on every invocation, resent on
    # every turn. Growth should be deliberate, so the budget is a ratchet.

    It 'no agent or skill prompt exceeds its token budget' {
        $repoRoot = Split-Path -Parent $PSScriptRoot
        & (Join-Path $repoRoot 'tools/Measure-PromptCost.ps1') -FailOnOver *> $null
        $LASTEXITCODE | Should -Be 0 -Because 'run ./tools/Measure-PromptCost.ps1 to see which file grew'
    }
}
