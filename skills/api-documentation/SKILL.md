---
name: api-documentation
description: "Document source-backed API controllers and endpoints for feature architecture pages. Use to extract routes, HTTP methods, authentication, authorization, request and response models, validation, status codes, error responses, dependencies, and endpoint execution flow."
user-invocable: true
disable-model-invocation: false
---

# API Documentation

Document every verified API endpoint in the feature scope. This skill produces endpoint facts for a larger feature page, not a standalone invented contract.

## Inputs

- Discovered controllers, minimal API registrations, handlers, or equivalent entry points
- Related request and response models
- Validators, filters, middleware, authentication, and authorization configuration
- Runtime traces from Architecture Analysis

## Procedure

1. Resolve the effective route from controller, action, group, versioning, and route attributes or registration calls.
2. Record the HTTP method and source symbol.
3. Record parameter source: route, query, header, body, form, or service injection.
4. Extract request fields, types, nullability, defaults, and validation rules from source.
5. Extract response types and status codes from explicit returns, declared metadata, filters, middleware, and exception mapping.
6. Trace authentication schemes, authorization policies, roles, permissions, anonymous access, and custom security filters.
7. Summarize the verified endpoint execution flow and dependencies.
8. Document error behavior only when explicit in validators, handlers, filters, middleware, or response construction.
9. When documenting a single transaction endpoint, reuse compatible validation and request/response conventions from the `confluence-api-doc` skill if it is available, while preserving this skill's source-evidence rules and output contract.

## Evidence Rules

- Declared response metadata and actual return paths may differ; document both when relevant.
- Global middleware behavior applies only when registration and pipeline placement are verified.
- Do not assume standard framework status codes when the application can override them.
- Do not use tests, project or configuration files, repository prose, generated artifacts, or external documentation as evidence.
- Do not expose example secrets or production identifiers.
- Use **Not determined from source code.** for an unverifiable contract detail.

## Output Contract

Return:

1. Endpoint summary table: method, route, purpose, authentication, authorization, request type, response type, and source
2. Per-endpoint details: parameters, request fields, validation, flow, dependencies, responses, and errors
3. Shared API behavior: filters, middleware, serialization, versioning, and exception mapping
4. Contract gaps or conflicts

Do not invent sample payload values. Include samples only when they can be constructed safely from verified schemas, and label illustrative values.