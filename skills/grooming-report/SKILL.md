---
name: grooming-report
description: Report template, severity scale, evidence classification and conclusions for Jira ticket grooming and technical analysis.
---

# Grooming Report

Use this exact structure for every grooming report. Fill every section; if a section does not apply, say why in one line (for example "No database changes in this ticket").

## Evidence labels

Every finding, risk and historical claim carries one label. This is what stops an assumption from silently becoming a requirement.

| Label | Meaning |
|---|---|
| **Verified** | Confirmed directly from current source code, database metadata, Jira or a PR diff you actually opened. |
| **Historical** | Supported by an older ticket or PR, not re-checked against the current implementation. |
| **Inferred** | Derived from existing architecture or conventions. Reasonable, not confirmed. |
| **Unverified** | Suspected or needs investigation. State what would verify it. |

Cite the evidence (file path and symbol, ticket key, PR link, query run). A finding with no reference is Unverified by definition.

## Severity

- **Critical**: cannot be implemented as specified, or creates a major architectural or security issue.
- **High**: significant performance, data-integrity, compatibility or regression risk.
- **Medium**: important concern that needs a design decision.
- **Low**: minor concern or improvement.

Do not manufacture risks to fill the table. An empty severity row is fine.

## Template

```markdown
# Jira Grooming Report: PROJECT-123

> Date: YYYY-MM-DD | Environment(s) used: ... | Access limitations: ...

## 1. Executive Summary
What the ticket achieves, the business problem, the proposed functionality, overall technical feasibility.

## 2. Requirement Analysis
| Requirement | Analysis | Status (Clear / Missing / Ambiguous) | Source (Documented / Inferred) |
Call out conflicting or unclear acceptance criteria.

## 3. Related Jira Tickets and PRs
| Reference | Type | Description | Relevance |
What can be reused, what to avoid. Include links.

## 4. Existing Implementation
Backend, frontend, APIs, DB entities, similar implementations, reuse candidates. Real file paths, classes, methods.

## 5. Database Design Review
Proposed tables/columns; existing related tables; PK/FK; implicit relationships; types and lengths; indexes; normalization; tenant placement where applicable; migration and existing-data considerations. Problems and alternatives.

## 6. Technical Limitations and Risks
| Severity | Finding | Evidence label | Evidence | Recommendation |

## 7. Historical Findings
Earlier incidents, bugs, decisions, business-rule changes, each with Jira/PR references and an evidence label.

## 8. UI/UX Review
Existing page/workflow, current vs proposed behavior, inconsistencies, missing interactions, suggestions, screenshots or navigation path.

## 9. Missing Requirements and Questions
Specific questions, blockers first.

## 10. Recommended Technical Approach
Database, backend, API, frontend, validation, authorization, performance, testing, migration and rollback. Aligned with the existing project architecture.

## 11. Grooming Conclusion
One of: Ready for Development | Ready with Recommendations | Needs Clarification | Requires Technical Redesign, followed by the reasoning.
```

## Choosing the conclusion

- **Ready for Development**: requirements clear, no major open technical concern.
- **Ready with Recommendations**: can start; only non-blocking recommendations remain.
- **Needs Clarification**: business or technical questions block a sound implementation.
- **Requires Technical Redesign**: the requirement or proposed solution has significant technical problems (typically a Critical finding).

Any Critical finding rules out the first two outcomes.

## Output rules

- Present the report in the conversation. Save a copy only in a configured, authorized knowledge base (see `project-knowledge-memory`).
- Never include secrets, connection strings or tenant-sensitive configuration values.
- Keep it scannable: tables for comparisons, prose for reasoning. Lead each section with the conclusion.
