---
name: code-scanning
description: "Locate and read source efficiently when answering questions about an unfamiliar codebase: search before reading, batch symbol lookups into one scoped query, read bounded line ranges, and never re-read a region already scanned. Use for every code-discovery, context-gathering, or file-inventory task."
user-invocable: false
disable-model-invocation: false
---

# Code Scanning

Find the answer in the fewest tool calls, and never pay for the same read twice.

This exists because the failure mode is measurable. On the same task in the same repository, a disciplined scan resolved the question in **27 searches and 24 reads with zero redundant reads**, while an undisciplined one burned **385 calls — 155 reads across only 50 files**, re-opening the same six files nine to twelve times each. Same model class, same codebase. The difference was ordering and memory, not capability.

## The rule

**Search to locate. Read to confirm. Never read to explore.**

An unfamiliar codebase is a lookup problem, not a reading problem. A file you open without knowing what you are looking for is a file you will open again.

## Procedure

1. **Write down the questions first.** Before any tool call, list the concrete unknowns — "which class implements the session interface", "where are handlers registered", "what is the base type of the request model". Every subsequent call must answer one.

2. **Check the ledger.** If a scan ledger exists for this session, read it. A region already recorded there is already known — reuse the recorded finding instead of re-reading the file. See *The scan ledger* below.

3. **Batch the lookups into as few searches as possible.** Regex alternation answers several questions in one call:

   ```
   class UserService|class AuditLogger|class ApiClient
   ISessionStore|InMemorySessionStore
   RegisterHandler|AddHandler|ConfigureHandlers
   ```

   Three symbols in one query costs one call and returns one result set. Three separate queries cost three calls and three round-trips.

4. **Scope every search you can.** Pass an include pattern — `**/Services/**`, `**/Data/**`, `**/*.csproj` — whenever you know the area. An unscoped search over a large repository returns noise you then have to read through, which is how exploratory reading starts.

5. **Read only what the search pointed at, and bound it.** Open a specific line range around the hit — 30 to 80 lines is almost always enough for a class, a registration block, or a method. Read a whole file only when it is genuinely small or you are about to edit all of it.

6. **Follow references, don't browse directories.** From a hit, search for its type, its interface, its registration, its callers. Directory listing is for orientation in an unknown layout, not for finding a known symbol.

7. **Use file-name search only when content search fails.** If you know the symbol, search the content. Reach for a name/glob search when the identifier is absent from source (a config file, a generated file, a file you know only by name).

8. **Record what you found, then stop.** Append to the ledger and answer. Do not "check one more file" for completeness — name it as a gap instead.

## Tool-order heuristics

| You need | Do this | Not this |
| --- | --- | --- |
| Where a symbol is defined | Content search for `class X`, `interface X`, `record X` | List directories until you spot the file |
| All implementations of an interface | One search: `: IFoo\b\|class .*IFoo` | Search once per candidate class |
| How something is registered/wired | Scoped search of the startup/config area for the registration API | Read every file under `Startup/` |
| A method body you already located | Bounded read around the reported line | Whole-file read |
| Whether a pattern exists anywhere | Content search with alternation | Sample a few files and guess |
| A file you know only by name | Name/glob search | Content search for the file name |
| Dependency versions | Read the manifest (`*.csproj`, `package.json`, `pyproject.toml`) | Infer from import statements |

## The scan ledger

Maintain `/memories/session/scan-index.md` so a later call — yours or a sibling's — never re-reads a region that has already been examined.

**Before scanning**, read it. **After each meaningful read**, append one row:

```
| path | lines | finding | bundle |
|---|---|---|---|
| src/app/startup/HandlerRegistration.cs | 14-25 | RegisterHandlers: 5 AddHandler<T> calls, no middleware | bundle-request-pipeline.md |
```

Rules:
- **A region in the ledger is closed.** Reuse the finding; do not re-open the file to "verify" it.
- **Re-read only when the file has changed** since it was recorded — an implementer edit is the normal reason. Update the row rather than adding a second one.
- **Widen instead of duplicating.** Needing lines 40–90 of a file recorded as 14–25 is one extra bounded read; update the row to the union.
- **Record misses too.** "Searched `**/Middleware/**` for the pipeline interface — no results" is worth a row; it stops the next call repeating a search that found nothing.
- Keep each finding to one line. The ledger is an index, not a second copy of the code.

## Anti-patterns

- **Reading before searching.** Opening a file to find out whether it is relevant. Search tells you that for a fraction of the cost.
- **Re-reading a file to "confirm" something already recorded.** If it is in the ledger or the bundle, it is confirmed.
- **One search per symbol** when alternation would have answered five at once.
- **Unscoped searches** in a large repository when the module is already known.
- **Whole-file reads** of long files to reach one method.
- **Directory crawling** — repeated listing to build a mental map of a layout you do not need to edit.
- **Completionism.** Scanning past the point where the question is answered. Unknowns belong in a gaps list, not in ten more reads.

## Done

You are finished when every question from step 1 is answered or explicitly recorded as a gap. Report the answers with exact paths and line ranges; the ledger keeps the next call from repeating your work.
