---
name: project-knowledge-memory
description: Read, search and maintain a configured project knowledge base for architecture, database conventions, performance, business rules, UI, decisions and ticket notes.
---

# Project Knowledge Memory (Phase 8)

Use the knowledge location configured by the project or explicitly provided by the user. Do not invent a path, create a sibling directory, or write outside the workspace without authorization. If no location is configured, continue without persistent knowledge and report the gap. A configured knowledge base stores reusable project facts, not throwaway ticket chatter.

## Structure

```text
project-knowledge/
├── README.md                      # INDEX: one line per entry; read this first
├── architecture/                  # database-, tenant-, backend-, frontend-architecture, integrations
├── database/                      # schema-conventions, relationships, normalization-decisions, known-database-limitations
├── performance/                   # known-performance-issues, bulk-operations
├── business-rules/                # known-business-rules
├── ui-ux/                         # design-conventions, navigation-guide
├── historical-decisions/          # architectural-decisions
└── tickets/                       # PROJECT-123.md (per-ticket reports, kept separate)
```

Adapt it as knowledge grows; keep the README accurate.

## Before investigating

1. Read `README.md` (the index). Do not scan every file.
2. Open only the entries relevant to the ticket.
3. Reuse what is still valid. **Re-verify important claims** against current code or database state before relying on them; code and schema change.

## After investigating: what to save

Save what will help future grooming: architectural conventions; database design decisions; important implicit relationships; known technical limitations; historical performance problems; business rules discovered; UI/UX conventions and navigation steps for important pages; implementation patterns; the Jira tickets and PRs that support each.

Do **not** save: temporary findings with no future value, raw query output, tenant data, or secrets.

## Entry format

Use `assets/entry.template.md`. Every entry records: the fact; **evidence label** (Verified / Historical / Inferred / Unverified); source ticket/PR/file; date verified; status (`current`, `needs re-verification`, `outdated`).

## Rules

1. Search existing memory before repeating an investigation.
2. Update an existing entry rather than creating a duplicate.
3. Record the source (ticket, PR, file path) whenever possible.
4. Include dates on anything time-sensitive.
5. Keep confirmed facts and assumptions visibly separate.
6. Mark outdated information as `outdated` (with what changed) instead of silently deleting it.
7. Keep ticket-specific analysis in `tickets/`; extract only the reusable lessons into topic files.
8. Add or update the README index line for every file you create or change.
9. If writing is authorized, save the grooming report under `tickets/<ticket-key>.md` (template in `assets/ticket.template.md`).

## Security

Never save passwords, access tokens, API keys, session cookies, connection strings, sensitive data or other credentials in memory files, source control or logs. Use `assets/` templates as-is; they contain no secrets.
