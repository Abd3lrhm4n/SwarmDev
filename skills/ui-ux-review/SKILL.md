---
name: ui-ux-review
description: Review frontend requirements against the real application UI, including navigation, layouts, forms, grids, validation and missing UX decisions.
---

# UI/UX Review (Phase 6)

Inspect what exists before proposing anything. Reuse established project patterns. Check any configured project knowledge for the page and how to reach it.

## Environment

Ask the user which environment and URL to use before navigating; do not assume deployment addresses.

## Authentication

- Do not bypass authentication or security controls.
- If login is needed, ask the user to sign in themselves in the Playwright browser session, or to use an approved secure credential mechanism (environment variables or a secrets manager). Never ask for passwords in chat to be written to files, and never save credentials, cookies or session tokens to memory, reports or logs.
- If you cannot find the page: ask which menu or module contains it, or for navigation steps.

## Procedure

1. Identify the existing page or workflow related to the ticket (use memory, then the ticket, then ask).
2. Navigate with Playwright and use accessibility snapshots to inspect structure. Take screenshots when they help explain a finding (no tenant-sensitive data in anything you save).
3. Walk the current workflow end to end, including empty state, validation errors, loading, large data, and cancel/back paths.
4. Compare the ticket's proposed behavior against current behavior and against **similar screens** elsewhere in the application.
5. List inconsistencies, missing interactions and missing decisions.

## Review checklist

Page layout and navigation placement; buttons and action placement; dialogs and confirmation messages (especially destructive operations); forms, field order, labels, required markers and validation messages; data grids (columns, sorting, filtering, paging, selection, bulk actions, column chooser); loading indicators; empty states; error handling and messages; responsive behavior; accessibility (keyboard, labels, focus, contrast); consistency with existing components; behavior with large datasets; permissions-driven visibility.

Also note which framework renders the page, since that affects how the change is built.

## Output (report Section 8)

Existing page/workflow and navigation path; current behavior; proposed behavior; inconsistencies; missing interactions and states; suggested improvements that reuse existing patterns; screenshots or references. If the ticket lacks UI detail, list the specific missing design decisions as targeted questions.

If Playwright is unavailable or the page cannot be reached, say so and label UI findings **Unverified** or **Inferred**.
