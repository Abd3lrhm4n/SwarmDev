---
name: architecture-code-reviewer
description: "Review a discovered software feature for source-backed architectural risks, tight coupling, layering violations, reliability gaps, security concerns, and technical debt. Use only when the user requests review findings, risks, smells, or improvement recommendations alongside feature documentation."
user-invocable: true
disable-model-invocation: false
---

# Architecture Code Reviewer

Review the verified feature implementation without changing it. Findings must be evidence-based and separate from factual architecture documentation.

## Inputs

- Verified feature inventory
- Architecture and runtime analysis
- Relevant source files and symbols

## Review Areas

- Incorrect behavior and data integrity risks
- Security and authorization gaps
- Reliability, retries, idempotency, and failure handling
- Transaction and concurrency boundaries
- Layering and dependency-direction violations
- Tight coupling and hidden global dependencies
- Performance risks visible from access patterns
- Observability and operational gaps
- Extension-point misuse or duplicated implementations

## Procedure

1. Identify concrete failure modes from current control flow and dependencies.
2. Verify each finding against source and determine its likely impact.
3. Rank findings by severity: Critical, High, Medium, or Low.
4. Cite the smallest useful source path and symbol set.
5. Explain why the code creates the risk and the scenario that triggers it.
6. Recommend a focused mitigation, clearly labeled as a recommendation.
7. Exclude style preferences and speculative risks without a plausible source-backed failure mode.

## Output Contract

List findings first, ordered by severity. For each finding include:

- Severity and concise title
- Evidence
- Impact and trigger scenario
- Recommendation

Then provide:

- Open questions that source code cannot answer
- Residual risks or unverified areas

If no actionable finding is verified, state that clearly and identify remaining evidence gaps. Tests, project and configuration files, repository prose, generated artifacts, and external documentation are outside the evidence boundary. Use **Not determined from source code.** instead of guessing.