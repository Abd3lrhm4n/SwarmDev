# SwarmDev

**SwarmDev** is a portable collection of **custom agents** and **skills** built around an orchestrator that routes each request to the right specialist. Drop it into any machine, run one install script, and get a coordinated multi-agent workflow for understanding, planning, implementing, testing, and documenting code.

It installs to **GitHub Copilot (VS Code)**, **Claude Code**, and **OpenAI Codex** from a single source of truth.

> The name reflects the design: an `orchestrator` conducts a small ensemble of specialist agents, each of which can draw on a shared library of reusable skills.

---

## What's inside

### Agents (`agents/`)

| Agent | Role | Delegates to |
| --- | --- | --- |
| `orchestrator` | Pure router — classifies a request, delegates to a specialist or a sequential chain, and drives the slice-by-slice implement/test loop. Writes no code itself. | Averroes, planner, implementer, unit-test-runner |
| `Averroes` | Read-only code analysis: structure, dependencies, patterns, quality. Never edits. | — |
| `planner` | Produces implementation plans from gathered context, split into ordered, individually testable slices. Never edits code. | Averroes, unit-test-runner |
| `implementer` | Writes and modifies code — one plan slice per invocation, or a whole change in direct/fast-path mode — tracking work with a todo list. | planner, Averroes, unit-test-runner |
| `unit-test-runner` | Runs the narrowest relevant unit tests and reports pass/fail. Never edits. | — |
| `Feature Documentation` | Produces source-backed, Confluence-ready feature docs with diagrams. | Averroes |
| `PR Reviewer` | Reviews a Bitbucket PR against its Jira ticket and the house rules; posts comments only after approval. | — |
| `ticket-groomer` | Investigates and assesses Jira tickets against the project's actual implementation and architecture. | — |

### Skills (`skills/`)

| Skill | Purpose |
| --- | --- |
| `feature-discovery` | Inventory all source files/elements for a feature. |
| `architecture-analysis` | Determine layers, responsibilities, dependencies, patterns. |
| `architecture-code-reviewer` | Flag architectural risks, coupling, and tech debt. |
| `api-documentation` | Extract endpoint routes, models, auth, and flows. |
| `confluence-api-doc` | Produce Confluence-ready single-endpoint docs. |
| `confluence-formatter` | Assemble a full Confluence feature page. |
| `diagram-generator` | Generate Mermaid diagrams from verified source relationships. |
| `pr-description` | Generate structured PR descriptions from git history. |
| `bitbucket-pr` | Fetch a Bitbucket Cloud PR, read files at its source commit, find the Jira key, post comments. |
| `pr-review-rules` | House review rules: formatting/Prettier, translation keys, `ConfigureAwait`, dependencies, unit tests, naming. |
| `query-patterns` | Efficient, safe data-access patterns for any ORM/DB (generalized). |
| `oop-best-practices` | Language-agnostic OO design: SOLID, composition, encapsulation, smells. |
| `dotnet9-csharp13` | Modern C# 13 / .NET 9 idioms for implementation and review. |
| `python-best-practices` | Idiomatic Python 3.11+: typing, dataclasses, async, errors, pytest. |
| `typescript-best-practices` | Strict TypeScript: unions, narrowing, no `any`, async and module hygiene. |
| `angular-ngrx-structure` | Navigate an Angular/NgRx codebase and trace state flow. |
| `angular-ngrx-best-practices` | NgRx slices, selectors, effects, standalone components, OnPush. |
| `react-best-practices` | Hooks, state colocation, effect discipline, performance, a11y. |
| `react-redux-best-practices` | Redux Toolkit slices, typed hooks, selectors, RTK Query. |
| `rails-best-practices` | Thin controllers, ActiveRecord discipline, migrations, jobs, security. |
| `grooming-report`, `jira-analysis`, `ticket-comparison` | Analyze and report on ticket requirements and relationships. |
| `code-and-pr-investigation`, `database-review`, `technical-feasibility`, `ui-ux-review`, `project-knowledge-memory` | Investigate implementation, data, feasibility, UI, and configured project knowledge. |

See [docs/agents.md](docs/agents.md) and [docs/skills.md](docs/skills.md) for full detail, and [docs/architecture.md](docs/architecture.md) for how they fit together.

---

## How it works

```mermaid
flowchart TD
    U([User request]) --> O[orchestrator]
    O -->|understand / explain| A[Averroes]
    O -->|plan| P[planner]
    O -->|implement| P
    O -->|implement: slice n| I[implementer]
    O -->|"tests for slice n (background, beside slice n+1)"| T[unit-test-runner]
    O -->|direct mode / fast path| I
    O -->|run tests| T
    O -->|PR / read-only reporting| A

    P -.broad discovery.-> A
    P -.baseline tests.-> T
    I -.broad discovery.-> A
    I -.slice revision.-> P

    A -. uses .-> S[(skills)]
    I -. uses .-> S
    FD[Feature Documentation] -. uses .-> S
    FD -. context .-> A
```

The `orchestrator` never does the work itself — it forwards the request (and every `Plan:`, `Decisions:`, and `Bundle:` pointer) down a chain so context is never re-discovered. A change that mirrors an existing implementation goes to `implementer` in **direct mode**, one call that discovers, implements, and tests. Anything larger is planned into as few slices as possible (one by default); each slice's tests run **in the background while the next slice is written**, nothing waits on them, and one final test run over everything decides.

---

## Installation

Agents are authored once in [agents/](agents) as VS Code Copilot `*.agent.md` files. The install scripts translate them into each platform's native format and copy the skills unchanged. Prompts written specifically for one platform live in [platforms/](platforms) and win over `agents/` there.

| Target | Agents | Skills |
| --- | --- | --- |
| `copilot` | `~/.copilot/agents/<name>.agent.md` | `~/.copilot/skills/<skill>/` |
| `claude` | `~/.claude/agents/<name>.md` | `~/.claude/skills/<skill>/` |
| `codex` | `~/.codex/agents/<name>.toml` | `~/.agents/skills/<skill>/` |

Skills follow the [Agent Skills](https://agentskills.io) `SKILL.md` standard, so the same folder works on all three. Agents differ per platform, so the installer rewrites frontmatter, tool names, models, and cross-agent references — see [Platform support](#platform-support).

For the `copilot` target, `install.ps1` also builds and installs the read-deduplication hook, a small Rust binary (`hooks/scan-ledger`). It needs [Rust](https://rustup.rs) (`cargo`); without it the installer skips the hook with a warning and everything else installs normally.

### Windows (PowerShell)

```powershell
git clone <your-repo-url> SwarmDev
cd SwarmDev
./install/install.ps1                    # asks which tool, then a model per agent
./install/install.ps1 -Target claude     # Claude Code; asks for the models
./install/install.ps1 -Target all -Defaults      # everything, no questions
./install/install.ps1 -Target claude -DryRun
```

### macOS / Linux (Bash)

```bash
git clone <your-repo-url> SwarmDev
cd SwarmDev
chmod +x install/install.sh
./install/install.sh                     # asks which tool, then a model per agent
./install/install.sh --target claude     # Claude Code; asks for the models
./install/install.sh --target all --defaults     # everything, no questions
./install/install.sh --target claude --dry-run
```

Then reload/restart the client so it picks up the new agents and skills.
Previously installed agents and skills under their old names are not removed automatically; remove those manually after confirming their contents.

### Options

| PowerShell | Bash | Effect |
| --- | --- | --- |
| `-Target <t>` | `--target <t>` | `copilot`, `claude`, `codex`, or `all`. Asked for when omitted; `copilot` if nothing can be asked. |
| `-Interactive` | `--interactive` | Ask for models even when input is piped. |
| `-Defaults` | `--defaults` | Ask nothing; use the recommended model for every agent. |
| `-Destination <dir>` | `--dest <dir>` | Install into a custom root instead of the target's default. Requires a single target. |
| `-SkillsDestination <dir>` | `--skills-dest <dir>` | Install skills into a custom directory. Requires a single target. |
| `-DryRun` | `--dry-run` | Show what would change without writing. |
| `-NoClobber` | `--no-clobber` | Skip items that already exist. |

### Uninstall

```powershell
./install/uninstall.ps1 -Target all      # -DryRun to preview
```

```bash
./install/uninstall.sh --target all      # --dry-run to preview
```

Uninstall removes only the agents and skills this repo ships, under the same per-platform names the installer wrote; anything else is left alone.

---

## Choosing models

Models are **platform specific** — a Claude model can't run on Codex and an OpenAI model can't run on Claude Code — so every agent gets one model per target. Two ways to set them:

- **At install time.** Run from a terminal, the installer asks once per agent, per selected target, listing only the models valid for that platform (with the effort level on Claude Code and Codex). Press Enter to keep the recommended default, or pick `other` to type a model name. `-Defaults` / `--defaults` skips the questions.
- **Declarative.** Edit [install/targets.psv](install/targets.psv) (the per-agent defaults) and re-run install. The models offered by the picker come from [install/models.psv](install/models.psv) — trim that file down to the models your account actually has.

### Tiers

Each agent carries a recommended **tier** in `targets.psv`, because the cheapest model that can do the job is usually the right one:

| Tier | Use it for | Why |
| --- | --- | --- |
| `low` | `orchestrator`, `Averroes`, `unit-test-runner` | Routing, code lookups, and running tests are mechanical and high-volume. Speed and cost matter more than depth. |
| `medium` | `implementer`, `Feature Documentation` | Day-to-day code writing and documentation: a balanced model follows a plan accurately without overthinking. |
| `high` | `planner` | Planning needs a strong model, but runs at medium effort: it settles the approach, and the implementer works out the detail. |

Defaults per platform:

| Agent | Tier | Copilot | Claude Code | Codex |
| --- | --- | --- | --- | --- |
| `orchestrator` | low | `MAI Code 2 (copilot)` | `haiku`, effort `medium` | `gpt-5.6-terra`, effort `low` |
| `Averroes` | low | `mai-code-1.1-flash` | `haiku`, effort `medium` | `gpt-5.6-terra`, effort `low` |
| `unit-test-runner` | low | `mai-code-1.1-flash` | `haiku`, effort `low` | `gpt-5.6-terra`, effort `low` |
| `implementer` | medium | `GPT-6.1 Terra (copilot)` | `sonnet`, effort `medium` | `gpt-5.6`, effort `medium` |
| `Feature Documentation` | medium | `Auto (copilot)` | `sonnet`, effort `medium` | `gpt-5.6`, effort `medium` |
| `planner` | high | `GPT-6.1 Sol (copilot)` | `opus`, effort `medium` | `gpt-5.6`, effort `medium` |
| `PR Reviewer` | high | `Auto (copilot)` | `opus`, effort `high` | `gpt-5.6`, effort `high` |
| `ticket-groomer` | high | `Auto (copilot)` | `opus`, effort `medium` | `gpt-5.6`, effort `high` |

Copilot model preferences are declared in the agent files and must be available
in your session. Reinstall the agents and restart the client after changing them.

On Claude Code and Codex each choice in the prompt sets both the model and its effort.

The picker preselects the current value: for Claude Code and Codex that is the `targets.psv` row, for Copilot it is the `model:` line already in the agent file.

---

## Platform support

The canonical agent definition lives in [agents/](agents). Per-platform models, tools, and sandboxes live in [install/targets.psv](install/targets.psv) — edit that file to retune any of them, then re-run install. The model choices the installer offers live in [install/models.psv](install/models.psv).

What the installer changes per target:

| | copilot | claude | codex |
| --- | --- | --- | --- |
| Format | `*.agent.md` (copied as-is) | Markdown + YAML frontmatter | TOML |
| Tool restriction | `tools:` groups | `tools:` (Claude tool names) | `sandbox_mode` |
| Model | `model:` list | `model:` + `effort:` | `model` + `model_reasoning_effort` |
| Delegation | `agents:` allowlist | `Agent` in `tools` | any custom agent |
| Prompts | `agents/` | `platforms/claude/`, else `agents/` + preamble | `agents/` + preamble |
| Entry point | `orchestrator` in the agent picker | `/swarmdev`, or `claude --agent orchestrator` | ask for the `orchestrator` agent |
| Agent names | `Averroes`, `Feature Documentation` | `averroes`, `feature-documentation` | `averroes`, `feature_documentation` |

Because each platform has its own naming rules, cross-agent references inside the prompt bodies are rewritten to match — on Codex, for example, `Averroes` becomes `averroes` and `unit-test-runner` becomes `unit_test_runner` everywhere they appear.

### Claude Code

`orchestrator`, `planner`, `implementer`, `Averroes`, and `unit-test-runner` have prompts of their own in [platforms/claude/](platforms/claude), about a quarter of the size of the Copilot ones. They drop what Claude Code does not need:

- **Run the orchestrator as the main conversation**, with `/swarmdev <request>` or `claude --agent orchestrator`. Only the main conversation can ask you questions. `/swarmdev` runs on your session's model; `--agent` uses the model chosen at install.
- **Agents are resumed, not restarted.** Answers, fixes, and later slices go to the same agent, which keeps what it already read.
- **No `CONTEXT REQUEST` round trips.** Agents can call `averroes` themselves.
- **Plans are files** in `.swarmdev/` in your project, which ignores itself in git.

The read-deduplication hook is not installed for Claude Code: it handles only Copilot's `read_file` tool.

**Known gaps.** Codex uses the Copilot prompts with a short preamble that maps the tools. Nested Claude Code agents and Codex have no per-agent delegation allowlist, so the prompts enforce it.

---

## Usage

Once installed and the window is reloaded, type `/swarmdev <request>` in Claude Code, or pick an agent in the Copilot Chat agent picker:

- Ask **`orchestrator`** for anything — it decides who handles it.
- Or call a specialist directly, e.g. **`Averroes`** to explain code, **`Feature Documentation`** to document a feature, **`PR Reviewer`** with a Bitbucket PR URL (set `BITBUCKET_EMAIL` + `BITBUCKET_API_TOKEN` first). To review every open PR automatically, see [docs/pr-review-automation.md](docs/pr-review-automation.md).

Every agent announces itself (`**[Agent: <name>]**`) so you can follow the delegation chain across nested calls.

---

## Customizing skills for your project

Some skills ship with sensible defaults but are meant to be tailored:

- The **implementation skills** (`query-patterns`, `oop-best-practices`, `dotnet9-csharp13`, `python-best-practices`, `typescript-best-practices`, `angular-ngrx-*`, `react-*`, `rails-best-practices`) are written generically. Edit them to match your stack, or add your own conventions — project-specific rules take precedence.
- **`angular-ngrx-structure`** describes the common Angular/NgRx layout. If your project organizes slices differently (Nx libraries, `+state/`, custom feature folders), update the map so agents navigate correctly.
- **`confluence-api-doc`** ships a fixed internal documentation template — adjust it to fit your team's format.
- **`unit-test-runner`** auto-detects common test toolchains (.NET, Jest/Vitest, pytest, Go, Maven/Gradle, Cargo, RSpec) and records the resolved command to `/memories/repo/` after a successful run, so later runs skip detection. You can also pre-seed your test command there to make target selection deterministic from the start.

Edit the file under `skills/<name>/SKILL.md` (or an agent under `agents/<name>.agent.md`), then re-run the install script to push your changes to `~/.copilot`.

---

## Testing

```powershell
./tests/run.ps1                 # whole suite, ~30 s, no model and no tokens
./tests/run.ps1 -Name Manifests -Detailed
./tests/run.ps1 -CI             # NUnit output to tests/results.xml
```

Requires Pester 5.5+: `Install-Module Pester -Scope CurrentUser -Force -SkipPublisherCheck`. The `ScanLedger` suite and the hook install tests build the Rust hook with `cargo` and are skipped when Rust is not installed.

Three deterministic suites:

| Suite | Covers |
| --- | --- |
| `ScanLedger` | The read-deduplication hook binary: dedup, span widening, session isolation, escape valves, startup latency, and that it always fails *open* — a hook that denied on error would wedge every agent |
| `Manifests` | Agent and skill frontmatter, delegate and skill cross-references, `targets.psv`/`models.psv` agreement, hook config, and the cost rules below |
| `Install` | Install and uninstall round-trips for copilot, claude, and codex into a temp directory — idempotence, `-DryRun`, `-NoClobber`, legacy hook removal, and that uninstall leaves files it did not write |

The `cost rules` block in `Manifests` is a regression guard. Each assertion maps to a measured failure: build and test commands must declare a timeout (a `dotnet build` whose own compile time was 8.8s once blocked the terminal tool for 17 minutes), verification builds must run quiet, the planner must keep its slicing floor and default to one slice, the orchestrator must defer duplicate test runs and never block on a background one, planner and implementer must be able to search, user answers must be recorded in a decisions file, memory must be read by exact path, and agents must not reintroduce the retracted claim that subagent output is capped at 5,000 characters.

### Measuring cost

Agent *judgement* cannot be unit tested, so it is measured instead.

```powershell
./tools/Measure-PromptCost.ps1          # fixed cost: every agent and skill prompt vs. its budget
./tools/Measure-Session.ps1 -Latest     # actual cost: tokens, time, and stalls from the debug logs
```

`Measure-PromptCost` is the cheaper of the two and runs inside the test suite. An agent's `.agent.md` *is* its system prompt — sent on every invocation and resent on every turn — so its size is multiplied before any work happens. Budgets live in `tools/prompt-budgets.psd1` as a ratchet: raise one only on purpose.

`Measure-Session` reads the JSONL logs Copilot Chat writes per session and reports per-agent tokens, the delegation timeline, hook overhead, and terminal commands that stalled. A command is flagged `Stall` when an identical one completed far faster in the same session — that is the terminal tool failing to notice completion, not the command slowing down. Pair it with a scenario budget to catch regressions:

```powershell
./tools/Measure-Session.ps1 -Latest -BudgetFile tests/scenarios/budgets.json -BudgetId add-tests-one-file
```

It exits non-zero when a limit is exceeded. Edit `tests/scenarios/budgets.json` to match your repository.

---

## Repository layout

```
SwarmDev/
├── agents/            # *.agent.md custom agent definitions
├── platforms/         # prompts written for one platform (Claude Code, Codex)
├── skills/            # <skill>/SKILL.md reusable skills
├── hooks/             # read-deduplication hook (Rust crate, Copilot)
├── automation/        # CI definitions (Bitbucket Pipelines PR review)
├── install/           # install / uninstall scripts (PowerShell + Bash)
├── tests/             # Pester suites + scenario cost budgets
├── tools/             # prompt and session cost measurement
├── docs/              # agents, skills, and architecture references
├── README.md
└── LICENSE
```

## License

See [LICENSE](LICENSE).
