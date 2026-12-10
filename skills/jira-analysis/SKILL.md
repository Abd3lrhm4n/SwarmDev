---
name: jira-analysis
description: Investigate a Jira ticket end to end, including requirements, comments, parent and child issues, links and dependencies, separating documented requirements from assumptions.
---

# Jira Analysis (Phase 1)

A Story rarely makes sense without its Epic, and comments often change the requirement after the description was written. Read all of it before forming opinions.

## Procedure

1. **Fetch the ticket** with the available Jira tool (discover its name; do not assume). Validate the key against the connected project's format.
2. **Read everything:** description, acceptance criteria, attachments/mockups referenced, and *all* comments.
3. **Identify the type** (Story, Epic, Bug, Task, Sub-task).
4. **Fetch the parent** Epic/Story and read its description, requirements and acceptance criteria. For an Epic, fetch its child Stories.
5. **Walk the links:** blocks / is blocked by, relates to, duplicates / is duplicated by, implements / is implemented by, and any other. Read the linked tickets that matter, not just their titles.
6. **Check for drift:** did comments, status changes or edits clarify or contradict the description? Note the latest agreed position and who stated it.
7. **Collect development links:** PRs, branches and commits attached to the ticket (hand these to `code-and-pr-investigation`).
8. **Summarize** the business objective in two or three sentences.

## Requirement register

Build a list of requirements. For each, record:

- The requirement in plain words.
- **Source:** *Documented* (quote or point to where it is written) or *Inferred* (you derived it from context). Keep these apart; never present an inference as if the ticket said it.
- **Status:** Clear, Ambiguous or Missing.
- Conflicts with other requirements, acceptance criteria, the parent, or linked tickets.

## For Epics

Compare the Epic's goals with its child Stories. Report goals no Story covers, Stories that contradict each other or the Epic, hidden dependencies between Stories, and implementation order constraints.

## Good questions to look for

Nullability for existing records; behavior at scale (what if 500 rows are selected); sync vs async; what happens to existing data on migration; uniqueness scope (per tenant or global); permissions; audit/history; import/export and API impact; reporting impact.

## Hand-off

Pass to later phases: the requirement register, list of linked tickets/PRs, affected modules you can already name, and open questions. Do not stop here; this phase is only the starting point.
