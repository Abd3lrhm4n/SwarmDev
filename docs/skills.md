# Skills Reference

Skills are reusable instruction modules stored as `skills/<name>/SKILL.md`. Each has YAML frontmatter (`name`, `description`, and optionally `user-invocable` / `disable-model-invocation`) followed by the instructions the agent loads on demand. They follow the [Agent Skills](https://agentskills.io) standard and install unchanged to `~/.copilot/skills/`, `~/.claude/skills/`, or `~/.agents/skills/`.

Agents load a skill when a request maps to its domain. **This page is the authoritative skill → agent ownership map** — the "Skill awareness" section inside each agent file is a copy of its column here. When they disagree, this table wins; update both when you add or move a skill.

---

## Ownership map

| Skill | Averroes | planner | implementer | unit-test-runner | Feature Documentation | PR Reviewer | ticket-groomer |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| `code-scanning` | **always** | — | — | — | yes | — | — |
| `feature-discovery` | yes | — | — | — | required | — | — |
| `architecture-analysis` | yes | — | — | — | required | — | — |
| `architecture-code-reviewer` | yes | — | — | — | on request | — | — |
| `api-documentation` | yes | — | yes | — | required | — | — |
| `diagram-generator` | yes | — | yes | — | required | — | — |
| `confluence-formatter` | yes | — | — | — | required | — | — |
| `confluence-api-doc` | yes | — | yes | — | — | — | — |
| `pr-description` | yes | — | — | — | — | — | — |
| `bitbucket-pr` | — | — | — | — | — | **required** | — |
| `pr-review-rules` | — | — | — | — | — | **required** | — |
| `query-patterns` | — | — | yes | — | — | when touched | — |
| `dotnet9-csharp13` | — | — | yes | — | — | when touched | — |
| `fluid-templates` | — | — | when touched | — | — | when touched | — |
| `python-best-practices` | on request | — | yes | — | — | — | — |
| `typescript-best-practices` | on request | — | yes | — | — | when touched | — |
| `angular-ngrx-structure` | yes | — | yes | — | when Angular/NgRx | when touched | — |
| `angular-ngrx-best-practices` | on request | — | yes | — | — | when touched | — |
| `react-best-practices` | on request | — | yes | — | — | — | — |
| `react-redux-best-practices` | on request | — | yes | — | — | — | — |
| `rails-best-practices` | on request | — | yes | — | — | — | — |
| `oop-best-practices` | on request | — | yes | — | — | when touched | — |
| `grooming-report` | — | — | — | — | — | — | **required** |
| `project-knowledge-memory` | — | — | — | — | — | — | **required** |
| `jira-analysis` | — | — | — | — | — | — | required |
| `code-and-pr-investigation` | — | — | — | — | — | — | required |
| `database-review` | — | — | — | — | — | — | when data is touched |
| `technical-feasibility` | — | — | — | — | — | — | required |
| `ui-ux-review` | — | — | — | — | — | — | when frontend is touched |
| `ticket-comparison` | — | — | — | — | — | — | when comparing tickets |

`orchestrator` loads no skills — it only routes. `planner` and `unit-test-runner` intentionally own none: the planner works from the context bundle it is handed, and the runner works from detected or remembered test commands. **always** means `Averroes` loads `code-scanning` on every invocation before its first tool call, not just when a request seems to call for it. **on request** means `Averroes` loads the skill only when explicitly asked to review or critique code, and cites it as the standard behind each observation — never as an unsolicited suggestion. A convention recorded in `/memories/repo/` overrides a skill's default.

---

## Documentation & analysis skills

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `code-scanning` | Efficient discovery discipline: search before reading, batch symbol lookups with regex alternation, scope every search, read bounded line ranges, and keep a `/memories/session/scan-index.md` ledger so no region is scanned twice. | Averroes (always), Feature Documentation |
| `feature-discovery` | Builds a complete, source-backed inventory of files/elements for a bounded feature — services, handlers, validators, repositories, models, DTOs, events, jobs, SQL, config, integrations. Gathers facts only. | Feature Documentation, Averroes |
| `architecture-analysis` | From a verified inventory, determines layers, responsibilities, dependencies, patterns, execution flow, business rules, security, validation, and error handling. | Feature Documentation, Averroes |
| `architecture-code-reviewer` | Flags source-backed architectural risks: tight coupling, layering violations, reliability gaps, security concerns, tech debt. Findings are separate from factual docs. | Feature Documentation (on request), Averroes |
| `api-documentation` | Extracts routes, HTTP methods, auth/authz, request/response models, validation, status codes, error responses, and endpoint execution flow. | Averroes, implementer, Feature Documentation |
| `diagram-generator` | Generates valid Mermaid diagrams (context, container, component, sequence, activity, state, ER, dependency) from verified relationships only. | Averroes, implementer, Feature Documentation |
| `confluence-api-doc` | Produces Confluence-ready docs for a single endpoint using a fixed internal template. **Project-tailored — customize the template for your team.** | Averroes, implementer |
| `confluence-formatter` | Assembles discovery, analysis, API docs, flows, and diagrams into one polished Confluence-ready Markdown page. | Feature Documentation, Averroes |

## Writing & workflow skills

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `pr-description` | Generates structured PR descriptions (title, summary, bullet change list) from git history. | Averroes |
| `bitbucket-pr` | Bitbucket Cloud PR access: parse the URL, authenticate from env vars, fetch metadata/diffstat/diff/comments, read files at the source commit via a local clone without touching the working tree, extract Jira keys, and post de-duplicated inline or summary comments. | PR Reviewer |
| `pr-review-rules` | House review rules R1–R7: whitespace/format noise, Prettier for Angular files, translation key ≈ value, missing `.ConfigureAwait(false)`, forbidden project references, unit tests for public methods in modern .NET, naming. Supply a project profile for project-specific checks. | PR Reviewer |

## Implementation skills (generalized)

The implementer loads **every** skill that applies to the code being written — a language skill, plus its framework skill, plus any cross-cutting skill.

### Cross-cutting

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `query-patterns` | Language/ORM-agnostic data-access best practices: avoid N+1, project only needed columns, bound result sets, push work to the DB, parameterize input, transaction hygiene, async/connection correctness. | implementer |
| `oop-best-practices` | Language-agnostic object-oriented design: SOLID, composition over inheritance, encapsulation, cohesion/coupling, interface design, immutability, DI, error modeling, common OO smells. | implementer |

### Language / runtime

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `dotnet9-csharp13` | Modern C# 13 / .NET 9 idioms: primary constructors, collection expressions, records, pattern matching, nullable reference types, async best practices, current BCL APIs. | implementer |
| `python-best-practices` | Modern Python 3.11+: typing, dataclasses, pathlib, comprehensions, context managers, error handling and logging, async, packaging, pytest conventions. | implementer |
| `typescript-best-practices` | Strict TypeScript: compiler baseline, `type` vs `interface`, discriminated unions, generics, narrowing, no `any`/casts, null safety, async and module hygiene. | implementer |
| `rails-best-practices` | Ruby on Rails: thin RESTful controllers, ActiveRecord and callback discipline, strong parameters, migrations, service objects, jobs, caching, security, test conventions. | implementer |

### Template authoring

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `fluid-templates` | Writes and validates Fluid Liquid templates against parser behavior, host configuration and rendering expectations. | implementer |

### Frontend frameworks

Load these **together with** `typescript-best-practices`.

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `angular-ngrx-structure` | Discover an Angular/NgRx application's layout, store registration and state flow from its own source and conventions. | Averroes, implementer, Feature Documentation |
| `angular-ngrx-best-practices` | NgRx slice design (`createFeature`, `createActionGroup`, entity adapters), reducer purity, selector composition, effect operator choice and error handling, standalone components, OnPush, RxJS hygiene, store testing. | implementer |
| `react-best-practices` | Modern React: composition, state colocation, effect discipline, keys, controlled inputs, context boundaries, data fetching, performance, accessibility, RTL testing. | implementer |
| `react-redux-best-practices` | Redux Toolkit: `createSlice`/`configureStore`, immutability rules, entity adapters, typed hooks, memoized selectors, RTK Query vs `createAsyncThunk`, listener middleware, store testing. | implementer |

---

## Customization notes

- The implementation skills are written generically so they aren't tied to any one project. Extend them with your own stack's conventions; project-specific rules take precedence.
- `angular-ngrx-structure` discovers the actual project layout rather than assuming a specific store structure.
- `confluence-api-doc` ships a fixed internal template — customize it to match your team's documentation format.
- `unit-test-runner` auto-detects the test toolchain and records the resolved command to `/memories/repo/` after a successful run, so later runs skip detection. You can also pre-seed a documented test command there to make target selection deterministic from the start.
- To add or move a skill: create/edit `skills/<name>/SKILL.md`, update the **Ownership map** above, update the matching agent's "Skill awareness" section, then re-run the install script to sync it to the installed skills directory.

## Ticket grooming skills

| Skill | What it does | Primary consumer |
| --- | --- | --- |
| `grooming-report` | Defines the grooming report structure, evidence labels and severity rules. | ticket-groomer |
| `project-knowledge-memory` | Guides reading and maintaining configured project and ticket knowledge. | ticket-groomer |
| `jira-analysis` | Extracts documented requirements, linked issues, dependencies and open questions. | ticket-groomer |
| `code-and-pr-investigation` | Investigates current implementation, linked PRs and relevant repository history. | ticket-groomer |
| `database-review` | Reviews schema, data placement, relationships and migration risk. | ticket-groomer |
| `technical-feasibility` | Assesses framework fit, performance, scale and architectural feasibility. | ticket-groomer |
| `ui-ux-review` | Reviews existing UI workflows and ticket UX using the available browser tooling. | ticket-groomer |
| `ticket-comparison` | Finds overlap, conflicts, dependencies and sequencing across tickets. | ticket-groomer |
