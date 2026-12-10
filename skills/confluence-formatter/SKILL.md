---
name: confluence-formatter
description: "Assemble source-backed feature discovery, architecture analysis, API documentation, runtime flows, and Mermaid diagrams into a polished Confluence-ready Markdown page with consistent headings, tables, references, and uncertainty statements."
user-invocable: true
disable-model-invocation: false
---

# Confluence Formatter

Assemble stage outputs into one concise, self-contained Markdown document suitable for direct publication to Confluence.

## Inputs

- Feature Discovery inventory
- Architecture Analysis results
- API Documentation results
- Diagram Generator output
- Optional Architecture Code Reviewer findings

## Formatting Rules

- Use a single H1 title naming the feature.
- Use H2 headings for required sections and H3 headings for major subsections.
- Use tables for component, endpoint, database-object, configuration, and integration inventories.
- Use numbered lists for ordered runtime flows.
- Use bullets for unordered rules, responsibilities, risks, and assumptions.
- Embed diagrams in `mermaid` fenced blocks without altering verified relationships.
- Use workspace-relative source paths and symbols where available.
- Keep factual current-state documentation separate from recommendations.
- Never hide uncertainty. Use exactly **Not determined from source code.** when evidence is absent.
- Do not emit empty tables. Use the uncertainty statement instead.

## Required Structure

# Feature Name

## Feature Overview

Purpose, business value, and primary capabilities. Business value must be visible from implementation source behavior; otherwise use the uncertainty statement.

## Architecture Summary

Overall architecture, layers, dependencies, and responsibilities.

## Components

Every major verified component, including purpose, responsibilities, dependencies, and important classes.

## Request Flow

Ordered HTTP, message, job, or other runtime flows.

## Database

Tables, views, stored procedures, functions, entities, operations, and relationships.

## APIs

Controllers, endpoints, authentication, request models, response models, validation, and errors.

## Business Rules

Verified guards, calculations, conditions, transitions, and constraints.

## Background Processing

Schedulers, hosted services, jobs, queues, producers, and consumers.

## External Systems

Verified clients, protocols, purposes, and interaction direction.

## Configuration

Feature flags, option keys, environment-variable names, and connection-string names. Never include secret values.

## Security

Authentication, authorization, permissions, roles, policies, and security-relevant validation.

## Error Handling

Validation, exceptions, mapping, retries, logging, and terminal error behavior.

## Diagrams

All supported Mermaid diagrams, each with a scope note and source references.

## Extension Points

Interfaces, events, strategies, pipelines, middleware, factories, and registrations designed for variation.

## Risks

Source-observed limitations and, only when review was requested, clearly labeled recommendations.

## Assumptions

Prefer "None." Documentation gaps are not assumptions. Do not invent assumptions to complete the page.

## Source Reference

Consolidated list of the most relevant workspace-relative files and symbols.

## Final Check

Before returning the page, verify:

1. Every claim is traceable to provided evidence.
2. Every diagram element exists in the evidence.
3. Every required section appears in order.
4. Unknowns use the exact uncertainty statement.
5. No secret values are present.
6. Review recommendations are labeled and separated from current behavior.