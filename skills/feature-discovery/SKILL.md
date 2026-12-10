---
name: feature-discovery
description: "Discover all source files and implementation elements related to a software feature, project, folder, controller, endpoint, or entry point. Use for architecture documentation inventories covering services, handlers, validators, repositories, models, DTOs, events, jobs, SQL, configuration, and integrations."
user-invocable: true
disable-model-invocation: false
---

# Feature Discovery

Build a complete, source-backed inventory for a bounded feature. Discovery gathers facts; it does not infer architecture or recommend changes.

## Inputs

- Feature name, project, folder, file, symbol, endpoint, or entry point
- Repository or workspace boundary
- Any exclusions stated by the user

## Procedure

1. Resolve the initial anchor to concrete files and symbols.
2. Search exact names, route fragments, interfaces, model types, configuration keys, registration calls, table names, event names, and message types.
3. Follow references outward from entry points to directly invoked services, handlers, validators, repositories, clients, jobs, and side effects.
4. Follow registrations and implementations back to interfaces and selection logic.
5. Trace shared request, response, domain, persistence, and integration models only when a verified reference connects them to scope.
6. Inspect dependency registrations and cross-project type references written in implementation source code.
7. Search source migrations, ORM mappings, stored-procedure calls, and query expressions for verified database objects.
8. Search hosted-service, scheduler, queue, consumer, producer, and event registrations for background behavior.
9. Search configuration binding and options usage in implementation source. Record key names only; never expose values that may be secrets.
10. Stop expanding a branch when no source reference connects it to the target.

## Inventory Categories

- Projects and packages
- Entry points
- Controllers and endpoints
- Services
- Command and query handlers
- Validators
- Repositories and data-access components
- Domain models and entities
- Request, response, and transport DTOs
- Events, messages, producers, and consumers
- Background jobs and schedulers
- Tables, views, stored procedures, functions, and migrations
- Configuration, options, and feature flags
- External clients and integrations
- Middleware and cross-cutting components

## Evidence Rules

- Record a workspace-relative path and symbol for each item.
- Record the reference that connects each item to the feature.
- Dependency registration proves availability, not runtime invocation.
- Naming similarity is a search lead, not evidence.
- Tests, project and configuration files, repository prose, generated artifacts, and external documentation may guide searches but cannot substantiate inventory facts.
- If a category cannot be verified, report **Not determined from source code.**

## Output Contract

Return:

1. Scope and anchor
2. Inventory table with category, component, project, responsibility visible in source, and evidence
3. Verified cross-project connections
4. Unresolved references or missing implementations
5. Categories with no source-backed findings

Do not write the final Confluence page in this stage.