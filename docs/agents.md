# Agents Reference

Each agent is a Markdown file with YAML frontmatter under `agents/`. The frontmatter declares the agent's `name`, `description`, allowed `tools`, callable sub-`agents`, `model` preference, and an `argument-hint`. This is the canonical, VS Code Copilot-shaped definition; the install scripts translate it into `~/.copilot/agents/`, `~/.claude/agents/`, or `~/.codex/agents/` depending on the chosen target. This page describes the Copilot behavior; the Claude Code versions in `platforms/claude/` are shorter and differ as described in the [README](../README.md#claude-code).

The `model` here is the Copilot default only. Claude Code and Codex models are set per agent in `install/targets.psv`, and the installer's `-Interactive` / `--interactive` flag lets you pick one per agent per platform — see [architecture.md](architecture.md#models) for the tier guidance (low for routing and tests, medium for implementation, high for planning).

Every agent begins its responses with `**[Agent: <name>]**` so you can trace the delegation chain across nested calls.

---

## orchestrator

**Role:** Pure router. Classifies the request and delegates to exactly one specialist, or runs a prescribed chain. Has only the `agent` tool — it cannot read files, run terminals, or search. Runs on a cheap, fast model (`mai-code-2-flash`): routing needs no deep reasoning, and the orchestrator's context grows with every report it collects.

**Routing rules:**

1. **Understand / explain** → `Averroes` only.
2. **Plan** → `planner` first, with no prior discovery; it returns a plan index.
3. **Implement** → the lightest mode that fits:
   - **Fast path** — a named target with one obvious local fix → `implementer` (`Mode: fast-path`).
   - **Direct mode** — a change that mirrors an implementation the request names (branch, commit, endpoint, sibling feature), in one feature area, roughly 15 files or fewer → `implementer` (`Mode: direct`), which discovers, asks, implements, builds, and tests in one call.
   - **Full chain** — otherwise: `planner` → a **slice loop** of `implementer` with `unit-test-runner` in the background → one final runner pass.
4. **Run tests** → `unit-test-runner` only.
5. **Read-only tooling / reporting** (PR descriptions, changelogs, git summaries) → `Averroes` only.
6. **Grooming** — only when the user explicitly asks → `ticket-groomer`.

**Pointer lines:** specialists return `Plan:`, `Decisions:`, and `Bundle:` lines; the orchestrator forwards every one verbatim to every later delegation. They are how a cold agent finds the plan, the user's recorded answers, and gathered context without listing directories.

**Slice loop:** for each slice the orchestrator invokes `implementer` with the pointer lines and that one slice, then reads its `Tests added/changed:` line. Named tests are run by `unit-test-runner` **in the background** — in the same parallel batch as the next slice's implementer (Copilot CLI: background mode) — and **nothing depends on that result**: a background `FAILED` or `BLOCKED` never stops or delays the loop. When a later slice verifies the same test class or file, the names are carried forward instead. After the last slice, **one foreground runner pass** over every name the loop produced is authoritative; a failure there gets at most two implementer fix rounds. Two implementers never run at once — the only parallel pairing is one background runner beside one implementer, and the runner builds into an isolated output so it cannot lock the implementer's binaries. See [architecture.md](architecture.md#sliced-execution).

**Callbacks:** a subagent cannot spawn another subagent, so a nested `planner` or `implementer` that needs *broad* discovery returns a `## CONTEXT REQUEST` block; targeted lookups they now do themselves with `search`/`read`. The orchestrator runs the asks against `Averroes` (or `unit-test-runner`) in one parallel batch, then re-invokes **the same agent** with the `Resume:` text and all results verbatim. A cold stage's first request is its discovery and doesn't count; after that, two rounds per stage maximum. See [architecture.md](architecture.md#callbacks-nested-agents-cannot-delegate).

**Return path:** a one-line chain trace (e.g. `Chain: planner → (Averroes + Averroes) → planner → [implementer ∥ runner] × 2 → runner`). For a slice loop or direct mode it emits a slice log table (slice, status, files, tests, runner result) and only the **last** implementer report verbatim, plus any deviation or outstanding-work lines from earlier ones — reprinting every report grew the orchestrator's own context with every slice. Otherwise it returns the final agent's response verbatim. The orchestrator never asks the user before delegating and cannot read memory. When a stage returns `INCOMPLETE` or `Blocked` on something only the user can settle (scope, contract, a near-miss identifier, an untestable risk, environment), it asks one round of at most four questions and re-invokes that stage with the `Answers:` — subagents in Copilot CLI have no ask tool, so without this every open question ended the run. Jira asks in a `CONTEXT REQUEST` go to `ticket-groomer` (retrieval only): `jira-mcp` sign-in is lost two levels deep in Copilot CLI.

---

## Averroes

**Role:** Read-only code analysis — structure, functionality, dependencies, patterns, and quality observations. Never edits, creates, or deletes files.

**Tools:** `vscode`, `read`, `search`, and terminal/task/notebook tools restricted to **navigation and inspection only** — listings, file reads, and read-only git commands (`log`, `diff`, `status`, `show`, `blame`). No mutating commands, no builds, no tests.

**Skill awareness:** `pr-description`, `feature-discovery`, `api-documentation`, `architecture-analysis`, `architecture-code-reviewer`, `confluence-api-doc`, `confluence-formatter`, `diagram-generator`, `angular-ngrx-structure` — plus the stack best-practice skills (`python-best-practices`, `typescript-best-practices`, `angular-ngrx-best-practices`, `react-best-practices`, `react-redux-best-practices`, `rails-best-practices`, `oop-best-practices`, `dotnet9-csharp13`, `query-patterns`) **only when explicitly asked to review or critique** code. See the ownership map in [skills.md](skills.md).

**Workflow:** Reads the `/memories/repo/` entries matching the area it was asked about — not the whole folder — to avoid rediscovering recorded facts, then reads actual source. Reports issues as observations, not fixes.

**Return contract:** when a *user* asks, it answers the question; when an *agent* asks, it returns a **context bundle** — file paths with line references, verbatim symbol signatures, verbatim source excerpts for regions the caller will likely change, conventions, constraints, and a mandatory **Gaps** section stating what could not be determined. `planner` and `implementer` only do narrow lookups of their own, so bundles must carry exact, complete paths — an omitted path costs the caller a lookup or a whole round. Safe to call in parallel; each call stays strictly inside its given scope.

**Reference implementations:** when the caller will mirror a branch, commit, or PR, it runs `git diff HEAD...<ref> --stat` and then `git diff HEAD...<ref> -- <paths>` **once**, and writes the hunks to `bundle-ref-<slug>.md`. The planner pastes them into each slice's `Reference` section, so no implementer fetches them again.

**Map-first for implementation work:** when the bundle feeds a plan that will be sliced, it goes **broad rather than deep** — every relevant path with a one-line role, entry points, registrations, conventions, and exact signatures, with verbatim excerpts only where an edit will obviously land. Regions that were mapped but not quoted are listed under `Gaps` with their line ranges, so a slice that needs one can request that single excerpt instead of paying for depth everywhere up front.

**Bundle handoff:** a reply is forwarded into the next agent's prompt and resent on every turn it takes, so a full bundle delivered that way is paid many times over. `Averroes` writes the full bundle to `/memories/session/bundle-<topic>.md` and replies with a ≤ 3,000-character digest whose first line is that path. Downstream agents read the file. It reads only the bundle paths its caller named and the scan index — it never lists `/memories/session/` to hunt for others — and only the `/memories/repo/` entries matching the area it was asked about rather than the whole folder.

---

## planner

**Role:** Produces implementation plans. Never edits code.

**Tools:** `vscode/memory`, `vscode/askQuestions`, `agent`, `web`, `todo`, `read`, `search`, `edit` (scratch files only), and the `jira-mcp` server (read-only: a named ticket's description, acceptance criteria, and comments feed Requirements). **Delegates to:** `Averroes`, `unit-test-runner`.

**Targeted reads, not scans:** planner has read-only `search` and `read` for **targeted** lookups — a signature, a call site, a registration — in about three rounds, each round's lookups issued together. Broad discovery (a feature across modules, git history and diffs) stays with `Averroes`, reached by delegation or, when nested, a `CONTEXT REQUEST`. Before this, planner had no code access at all, and every missing signature cost a full orchestrator → `Averroes` → planner round-trip; one 10-file change ran the planner five times. It starts every invocation cold — a prompt that *refers* to an earlier bundle without giving its path carries no context at all.

**Memory, exact paths only:** it reads the `Plan:`, `Decisions:`, and `Bundle:` files it was handed, plus at most one matching `/memories/repo/` entry. It never lists `/memories/session/` or `/memories/repo/` — one run made 114 memory tool calls doing that.

**Workflow:** reads its pointer files; if the request names a reference implementation (branch, commit, PR), its first discovery ask is a one-time `git diff HEAD...<ref>`, which each slice's `Reference` section points to; does targeted lookups itself and batches every broad ask into one `CONTEXT REQUEST`, seeding each ask with the names in the request; asks the user about remaining ambiguity; then writes a plan of under 80 lines with Requirements, Slices, Risks/Open Questions, and an empty Slice Log.

**Built for speed:** it runs at medium effort, never pastes source into the plan (writing it out was the slowest thing it did, and the implementer reads the code anyway), allows one discovery round plus one follow-up, and skips baseline tests unless asked.

**Slices, not a step list:** each slice leaves the tree compiling, names its files, names the test that verifies it, states what it depends on, and points in `Reference` to the bundle or `path:start-end` ranges its implementer should mirror.

**Slicing has a floor.** Each slice is a cold implementer invocation that spends about ten tool calls re-orienting before it writes anything. So the **default is one slice**; two only when an early slice tests a risky assumption the rest depends on. Slices are split **by risk, never by layer** — repository → validator → handler → controller is one slice, or at most two. The ceiling is three. Slices sharing a verification target are marked `verify: build-only` except the last.

**Plan handoff:** the full plan is written to `/memories/session/plan-<topic>.md` and the reply is an **index**: `Plan: <path>` on the first line, `Decisions: <path>` on the second when one exists, then one `Slice <n>: <title> — files: … — verify: …` line each, then Risks/Open Questions. When re-invoked to revise mid-run, it keeps completed slices and their log entries intact, renumbers only the remainder, and says where execution should resume.

**When delegates are unreachable** (i.e. whenever it runs under the orchestrator), it emits a `## CONTEXT REQUEST` — `Blocked`, numbered stand-alone `Asks`, and a `Resume` restatement — as its entire response, and the caller services it. It never asks the user to paste code, signatures, or a prior agent's output.

**Clarification and the decisions file:** undiscoverable intent — scope, contract, data mapping, conflicting requirements — goes to the user in a **single** `vscode/askQuestions` round of at most four option-backed questions. The answers are appended **immediately** to `decisions-<topic>.md` in the session folder (`/memories/session/` in VS Code, the `Scratch:` directory in Copilot CLI), whose path travels as the `Decisions:` line. Every cold re-invocation and every implementer reads that file first and never re-asks what it records — one run asked the same route question three times because each planner restart had forgotten the answer. Where no ask tool exists (Copilot CLI subagents) or the user doesn't answer, the conservative assumption is recorded there marked `assumed` and carried into Risks/Open Questions.

**Return contract:** the plan must stand alone — every step names concrete files and symbols it has seen. A path or signature never seen in a lookup, bundle, or memory is never stated in a plan. If no usable plan is possible, it says so instead of emitting a vague one.

---

## implementer

**Role:** Writes and modifies code — one slice of a plan, a direct-mode change, or a fast-path edit per invocation — tracking every step with the `todo` tool.

**Tools:** `vscode`, `execute`, `read`, `search`, `agent`, `edit`, `todo`, and the `microsoft/playwright-mcp` server (a browser check after a green build, when the request or plan asks for one; credentials are never persisted). **Delegates to:** `planner`, `Averroes`, `unit-test-runner`.

**Targeted search:** implementer can `search` and `read` for what its change touches and the pattern it mirrors — search first, bounded reads, never reading to "get oriented". Broad multi-module discovery is still an `Averroes` delegation (or a `CONTEXT REQUEST` when nested). Without search, implementers stopped mid-slice for lookups a single grep would have answered, each one a full round-trip through the orchestrator.

**Three modes:**
- **Slice** — invoked cold with a plan path and a slice number; reads the plan file and its `## Slice Log` first and implements **only** that slice. It builds but does not run tests: the orchestrator runs them, usually in the background while the next slice is written.
- **Direct** (`Mode: direct`) — no plan. For a change that mirrors a named implementation, it runs `git diff HEAD...<ref>` once, asks any open product question in one batched round (recorded in the decisions file), implements, builds, and runs its own targeted tests in a single call.
- **Fast path** (`Mode: fast-path`) — a small local change; implement, build, run the narrowest covering tests.

In direct or fast-path mode, a change that turns out to need an unsettled design decision, a new dependency, or edits across feature areas is reported as having outgrown its mode, and the orchestrator re-routes it through `planner` once.

**Slice Log write-back:** before returning from a slice, it appends a fixed-shape entry to the plan file — status, files changed, tests, what was verified, any deviation, and what the next slice must know. That file is the only state crossing between cold invocations.

**Workflow:** reads only the files named in its prompt — `Plan:`, `Decisions:`, `Bundle:` — and at most two matching `/memories/repo/` entries; it never lists the memory folders. A slice's `Reference` section points to the code it mirrors. Builds a todo list for its slice or change, implements in small steps, builds after a batch of changes, and marks each todo complete as it goes.

**Build discipline:** every build carries an explicit `timeout` (3 min) so a hung terminal costs a bounded retry instead of the run, and runs quiet (`--nologo -v q -clp:ErrorsOnly` and per-stack equivalents) so warnings from files nobody touched don't enter context and get resent every turn. Two builds per slice maximum.

**Tests:** in a slice it reports a `build state` (`fresh` / `stale`) and a `Tests added/changed:` line and runs nothing. In direct and fast-path modes it runs the exact tests it added or changed itself — one command, framework parallelism on, quiet output, 5-minute timeout — and treats "exit code 0 but no summary" as a reason to rerun once with normal verbosity, not as a failure.

**Memory writes:** after a successful task it records only personally verified facts — working build/test commands, project layout, required conventions, and gotchas that cost a retry. Never plans, narratives, opinions, or secrets.

**Return contract:** a self-contained report — the slice or mode and its status, what changed (files and symbols), why, the `build state` line, the `Tests added/changed:` line, the test command and result when it ran one, deviations with reasons, and anything outstanding. A slice boundary that did not hold is stated explicitly with the files it spilled into. Never reports success with a failing build/test or an unmarked todo.

**Skill awareness:** `dotnet9-csharp13`, `python-best-practices`, `typescript-best-practices`, `angular-ngrx-structure`, `angular-ngrx-best-practices`, `react-best-practices`, `react-redux-best-practices`, `rails-best-practices`, `oop-best-practices`, `query-patterns`, `api-documentation`, `confluence-api-doc`, `diagram-generator` — it detects the stack it is editing and loads **every** applicable skill (language + framework + cross-cutting), not just one. See the ownership map in [skills.md](skills.md). Conventions in `/memories/repo/` override skill defaults.

---

## unit-test-runner

**Role:** Runs the narrowest relevant unit tests and returns a compact PASSED/FAILED/BLOCKED report. Never edits files or fixes code. Not user-invocable — called by other agents.

**Tools:** `execute`, `read`, `search`, `vscode/memory`. **Delegates to:** none.

**Output:** Result, Test Run (command, target, slice number when supplied, counts, duration), Failures, Notes. It detects the test toolchain from evidence in order — caller-supplied command, then `/memories/repo/` and project docs, then manifest files (`*.csproj`, `package.json`, `pyproject.toml`, `go.mod`, `pom.xml`, `Cargo.toml`, etc.) — and picks the narrowest reliable target. No stack is hardcoded.

**Cost behavior:** honors the caller's `build state: fresh` by using skip-build/skip-restore flags (foreground runs only), passes an explicit `timeout` (5 min) on the test command and retries once on a stall before returning `BLOCKED`, keeps output narrow with the runner's quiet reporter flag, reads only the test-command entry in `/memories/repo/` rather than the whole folder, and records a successfully resolved test command back there so later runs skip detection entirely. An exit code of 0 with no test summary is treated as a reporting problem: it reruns once with normal verbosity before it would ever return `BLOCKED`. That false `BLOCKED` once stopped a slice loop before its last slice.

**Background runs:** with `Mode: background` an implementer is editing the same tree, so the runner never uses skip-build flags and builds into an isolated directory (`.NET --artifacts-path`, Cargo `--target-dir`, under the `Scratch:` directory or system temp) so it cannot lock the implementer's binaries. Failures that look like the concurrent edit are reported as `FAILED` with a `may have raced a mid-edit tree` note; the orchestrator's final foreground run is authoritative.

---

## Feature Documentation

**Role:** Produces source-backed, Confluence-ready feature documentation with Mermaid diagrams. Read-only; never invents architecture — unverifiable facts are written as **Not determined from source code.**

**Tools:** `read`, `search`, `agent`. **Delegates to:** `Averroes`.

**Required skills (in order):** `feature-discovery` → `architecture-analysis` → `diagram-generator` → `api-documentation` → `confluence-formatter`. Loads `architecture-code-reviewer` only when a review is requested, and `angular-ngrx-structure` when the target is an Angular/NgRx application. See the ownership map in [skills.md](skills.md).

**Output sections:** Feature Overview, Architecture Summary, Components, Request Flow, Database, APIs, Business Rules, Background Processing, External Systems, Configuration, Security, Error Handling, Diagrams, Extension Points, Risks, Assumptions, Source Reference.

---

## PR Reviewer

**Role:** Reviews a Bitbucket Cloud pull request from its URL. It reads the PR description and diff, pulls the linked Jira ticket (and its comments), and answers two questions: does the PR solve the ticket completely, and is the code mergeable under the team's standards? It never edits source, never approves or merges, and never touches Jira.

**Tools:** `read`, `search`, `execute` (for `curl.exe`/`git fetch`/`git show`/`npx prettier`/`dotnet format whitespace`, each with a timeout), `web`, `todo`, `vscode/askQuestions`, and the `jira-mcp` server. **Delegates to:** none.

**Credentials (environment variables only):** `BITBUCKET_EMAIL` + `BITBUCKET_API_TOKEN` (Atlassian API token), or `BITBUCKET_ACCESS_TOKEN` (workspace/repo access token). To post comments, the token needs `write:pullrequest:bitbucket`. Jira goes through the `jira-mcp` server; `JIRA_EMAIL` + `JIRA_API_TOKEN` is the REST fallback.

On Windows, the Bitbucket skill resolves those named variables from Process, User, then Machine scope before each request command. This handles stale VS Code environments without changing saved settings or exposing credentials. Fully exit and reopen VS Code after saving new environment variables.

**PR access:** convert the supplied browser URL to the authenticated `api.bitbucket.org/2.0/repositories/<workspace>/<repo>/pullrequests/<id>` endpoint before any Git discovery. No HTML/public-access probes or guessed PR refs. Missing REST credentials or access errors stop the review; an unauthenticated 404 does not establish that the PR URL is wrong. Windows commands use native PowerShell.

**Skills:** always `bitbucket-pr` and `pr-review-rules`. Per area it also loads `dotnet9-csharp13`, `oop-best-practices`, `query-patterns`, `typescript-best-practices`, `angular-ngrx-best-practices`, and `angular-ngrx-structure`.

**House rules (`pr-review-rules`):** R1 whitespace and formatting noise · R2 Prettier on Angular files · R3 translation key matches value · R4 missing `.ConfigureAwait(false)` · R5 forbidden project references · R6 unit tests for public methods in modern .NET projects (.NET Framework 4.8 is skipped) · R7 naming. Supply a project profile for project-specific paths, dependency rules, and exemptions.

**Output:** a PR header, a ticket-coverage table (Covered / Partial / Not covered / Cannot determine, each with evidence), scope creep, a findings table sorted by severity (blocker / major / minor / nit), the deterministic check results, and a verdict. It then asks whether to post blockers and majors inline, all findings, a summary comment only, or nothing.

**Posted comments:** concise issue and fix, without severity tags, rule IDs, agent headers, diagnostic counts, or tool-output explanations. Detailed evidence stays in the chat/CI report. Every new or updated comment ends with a separate paragraph: `Reviewed with GitHub Copilot` (before the hidden CI head marker).

**Claude Code / Codex:** the Jira MCP server is not in the generated tool list. Add it to the agent's `tools:` line yourself, or set `JIRA_EMAIL`/`JIRA_API_TOKEN` for the REST fallback. Codex sandboxes block network access by default, so allow network access for this agent.

**Automation:** a prompt that starts with `mode: unattended` switches to CI behavior. The agent never asks, skips drafts and heads it has already reviewed, posts blockers and majors inline plus one summary that it updates on later pushes, and ends with a `RESULT …` line. To run it on every open PR with Bitbucket Pipelines, see [pr-review-automation.md](pr-review-automation.md).
