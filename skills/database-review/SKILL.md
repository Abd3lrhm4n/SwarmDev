---
name: database-review
description: Read-only database schema investigation and design review for tickets affecting tables, columns, constraints, indexes, relationships, data placement or migrations.
---

# Database Review (Phase 3)

The live schema is the source of truth, not documentation or entity classes. Check any configured project knowledge for known conventions and limitations. Discover the database engine and deployment topology before selecting metadata queries.

## Hard rules

- **Read-only.** Use only read-only queries and metadata procedures appropriate to the engine. Never execute commands that change state. Prefer a read-only login.
- Do not query business data beyond what the investigation needs. Never copy sensitive data or secrets into reports or memory.
- If you cannot connect, say so and fall back to entity mappings and migration scripts in source, labelled **Inferred**.

## Data placement

Discover the actual databases, schemas and tenancy model. Decide where new entities belong based on related data and access boundaries; do not assume the application is multi-tenant.

## Procedure

1. **Confirm the database engine, version and compatibility level.** Limits depend on them.
2. **Find the tables** involved (search relevant schemas and databases).
3. **Inspect structure:** columns/types/nullability/defaults, PKs, FKs, indexes (including included columns), triggers, computed columns, and dependent views/procs/functions.
4. **Find implicit relationships.** Identify candidate relationships, then confirm in code and mappings. Classify each as *explicit DB*, *implicit by convention*, *application-level* or *tenant relationship*. Do not recommend adding an FK just because two names look alike.
5. **Measure the existing data** only as needed: row counts, `MAX(LEN())` of a column you may shrink or index, NULL counts for a column you may make NOT NULL.
6. **Review normalization** (below).
7. **Assess migration risk** (below).

For SQL Server, use `references/queries.sql` as a starting point. For other engines use their own read-only catalog queries.

## Reading `sys.columns.max_length`

It is in **bytes**. For `nvarchar`/`nchar` divide by 2 to get UTF-16 code units. `-1` means a MAX type.

## SQL Server facts to verify, not assume

These are starting points. Confirm against the installed version or Microsoft documentation before stating them as findings, and label the result accordingly.

- `NVARCHAR(n)`: n up to 4,000 UTF-16 code units; above that it must be `NVARCHAR(MAX)`. `VARCHAR(n)`: up to 8,000 bytes.
- MAX types cannot be index key columns; they can be `INCLUDE`d columns in nonclustered indexes.
- Index key size limits (about 900 bytes clustered, 1,700 bytes nonclustered in modern versions) and the in-row size limit (about 8,060 bytes, with row-overflow for variable-length columns).
- Changing an existing column to or from a MAX type, or changing its type/length, can rewrite data, take long locks, and break indexes, computed columns, statistics, views with schema binding, and ORM mappings. Test on a representative copy.
- Adding a NOT NULL column to a large table needs a default or backfill plan; verify cost on the installed version/edition.

Never recommend a type or length without checking its impact on existing queries, indexes, entity models and data access patterns.

## Normalization review

Ask, for each new table or column:

1. Does this attribute belong to this entity (1NF/2NF/3NF)?
2. Is the same information already stored elsewhere?
3. Is there a multi-valued attribute that should be its own table?
4. Is there an existing lookup or configuration table to reuse?
5. Does this create duplication or update/insert/delete anomalies?
6. Does the relationship model the business domain correctly, and will it support foreseeable requirements?
7. What is the right tenant placement?

Do not over-normalize without business or technical justification; weigh query performance and consistency with existing conventions.

## Migration and existing data

Existing-row compatibility (nullable? default? backfill?), lock duration and table size, index rebuilds, dependent objects, rollback path, tenant-by-tenant rollout (many tenant databases?), and how schema changes are delivered in this repo (find the migration mechanism and follow it).

## Output for the report (Section 5)

Proposed objects; existing related tables; keys; relationship classification; types/lengths; indexing; normalization verdict; tenant placement; migration considerations; problems with recommended alternatives. Include the queries you ran (not their sensitive output) and an evidence label for each finding.
