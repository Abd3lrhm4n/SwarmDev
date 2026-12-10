---
name: angular-ngrx-structure
description: Navigate an Angular and NgRx application, locate state artifacts and registration, and trace behavior through components, effects and services using the project's actual conventions.
user-invocable: false
disable-model-invocation: false
---

# Angular and NgRx Structure and Navigation

Discover the application's actual layout and conventions before making assumptions. Project instructions and existing code take precedence over general guidance.

## Identify the application

1. Find the relevant application and its `package.json`; check Angular, NgRx and test tool versions.
2. Locate bootstrapping, routes and store registration. Look for `provideStore`, `provideState`, `StoreModule.forRoot` or `StoreModule.forFeature`, and the corresponding effects registrations.
3. Determine whether the project uses standalone components or NgModules, eager or lazy features, and feature-first or type-first folders. Check installed packages before suggesting APIs.
4. Read applicable project instructions and identify existing tests and formatting conventions.

## Trace a feature

Start with the route, component or template named in the request. Follow selectors and local state to their definitions, then trace reducers, actions and effects. Follow effects to services and API calls, and trace success and failure actions back to the UI. For user interactions, walk the same chain from the event handler forward.

Locate artifacts by symbol and imports, not assumed folder names. Check where each reducer and effect is registered, including lazy features, and where state is reset or retained. Note facades or local state if used. Verify each connection in source rather than inferring it from naming.

## Report

Provide the relevant paths and symbols for the component, state artifacts, registration, services and models, with line references. Call out gaps or deviations from local conventions. For implementation or review, also load `angular-ngrx-best-practices` and follow the project's established patterns.
