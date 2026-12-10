---
name: code-and-pr-investigation
description: Investigate an implementation and its history through source code, linked pull request diffs, git history, reverts, redesigns, bugs and performance incidents.
---

# Code, PR and History Investigation (Phases 2 and 4)

Check the configured project knowledge index, if available; reuse what is still valid and re-verify important claims against current code.

## Part A: Existing implementation

Search the repository for:

- Similar features (in this module *and* other modules).
- Controllers, services, repositories, entities, DTOs, validators, mappers, enums, configuration and shared utilities involved.
- Frontend components and services touching the same data, using the project's actual UI stack.
- Existing entities and relationships for the tables involved (hand off to `database-review`).
- Established patterns and architectural conventions (naming, layering, error handling, bulk-operation approach).

Determine whether the requirement is already **partially or fully implemented**, and whether existing code **conflicts** with the proposal (for example a validator or UI rule that enforces the opposite).

Record real paths and symbols (`path/to/File.cs`, `ClassName.MethodName`), not descriptions.

## Part B: Pull Requests

- Open **the actual diff**, not just the title and description. Use the available source-control tool or git.
- Look at: PRs linked to the ticket; PRs for similar requirements; PRs touching the same tables or business function; PRs that were **reverted or redesigned**; review comments that explain design choices.
- If you cannot open a PR, say so. Do not infer its content from its title.

## Part C: Git history

```bash
git log --oneline --follow -- <file>
git log --all --oneline -- <file>        # includes other branches
git log -S "<symbol or string>" --oneline  # when was it added/removed
git log --grep "PROJECT-" --oneline        # replace with the ticket project key
git show <sha>
git blame -L <start>,<end> -- <file>
git diff <a>..<b> -- <path>
```

Use `git blame` to find *why* a line exists, then follow the commit to its ticket and PR.

## Part D: Historical analysis

Look for evidence of earlier problems or decisions that bear on this ticket. Typical examples:

- **Bulk operations:** a previous bulk edit slowed or failed at some volume (find the ticket, the PR, the batch size or workaround, and what scale triggered it).
- **Field optionality:** a field (say `PrimaryNumber`) that was once optional and later made mandatory, and the business reason.
- **Architecture:** a feature built a particular way, and why (async vs sync, queue vs inline, table design).

Search Jira tickets and comments, PRs, commit messages, code comments and project docs for these.

### Evidence rule

Do not report a historical limitation as fact unless you found supporting evidence. If the trail is incomplete, write: *"Suspected, not verified: <what you saw> - would be confirmed by <what to check>."* Label findings Verified, Historical, Inferred or Unverified as defined in `grooming-report`.

## Hand-off

Return: affected modules and files, reuse candidates, conflicts, relevant tickets/PRs with one-line relevance each, and historical findings with evidence labels. Flag anything worth saving as reusable knowledge (see `project-knowledge-memory`).
