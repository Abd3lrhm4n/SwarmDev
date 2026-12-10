---
name: technical-feasibility
description: Assess ticket feasibility against the project's actual database, runtime, UI, integrations, performance and scalability constraints.
---

# Technical Feasibility and Performance (Phase 5)

Goal: find requirements that are impossible, impractical, risky or at odds with the architecture, *with evidence*. Check any configured project knowledge for performance and architecture. Do not manufacture risks.

## 1. Database feasibility

Use `database-review` for the live schema and engine-specific limits. Typical checks: data type and length against the actual requirement, nullability and defaults for existing rows, unique/PK/FK implications, index key limits, row-size limits, computed columns, transaction scope, migration cost on large tables.

## 2. Application and framework fit

For each requirement, identify which runtime and UI stack it lands in and what that implies:

- **Runtimes:** which projects and versions are affected? Is shared code compatible across them?
- **Data access:** query translation limits, tracking costs, bulk behavior, concurrency and any tenancy boundaries.
- **Frontend:** which framework renders the page, and can the proposed component fit the existing architecture?
- **API:** request/response size, pagination, timeouts, versioning, backward compatibility for existing consumers.
- **Authentication/authorization:** existing permission model, how similar features are secured, tenant isolation.
- **Background work:** how long-running jobs are executed today; consumers, retries, idempotency, ordering and poison messages.
- **Integrations:** third-party contracts and limits.
- **Architecture:** does the requirement cross a boundary that would need a significant architectural change?

Verify against code and project files; do not rely on memory of the stack.

## 3. Performance and scalability

Establish the **expected scale** first (records per operation, tenants, concurrency). If the ticket does not say, that is a question for Section 9 of the report.

Evaluate: bulk operations; query complexity; N+1; missing indexes (check real indexes); memory use; API response size; frontend rendering of large grids; concurrent edits; transaction duration; locking/blocking and escalation; background processing impact.

**Never assume an operation is safe because it works for a handful of rows.** Look for how similar bulk operations behave in this codebase and whether they had incidents (use `code-and-pr-investigation`, historical analysis). If a volume limit exists, report the evidence and the context.

Typical remedies to propose when justified: batching, asynchronous/queued processing with progress and result reporting, pagination, server-side filtering, set-based SQL instead of per-row loops, indexes, narrower payloads, idempotent retries, optimistic concurrency.

## Reporting

Each finding: severity, evidence label (Verified/Historical/Inferred/Unverified), reference, recommendation. Put architectural-change findings in the report's Section 6 and the recommended approach in Section 10.
