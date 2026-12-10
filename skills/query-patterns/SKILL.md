---
name: query-patterns
description: "Apply efficient, safe data-access and query patterns for any ORM or database layer (EF Core, Hibernate/JPA, Sequelize/TypeORM, Django ORM, SQLAlchemy, raw SQL, etc.). Use when writing or reviewing code that reads from or writes to a database, to avoid N+1 queries, over-fetching, unbounded results, and injection risks."
user-invocable: false
disable-model-invocation: false
---

# Query Patterns

Language- and framework-agnostic guidance for writing correct, performant, and safe data-access code. Apply these principles to whichever ORM, query builder, or raw driver the project uses. When the project has its own documented conventions, those take precedence — treat this skill as the default baseline.

## Core Principles

### 1. Avoid N+1 queries

Do not issue one query per item in a loop. Fetch related data in a set-based way instead.

- **EF Core / LINQ:** use `Include`/`ThenInclude` or projection with `Select`; never lazy-load inside a `foreach`.
- **JPA/Hibernate:** use `JOIN FETCH` or entity graphs; watch for lazy collections accessed in loops.
- **Django ORM:** use `select_related` (FK) and `prefetch_related` (M2M / reverse FK).
- **SQLAlchemy:** use `joinedload` / `selectinload`.
- **Sequelize / TypeORM:** use `include` / relations / `leftJoinAndSelect`.
- **Raw SQL:** replace per-row lookups with a single `JOIN` or an `IN (...)` batch.

### 2. Project only what you need

Do not fetch full entities when a subset of columns suffices.

- Select into a DTO / projection / `SELECT col1, col2` rather than `SELECT *` or full-entity hydration.
- Avoid loading large columns (blobs, long text) unless required.
- Prefer read-only / no-tracking reads for queries that never update (`AsNoTracking`, `.values()`, `read_only` sessions).

### 3. Bound every result set

Never return an unbounded query to a caller or UI.

- Apply pagination (`Skip`/`Take`, `LIMIT`/`OFFSET`, keyset/cursor pagination) at the query level, not in memory.
- Enforce a sane maximum page size.
- Prefer keyset (seek) pagination over large `OFFSET` values for deep pages.

### 4. Push work to the database

Filter, sort, aggregate, and join in the query, not in application code after materializing everything.

- Do `Where`/`WHERE`, `OrderBy`/`ORDER BY`, `GroupBy`/`GROUP BY`, and aggregates server-side.
- Avoid materializing a table and then filtering in memory.
- Ensure filtered/sorted columns are indexed; flag missing indexes as an observation.

### 5. Prevent SQL injection

Never build queries by string-concatenating user input.

- Use parameterized queries / bound parameters everywhere.
- With ORMs, prefer typed query APIs; if raw SQL is required, use parameter placeholders, never interpolation.
- Validate/whitelist dynamic identifiers (column/table/sort fields) against an allowed set — parameters cannot bind identifiers.

### 6. Manage transactions and consistency

- Wrap multi-statement writes that must succeed or fail together in a single transaction.
- Keep transactions short; do not perform I/O or external calls inside them.
- Choose an appropriate isolation level deliberately; document non-default choices.
- Handle concurrency with optimistic concurrency tokens / row versions where updates can race.

### 7. Use async and connection resources correctly

- Use async data-access APIs on async call paths; do not block on them.
- Rely on the framework's connection pooling; open connections late and dispose/close promptly.
- Do not hold connections open across long-running non-DB work.

## Review Checklist

When writing or reviewing data-access code, confirm:

- [ ] No query executed inside a loop over a prior result (no N+1).
- [ ] Related data eager-loaded or joined in one round trip when needed together.
- [ ] Results projected to only the required columns/fields.
- [ ] Every list-returning query is paginated or explicitly bounded.
- [ ] Filtering, sorting, and aggregation happen in the database.
- [ ] All user input is parameterized; dynamic identifiers are whitelisted.
- [ ] Multi-step writes are transactional and transactions are short.
- [ ] Async APIs used on async paths; connections released promptly.
- [ ] Indexes exist for common filter/sort/join columns (flag if missing).

## Output

When applying this skill, either:
- Produce data-access code that satisfies the checklist above, or
- Report violations you found with the specific pattern at fault and the concrete fix (e.g. "N+1 in `GetOrders` loop → replace with a single projected `Select` including `Customer`").
