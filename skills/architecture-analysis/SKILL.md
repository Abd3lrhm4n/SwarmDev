---
name: architecture-analysis
description: "Analyze source-backed feature inventories to determine software layers, responsibilities, dependencies, architectural patterns, execution flow, business rules, security, validation, and error handling. Use after feature discovery for architecture and runtime documentation."
user-invocable: true
disable-model-invocation: false
---

# Architecture Analysis

Transform a verified feature inventory into an evidence-based architecture and runtime model. Do not fill gaps with conventional architecture assumptions.

## Inputs

- Feature Discovery inventory
- Source files and symbols cited by that inventory
- User-defined evidence boundary

## Procedure

1. Identify entry points: HTTP actions, message consumers, commands, scheduled jobs, hosted services, CLI commands, or public APIs.
2. Group components into layers only when responsibilities and dependency direction support the grouping.
3. Trace each execution path through concrete calls, awaited operations, handlers, repositories, database APIs, external clients, event publishers, and terminal responses.
4. Extract guards, conditions, calculations, state transitions, validation rules, and branching behavior as business rules.
5. Identify authentication, authorization, permissions, policies, input validation, exception translation, retries, logging, caching, transactions, and observability.
6. Identify architectural patterns only when their defining structure is visible in code. Cite the participating components.
7. Separate dependency registration, compile-time dependency, and observed runtime invocation.
8. Compare alternate implementations independently and document verified selection behavior.
9. Mark contradictory or incomplete paths explicitly.

## Runtime Trace Contract

For each flow, record:

- Trigger and entry point
- Authentication and authorization gates
- Input parsing and validation
- Ordered calls and branches
- Database reads and writes
- External service calls
- Events or queued messages
- Error and retry paths
- Response or terminal side effect
- Evidence for each step

## Analysis Rules

- A class name does not prove a layer or pattern.
- An interface registration does not prove the implementation is called on a specific path.
- An ORM navigation property does not by itself prove loading behavior.
- A catch block proves handling only for exceptions reaching that block.
- Implementation code that reads configuration proves possible behavior; selection code proves active behavior.
- Do not use tests, project or configuration files, repository prose, generated artifacts, or external documentation as evidence.
- State every unresolved requested fact as **Not determined from source code.**

## Output Contract

Return:

1. Architecture summary
2. Layer and responsibility table
3. Dependency and cross-project interaction table
4. Ordered runtime flows
5. Business rules with evidence
6. Cross-cutting concerns
7. Security, validation, and error handling
8. Database, messaging, background, and external interactions
9. Extension points
10. Evidence gaps and contradictions

Do not generate Mermaid diagrams or final-page prose in this stage.