---
name: diagram-generator
description: "Generate valid Mermaid architecture diagrams from verified source-code relationships. Use for system context, container, component, sequence, activity, state, entity relationship, and dependency diagrams in feature documentation."
user-invocable: true
disable-model-invocation: false
---

# Diagram Generator

Create Mermaid diagrams that visualize only relationships verified by discovery and architecture analysis.

## Inputs

- Verified component inventory
- Verified dependency relationships
- Ordered runtime traces
- Verified entities, keys, relationships, and state transitions

## Diagram Selection

- **System context:** use when actors, the documented system, and external systems are verified.
- **Container:** use when deployable applications, services, processes, or data stores and their interactions are verified.
- **Component:** use when major in-scope components and dependency direction are verified.
- **Sequence:** use when an ordered runtime path from trigger to outcome is verified.
- **Activity:** use when decision branches and workflow outcomes are verified.
- **State:** use when explicit states and transition triggers are verified.
- **ER:** use when entities or SQL objects and relationship cardinalities are explicit.
- **Dependency:** use when project, package, or module dependencies are verified.

## Procedure

1. Select only diagrams supported by the available evidence.
2. Map every node, participant, edge, message, condition, cardinality, and state transition to a cited source fact.
3. Use concise labels based on source names. Add a short alias only when needed for readability.
4. Preserve call order and branch conditions from source.
5. Validate Mermaid syntax mentally: unique identifiers, balanced blocks, valid arrows, and escaped labels where needed.
6. Add a one-sentence scope note before each diagram.
7. After each diagram, list the primary source references supporting it.

## Constraints

- Never add conventional components such as gateways, buses, caches, databases, or users unless source evidence exists.
- Never derive ER cardinality from names alone.
- Never show a runtime call based only on dependency injection registration.
- Never collapse distinct implementations when their behavior differs.
- Omit an unsupported diagram and report **Not determined from source code.**
- Prefer standard Mermaid syntax over C4 extensions unless C4 support is explicitly known.

## Output Contract

Return a list of diagram records containing:

1. Diagram type and title
2. Scope note
3. Mermaid fenced block
4. Source references
5. Any excluded or unresolved relationship

Do not add decorative nodes or speculative future-state diagrams.