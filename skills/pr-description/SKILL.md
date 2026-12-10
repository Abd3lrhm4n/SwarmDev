---
name: pr-description
description: >
  Generate professional, structured pull request descriptions with a title, summary, and bullet-point change list.
  Use this skill whenever the user asks to create a PR, write a pull request description, draft a PR message,
  or wants help documenting what changed in a branch. Also trigger when the user pastes git log output and
  wants it turned into a PR, or says things like "write up my PR", "help me describe these changes",
  or "create a pull request for my branch". Always use this skill for PR-related writing tasks.
---

# PR Description Skill

Generates structured, professional pull request descriptions following a consistent format.

## Output Format

Every PR description has exactly three sections:

```
## **<TICKET_ID>**: <Short imperative phrase summarising what the PR accomplishes>

## **Summary**:
<2–4 sentences. Cover (1) what the PR does from a product/business perspective and (2) what changed technically. No bullet points here — flowing prose only.>

## **Changes**:
- <Top-level change as a complete sentence starting with a past-tense verb>
  - <Sub-item if the top-level change has notable sub-parts>
  - <Sub-item…>
- <Next top-level change>
…
```

### Title rules
- Format: `## **TICKET-ID**: Verb phrase` (e.g. `## **<TICKET_ID>**: Add service-level invoice intelligence analysis`)
- Use an imperative or noun phrase; keep it under ~90 characters
- If no ticket ID is given, use `## **PR Title**:` as the heading

### Summary rules (under `## **Summary**:`)
- Two paragraphs separated by a blank line
- First paragraph: business/product impact — why does this PR matter?
- Second paragraph: technical scope — what areas of the codebase were touched?
- No bullet points, no headers, no code blocks

### Changes rules (under `## **Changes**:`)
- Each bullet starts with a past-tense verb (Added, Implemented, Refactored, Fixed, Updated, Removed…)
- Group related commits into a single bullet; don't list every commit as its own line
- Use sub-bullets (indented `-`) for significant sub-items within a logical group
- Order: data model / persistence → processing / pipeline → business logic → tests / cleanup → branch syncs

---

## Workflow

### Step 1 — Gather the raw material

You need two things:
1. **Ticket ID** — ask if not provided (or confirm it's intentionally absent)
2. **List of changes** — from one of:
   - Git log output the user pastes directly
   - The command below (remind the user to run it and paste the output):

```bash
git log <parent_branch>..<current_branch> --oneline
```

Replace `<parent_branch>` with the base branch (e.g. `main`, `develop`, `release/2026r2.0.0`) and `<current_branch>` with the feature branch name.

If the user hasn't provided commit messages, ask them to run this command and share the output before proceeding.

### Step 2 — Analyse the commits

Read the one-line commit messages and:
- Identify the overarching theme (what problem does this batch of work solve?)
- Group commits by logical concern (e.g. data layer, processing, classification, calculations, refactoring, merges)
- Ignore pure merge/sync commits in the changes list (you can mention a branch sync in a single bullet at the end if relevant)

### Step 3 — Draft the description

Write all three sections following the format rules above. Aim for:
- Title: 1 line
- Summary: 3–5 sentences total across both paragraphs
- Changes: 5–15 bullets (top-level), with sub-bullets only where genuinely useful

### Step 4 — Present and offer refinement

Output the PR description in a clean markdown code block so it's easy to copy. Then ask: *"Want me to adjust the tone, add more detail to any section, or reword anything?"*

---

## Example

**Input (git log output):**
```
a1b2c3d feat: add ServiceFactBundle for service-level analytics
d4e5f6g feat: add DB table scripts and EF entity classes
h7i8j9k feat: add fake data generators for new entities
l0m1n2o feat: add BillingAccountInvoiceServiceRepository
p3q4r5s feat: update processing flow for service context
t6u7v8w feat: implement service classification logic
x9y0z1a fix: add missing entities, implement top charge computation
b2c3d4e feat: implement TopChargeItems, Candidates, GuardrailNote
f5g6h7i feat: implement AnalysisDepthPriorInvoice, AnalysisDepthType, TextMessage
j8k9l0m feat: implement recurringCharges, usageCharges, contributionToInvoiceMomPct
n1o2p3q refactor: align service grain boilerplate with new analysis model
r4s5t6u merge: sync feature branch with release/2026r2.0.0
```

**Output:**

```markdown
## **<TICKET_ID>**: Add service-level invoice intelligence analysis and charge insights

## **Summary**:
This PR introduces service-context invoice intelligence so billing analysis is more actionable at the service level, not only at the account or invoice aggregate level.  
From a business perspective, this improves visibility into recurring vs usage cost drivers, highlights top charge contributors, and produces clearer guidance notes for reviewers.  
From a technical perspective, the work adds the required data model and persistence layer, updates processing flow and service grain behavior, and implements the classification and calculation pipeline needed to populate the new insights.

## **Changes**:
- Added new ServiceFactBundle foundation for service-level analytics.
- Added database table scripts and EF entity classes for new service-context data structures.
- Added fake data generators for newly introduced entity classes.
- Added BillingAccountInvoiceServiceRepository and updated processing flow to support service context.
- Implemented service classification logic.
- Added missing entities and implemented top charge items computation.
- Implemented additional insight calculations:
  - TopChargeItems
  - Candidates
  - GuardrailNote
  - AnalysisDepthPriorInvoice
  - AnalysisDepthType
  - TextMessage
- Implemented charge composition calculations:
  - recurringCharges
  - usageCharges
  - contributionToInvoiceMomPct
- Refactored and aligned service grain boilerplate and integration points with the new service analysis model.
- Synced feature branch with release/2026r2.0.0 via merge commit before finalising changes.
```