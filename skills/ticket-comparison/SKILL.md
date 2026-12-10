---
name: ticket-comparison
description: Compare Jira tickets for conflicting requirements, duplicate functionality, shared entities, dependencies, business rules and regression risk.
---

# Ticket Comparison

Use when two or more tickets might overlap, collide or depend on each other.

## Procedure

1. Run the requirements phase (`jira-analysis`) for each ticket, or reuse notes from the configured project knowledge base after checking they are still current.
2. Run the existing-implementation and database phases enough to know each ticket's affected modules, files, tables and columns.
3. Compare across these dimensions:
   - **Conflicting requirements:** one ticket asks for what another forbids (optionality, validation, defaults, ordering, permissions).
   - **Duplicate functionality:** same outcome requested twice, or one is a subset of the other.
   - **Shared database entities:** same tables/columns/indexes changed by both; migration ordering; type or length changes that collide.
   - **Dependencies:** which must land first; hidden blockers not linked in Jira.
   - **Conflicting business rules:** compare against `business-rules/` memory and history.
   - **Potential regressions across modules:** shared services, DTOs, validators, UI components, APIs.
4. Label each finding with an evidence label (Verified / Historical / Inferred / Unverified).

## Output

```markdown
# Ticket Comparison: PROJECT-123 vs PROJECT-456 [vs ...]

## Summary
One paragraph: overall relationship (independent / overlapping / conflicting / dependent) and recommended order.

## Findings
| Type | Tickets | Finding | Evidence label | Evidence | Recommendation |

## Shared entities and files
Tables/columns and code paths touched by more than one ticket.

## Suggested sequencing and merge strategy
## Questions for the team
```

Do not manufacture conflicts. If the tickets are independent, say so.
