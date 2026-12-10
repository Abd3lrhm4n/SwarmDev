# Architecture

SwarmDev is a small multi-agent system for GitHub Copilot, Claude Code, and OpenAI Codex. A single **orchestrator** classifies each request and delegates to specialist agents, which draw on a shared **skills** library. Context is discovered once and flows forward verbatim; implementation runs as a loop of small, individually tested slices.

## Delegation model

```mermaid
flowchart TD
    U([User]) --> O[orchestrator<br/>router only]

    subgraph specialists
      A[Averroes<br/>read-only analysis]
      P[planner<br/>plans only]
      I[implementer<br/>edits one slice]
      T[unit-test-runner<br/>runs tests]
      FD[Feature Documentation<br/>docs + diagrams]
      PR[PR Reviewer<br/>Bitbucket PR + Jira review]
    end

    O -->|explain| A
    O -->|plan| P
    O -->|implement| P --> I
    I -.slice tests, in background.-> T
    O -.small change, fast path.-> I
    O -.pattern change, direct mode.-> I
    O -->|tests| T
    O -->|PR / reporting| A

    I -.CONTEXT REQUEST.-> O
    P -.CONTEXT REQUEST.-> O
    O -.services asks.-> A
    FD -.context.-> A

    A -. loads .-> S[(skills library)]
    I -. loads .-> S
    FD -. loads .-> S
    PR -. loads .-> S

    A -. reads .-> M[(/memories/repo/)]
    P -. reads .-> M
    I -. reads + writes .-> M
    T -. reads + writes .-> M
```

## Chains by intent

| User intent | Chain | Why |
| --- | --- | --- |
| Understand / explain code | `Averroes` | Read-only; no plan or edit needed. |
| Plan a change | `planner` → `Averroes` → `planner` | The planner names what it needs read, so discovery is targeted instead of broad. |
| Implement a change | `planner` → `Averroes` → `planner` → `[implementer ∥ unit-test-runner] × slices` → `unit-test-runner` | Each slice's tests run in the background while the next slice is written; one final run is authoritative. |
| Implement a change that mirrors an existing one | `implementer` (direct mode) | A named reference settles the design, so one call discovers, asks, implements, builds, and tests. |
| Implement a small, self-contained change | `implementer` (fast path) | A named target with one obvious local fix doesn't earn a planning round-trip. |
| Run / check tests | `unit-test-runner` | Isolated, non-destructive test execution. |
| PR description / read-only reporting | `Averroes` | Uses read-only terminal/search access. |
| Document a feature | `Feature Documentation` (→ `Averroes`) | Source-backed docs with diagrams. |
| Review a Bitbucket PR | `PR Reviewer` | Standalone: reads the PR and its Jira ticket, checks coverage and house rules, and posts comments only after approval. |

The fast path applies only when the request names its own target (file, symbol, or stack trace), the change is plainly local, and there is one obvious way to do it — no design choice, no new dependency, no schema/API/contract change. A fast-path change has no plan file and no slice loop, so the implementer verifies it itself.

**Direct mode** covers the larger, common case where the request points at an implementation to mirror — a branch, commit, endpoint, or sibling feature — inside one feature area and roughly 15 files or fewer. The reference settles most design questions, so a single `implementer` call diffs the reference once, asks any remaining product question in one batched round, implements, builds, and runs its own targeted tests. It was added after an "add an endpoint like the existing one" change of about ten files took 81 minutes through the full chain: 5 planner runs, 9 implementer runs, 18 `Averroes` runs, and 513 tool calls. Either mode reports back if the change outgrows it, and the orchestrator re-routes it through `planner` once; when unsure, the orchestrator picks the full chain.

**Why the specialist goes first.** Measured on one 102-minute session, an up-front broad `Averroes` round (3 calls, 4.6 min, 3.2M input tokens) was followed by two planner `CONTEXT REQUEST`s that re-asked for the same areas more narrowly. A cold `planner` call costs 20–50 s and under 0.2M tokens; an `Averroes` call costs 1.5–4 min and 0.3–1.2M. Letting the planner write the asks — seeded with the file and symbol names from the user's request — removes the broad round.

## Sliced execution

Discovering everything, planning everything, then editing everything has one failure mode that dominates all others: an assumption that turns out to be wrong is discovered *after* every file has already been touched. The fix is not to discover less — it is to commit less before checking.

- **`planner` emits slices, not a step list** — and as few as possible. Each slice leaves the tree compiling, names its files, and names the test that proves it. The default is **one** slice; a second only when an early slice tests a risky assumption the rest depends on. Slices split by risk, never by layer, with a ceiling of three — see [Slicing has a floor](#slicing-has-a-floor).
- **The orchestrator runs the loop**: `implementer(slice n)`, then `unit-test-runner(slice n)` **in the background, beside** `implementer(slice n+1)`, and after the last slice **one foreground runner pass** over every test the loop produced. Nothing depends on a background result: a `FAILED` or `BLOCKED` background run never stops or delays the loop. The final pass is authoritative; a failure there gets at most two implementer fix rounds, naming the slices the failing tests came from.
- **The runner is invoked only when there is something to prove.** A slice that adds no test and touches nothing an existing test covers is marked `verify: build-only` by the planner and confirmed by the implementer's `Tests added/changed: none` line — no runner. When several slices target the *same* test class, the names are carried forward to one run instead of one cold runner invocation per slice. Runs filter to exactly the named methods and let the framework execute them in parallel.
- **`implementer` implements exactly one slice per invocation** and leaves the tree compiling. If a slice boundary doesn't hold, it says so and the orchestrator takes the remainder back to `planner` once for a revision.
- **Discovery still happens once.** Slices share the same bundles, and each slice's `Reference` section points to the code its implementer mirrors — a line range, or the bundle holding a reference implementation's hunks, diffed once by `Averroes`. The plan never contains the code: having the planner write it out again made planning the slowest stage.

### Testing in the background

Tests for slice `n` run while slice `n+1` is being written:

- **Delegations are paired, not queued.** The orchestrator issues the runner and the next implementer in the same parallel batch (Copilot CLI: the runner starts in background mode). The test run overlaps implementation instead of sitting between slices.
- **Nothing waits on the result.** A background run is an early warning. Its `FAILED` or `BLOCKED` is recorded in the slice log and the loop carries on; the final foreground run decides. This is what stopped one loop before its last slice: a runner returned `BLOCKED` because a quiet `dotnet test` printed no summary (exit code 0), and the old rule stopped the loop on any `BLOCKED`. The runner now reruns such a command once with normal verbosity before it would report `BLOCKED` at all.
- **The shared tree is handled, not ignored.** A background runner never uses skip-build flags and builds into an isolated directory (`--artifacts-path` for .NET, `--target-dir` for Cargo, under the scratch or temp folder), so it cannot lock the binaries the implementer is building. A failure that looks like the concurrent edit is reported with a `may have raced a mid-edit tree` note, and a background failure that passes in the final run is reported as passing.
- **Implementers never overlap each other.** The only parallel pairing is one background runner beside one implementer.

## Sequential stages, parallel discovery

Chain **stages** are sequential — `planner` never drafts before its asks are answered, `implementer` never runs before the plan exists, and two implementers never overlap. The two places work runs in parallel are a background test run beside the next slice (above) and discovery while servicing a `CONTEXT REQUEST`, where `Averroes` may be fanned out:

- The orchestrator issues a block's asks as parallel `Averroes` calls when they cover **clearly independent** areas (two services, backend vs. frontend), each with its own narrow non-overlapping scope.
- `planner` and `implementer` batch their follow-up questions the same way when the questions are independent of each other.
- All parallel calls must return before the next stage begins; their bundles are concatenated in full, unedited.
- Fan-out is never used when one area's findings determine what to look for in another, and never for `planner` or `implementer`.

## Callbacks: nested agents cannot delegate

An agent running as a subagent **cannot spawn another subagent** — the delegate tool is only granted at the top level. So `planner` and `implementer` list sub-agents in their frontmatter, but those delegates exist only when the agent is invoked directly by the user; underneath the orchestrator they are unavailable. Both now have `search` and `read` for **targeted** lookups — a signature, a call site, the excerpt an edit lands on — so a callback is needed only for **broad** discovery (a feature across modules, git history). A blocked specialist escalates instead of delegating, and the orchestrator — the one agent that *is* top level — services the request:

```mermaid
sequenceDiagram
    participant O as orchestrator
    participant P as planner
    participant A as Averroes
    O->>P: request (no context yet)
    P-->>O: ## CONTEXT REQUEST (asks 1..n)
    O->>A: ask 1 (parallel with 2..n)
    A-->>O: bundle
    O->>P: Resume text + all bundles verbatim
    P-->>O: plan
```

- A `CONTEXT REQUEST` is never shown to the user — it is an internal callback, not a final answer.
- Each ask must stand alone, because whoever runs it sees only that line.
- The orchestrator re-invokes **the same agent** that asked, forwarding the `Resume:` text plus every prior and new bundle verbatim. A cold stage's first request is its discovery and is free; after that, two rounds per stage maximum (one for the planner); beyond that the planner writes the best plan it can with holes marked instead.
- Test execution never goes through a callback. Under a sliced plan the orchestrator runs tests itself (in the background, then once at the end), so the implementer only builds and reports its `build state`; in direct and fast-path modes the implementer runs its own targeted tests.
- What a specialist must **never** do when blocked is ask the user to paste code, or guess a path or signature it was never shown.

## The reply channel carries pointers, not payloads

An agent's reply is forwarded verbatim into the next agent's prompt and then resent on every turn that agent takes. A large bundle delivered through that channel is therefore not paid once — it is paid dozens of times, and it crowds out the context the agent actually needs. Instructing an agent to "be brief" does not survive contact with a large codebase. So the bundle does not travel through the reply at all:

> **Correction (2026-09-08):** earlier revisions of this document asserted a hard ~5,000-character truncation of subagent output. That was a misreading of the debug logs — 5,011 is the logger's own attribute-size limit, and `read_file`, `grep_search`, and terminal results are recorded at exactly the same length. There is no verified platform cap. The pointer-not-payload design below stands on its own economics and is unchanged.

- **`Averroes` writes the full bundle to `/memories/session/bundle-<topic>.md`** — every path, signature, excerpt, and gap, at whatever length the truth requires.
- **Its reply is a ≤ 3,000-character digest** whose *first line* is the memory path, so the pointer survives ahead of anything that might be lost.
- **`planner` does the same with the plan**: the full sliced plan goes to `/memories/session/plan-<topic>.md`, and its reply is an index — the `Plan:` path, then one line per slice. A plan resent on every turn of every downstream agent is the most expensive way to move text through the system.
- **`planner` and `implementer` read those files** via the memory tool before doing anything else, and before ever claiming they lack context. The reply channel carries a pointer, not the payload.
- **The orchestrator preserves every `Plan:`, `Decisions:`, and `Bundle:` line verbatim** and forwards it to every later delegation; when a stage re-asks for something already gathered, it re-points the stage at the file instead of re-running the scan. It cannot read memory itself — those paths are opaque strings it forwards.
- **Agents read memory by exact path, never by listing.** Each one opens the pointer files it was handed plus at most one or two `/memories/repo/` entries matching its task, and never lists `/memories/session/` or `/memories/repo/`. One run made 114 memory tool calls, mostly cold agents listing and re-reading the same folders.
- **User answers live in a decisions file.** `planner` (and `implementer` in direct mode) appends every question and answer to `decisions-<topic>.md` in the session folder the moment the answers arrive, and returns it as a `Decisions:` line. Cold re-invocations read it before asking anything; one run asked the same route question three times because each planner restart had forgotten the answer. In Copilot CLI the file lives in the `Scratch:` directory, and a subagent with no ask tool records its conservative choice there marked `assumed`.
- **The plan file's `## Slice Log` carries state between slices.** Each implementer invocation is cold, so it appends what it changed, what it verified, what it deviated on, and what the next slice must know — and reads the earlier entries before it starts.
- **Memory reads are targeted, not exhaustive.** Every agent reads only the `/memories/repo/` entries matching its task's area. Enumerating the folder and opening all of it was measured costing six unrelated file reads per cold slice invocation, paid again on every slice.

Session memory is scoped to the conversation and cleared when it ends, which makes it the natural scratch space for this.

## Slicing has a floor

Slices exist so a wrong assumption surfaces at slice 1 rather than after every file is edited. They are not free: each slice is a separate **cold** `implementer` invocation that re-reads the plan, the bundles, the memory entries, the skills, and the target file before it writes anything — eight to ten tool calls of pure re-orientation, paid once per slice rather than once per plan.

Measured on one task: five test methods in a single file, split into three slices, cost **1.08M input tokens**, of which slice 3 spent 406K to add a single test method. A later run split a ten-file "endpoint like the existing one" change by layer — lookups, repository, validator, handler, controller — into five slices, and spent its whole budget before reaching the controller. So `planner` now **defaults to one slice**, uses two only when an early slice tests an assumption the rest depends on, splits **by risk, never by layer**, and stops at three.

When slices do share a verification target, all but the last are marked `verify: build-only`, and the orchestrator carries the accumulated test names forward to run once at the end — one runner invocation instead of one per slice re-running a widening filter over the same class.

## Commands must not be able to hang the run

The VS Code terminal tool has been measured returning **17 minutes** after a `dotnet build` whose own reported compile time was **8.8 seconds** — the build had finished and the tool did not notice. The same stall has been seen on `git status`. One occurrence consumed 51% of a 33-minute session.

There is no fix available from inside the agent, so the system bounds the damage instead:

- **Every build, test, and terminal command carries an explicit `timeout`** — 3 minutes for builds, 5 for test runs, 1 for read-only inspection. A stall then costs a bounded retry rather than the whole run.
- **A timed-out command is retried once.** If the identical command then completes in seconds, it was a stall, not a failure, and the agent says so rather than reporting a phantom build break.
- **Verification builds run quiet** — `--nologo -v q -clp:ErrorsOnly` and its per-stack equivalents. A large project's warnings from files nobody touched otherwise enter context and are resent on every subsequent turn.

## Scan discipline

Discovery cost is dominated by *re-*discovery. Measured on one task in one repository: a disciplined scan answered the question in 27 searches and 24 reads with no redundant reads, while an undisciplined one spent 385 calls — 155 reads across 50 files, re-opening the same six files 9 to 12 times each. Three mechanisms keep the system on the first curve:

- **The `code-scanning` skill**, which `Averroes` loads on *every* invocation before its first tool call. Search to locate, read to confirm, never read to explore: list the open questions first, batch symbol lookups with regex alternation, scope every search to a module, read bounded line ranges around the hit, and follow references instead of crawling directories.
- **The scan ledger** at `/memories/session/scan-index.md` — path, line range, one-line finding, and the bundle it fed, plus fruitless searches so they are not repeated. Every call reads it before scanning and appends to it after. Because `Averroes` calls are stateless and often parallel, this is the only memory they share.
- **The read-deduplication hook**, which enforces what the skill asks for. A single `PreToolUse` hook on `read_file` both decides and records: it denies a read already covered by a recorded region at the same file timestamp, returning the reason as context, and otherwise allows the read and records path, range, and timestamp before it happens. A file that changed since it was recorded is always readable again, so an implementer can re-read what it just edited, and the same region is never denied twice so no agent can deadlock against the ledger. Installed to `~/.copilot/hooks/` for the Copilot target.

  It is deliberately a **single** registration, and a **native binary** (`hooks/scan-ledger`, Rust). VS Code ignores the `matcher` field and fires every registered hook on every tool call, so the hook's startup is paid on *every* tool call in the session. The original PowerShell hook paid ~2.9s of interpreter startup each time; in one 513-tool-call session it deduplicated 4 reads out of 85 while costing up to ~25 minutes of latency. The Rust binary starts in milliseconds, exits immediately for any tool other than `read_file`, and serializes ledger access with an OS file lock that is released even if the process dies. The installer builds it with `cargo` and skips the hook with a warning when Rust is not installed.

## Return path

Output flows back up as strictly as it flows down:

- Each specialist writes a **self-contained** report — an `Averroes` bundle ends with a `Gaps` section, a plan names concrete files and symbols, an implementer report names its slice and includes the verbatim test result.
- The orchestrator precedes its output with a one-line chain trace (e.g. `Chain: (Averroes + Averroes) → planner → implementer`). For a slice loop or direct mode it traces `[implementer ∥ unit-test-runner] × n → unit-test-runner`, emits a slice log table — slice, status, files, tests, runner result — and then only the **last** implementer report verbatim, plus every deviation or outstanding-work line from earlier ones. Reprinting every report verbatim grew the orchestrator's own context with each slice, and it is resent on every orchestrator turn. For any other chain it returns the final agent's response verbatim.
- Intermediate output is forwarded to the next stage, not reprinted to the user.
- A failed stage stops the chain: its response is printed verbatim with the failing stage — and slice — named. No silent retries and no substituted answer. Background test results are the one exception: they never stop the loop, because the final foreground run decides.
- The orchestrator never asks the user before delegating — it has no code access. Specialists clarify first: `planner` batches its open questions into a single round via `vscode/askQuestions` rather than assuming an interpretation. Only when a stage comes back blocked on a user decision does the orchestrator ask, once, and resume that stage.

## Repository memory

`/memories/repo/` is the system's durable, workspace-scoped knowledge, so verified facts are learned once rather than rediscovered every chain.

| Agent | Reads | Writes |
| --- | --- | --- |
| `Averroes` | Before scanning — skips rediscovering recorded structure and conventions | — |
| `planner` | Before planning — conventions, decisions, constraints | — |
| `implementer` | Before implementing | Verified build/lint/format commands, layout facts, conventions, gotchas that cost a retry |
| `unit-test-runner` | Before detecting a toolchain | The resolved test command and filter syntax, after it executes successfully |

Only personally verified facts are recorded — never plans, narratives, opinions, run results, or secrets. Source always overrides memory, and a wrong entry is corrected rather than worked around.

## Design principles

- **Single responsibility per agent.** The router routes, the analyzer analyzes, the planner plans, the implementer edits, the test-runner tests. No agent crosses its boundary.
- **Read/write separation.** `Averroes`, `planner`, `unit-test-runner`, `Feature Documentation`, and `PR Reviewer` never modify source (`PR Reviewer` writes only `git fetch` refs, a temp export folder, and user-approved PR comments). Only `implementer` has `edit`/`execute` write capability. `Averroes` holds terminal and task tools for navigation and inspection only — no mutating commands, no builds, no tests.
- **Context flows forward, once.** Each agent forwards its full output to the next; downstream agents must not re-discover what they were handed. This keeps chains fast and cheap. Because a reply is resent on every turn of the agent that receives it, the substance travels through `/memories/session/` and the reply carries the pointer.
- **Stages are earned, not mandatory.** A stage that cannot change the outcome is skipped: a small, self-contained change with a named target goes `Averroes` → `implementer`, and `implementer` escalates to `planner` if it proves bigger than described.
- **Discovery runs on the cheapest model that can do it.** Reading source is `Averroes`'s job, on a cheap model, and the expensive downstream agents are denied the tools to duplicate it — `planner` has no `read` and no `search` at all, and `implementer` has `read` (an edit needs exact current text) but no `search`. The restriction is enforced by tool availability rather than by instruction, because a model that *can* re-scan eventually will. The cost of the block is paid by `Averroes`: bundles carry exact paths and verbatim excerpts, since a path it omits is one the caller cannot go find.
- **Gaps are stated, not guessed.** Every context bundle ends with what could *not* be determined — and names the file or symbol a follow-up should target — so the next agent issues one narrow `Averroes` call instead of stalling or assuming.
- **Tests are delegated, never inline.** `planner` and `implementer` never run test commands themselves while `unit-test-runner` is reachable — they call it and consume its report. The implementer passes a **build state** so the runner can skip a rebuild it just did, and runs tests directly only when nesting puts the runner out of reach.
- **Verified facts are remembered.** Build and test commands, layout, and conventions are written to `/memories/repo/` once and reused.
- **Traceability.** Every response starts with `**[Agent: <name>]**`, and the orchestrator prefixes a chain trace, so nested delegation is visible end to end.
- **Skills are shared, on-demand knowledge.** Agents load a skill only when a request maps to its domain, keeping base prompts lean. [skills.md](skills.md) holds the authoritative skill → agent ownership map.

## Models

Models are platform specific — a Claude model cannot run on Codex and an OpenAI model cannot run on Claude Code — so each agent gets one model per install target.

The VS Code Copilot frontmatter is the canonical definition. Claude Code and Codex equivalents (model, tools, reasoning effort, sandbox) are declared per agent in `install/targets.psv` and applied by the install scripts. The models the interactive picker offers per platform are listed in `install/models.psv`.

### Tiers

Every row in `install/targets.psv` carries a recommended **tier**, and the shipped defaults follow it:

| Tier | Agents | Rationale |
| --- | --- | --- |
| `low` | `orchestrator`, `Averroes`, `unit-test-runner` | Routing, code lookups and test runs are mechanical and high-volume; speed and cost beat depth. |
| `medium` | `implementer`, `Feature Documentation` | Following a plan and writing docs needs accuracy, not maximum reasoning. |
| `high` | `planner`, `PR Reviewer` | Plan quality compounds across the rest of the chain, and a review must catch subtle logic and coverage gaps, so this is where reasoning pays off. |

On Claude Code and Codex each row also sets an effort level.

The installer asks for a model per agent per target when run from a terminal; the prompt shows each agent's tier and preselects the current value. Otherwise edit `install/targets.psv` and re-run install.

## Extending the system

- **Add an agent:** create `agents/<name>.agent.md` with frontmatter (`name`, `description`, `tools`, `agents`, `model`, `argument-hint`), add a matching row to `install/targets.psv` (including its recommended tier) so it can be installed for Claude Code and Codex, reference it from the `agents` list of any agent that should call it, and re-run install.
- **Write a prompt for one platform:** create `platforms/<target>/<same file name>.agent.md`. It replaces the prompt and description there; models and tools still come from `targets.psv`. Agents without one get `platforms/<target>/_preamble.md` in front of the canonical prompt.
- **Add a skill:** create `skills/<name>/SKILL.md` with `name` + `description` frontmatter, add it to the ownership map in [skills.md](skills.md), then reference it in the relevant agent's "Skill awareness" section.
- **Retarget for a new stack:** `unit-test-runner` auto-detects common toolchains and records what worked to `/memories/repo/`; you can also pre-seed a documented test command there for deterministic selection. Extend the implementation skills (`query-patterns`, `oop-best-practices`, `dotnet9-csharp13`, `python-best-practices`, `typescript-best-practices`, `angular-ngrx-structure`, `angular-ngrx-best-practices`, `react-best-practices`, `react-redux-best-practices`, `rails-best-practices`) or add your own to match your language and tooling.
