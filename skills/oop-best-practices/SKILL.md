---
name: oop-best-practices
description: "Apply language-agnostic object-oriented design principles: SOLID, composition over inheritance, encapsulation, cohesion and coupling, interface design, immutability, dependency injection, error modeling, and common OO code smells. Use when designing classes or reviewing object-oriented code in any language."
user-invocable: false
disable-model-invocation: false
---

# OOP Best Practices

Language-agnostic object-oriented design guidance. Apply when creating or restructuring classes, interfaces, and object collaborations. Language-specific idioms live in the per-language skills — this covers the design itself. Project conventions take precedence.

## Core Principles

### Encapsulation
- Keep fields private; expose behavior, not data. A class full of getters and setters with no logic is a data structure pretending to be an object.
- Do not leak mutable internals — return copies, read-only views, or immutable types.
- Enforce invariants in the constructor so an object is never observable in an invalid state.
- **Tell, don't ask**: send an object a message rather than pulling its data out and deciding elsewhere.

### High cohesion, low coupling
- Everything in a class should relate to one purpose; if the fields split into groups used by disjoint methods, split the class.
- Depend on abstractions you own, not on concrete types from distant layers.
- Avoid chains like `a.getB().getC().doThing()` (Law of Demeter) — they couple you to structure you don't own.

## SOLID

**Single Responsibility** — one reason to change. "Handles orders" is not one responsibility if it also formats emails and writes files.

**Open/Closed** — extend behavior by adding new types or injecting strategies, not by editing an ever-growing `switch` in the middle of stable code.

**Liskov Substitution** — a subtype must be usable anywhere its base is, with no strengthened preconditions, weakened postconditions, or surprise exceptions. If an override throws "not supported", the hierarchy is wrong.

**Interface Segregation** — many small, role-focused interfaces beat one wide one. If implementers stub out half the methods, split the interface.

**Dependency Inversion** — high-level policy depends on an abstraction; the concrete adapter (DB, HTTP, filesystem, clock) is injected. Domain code should not import infrastructure.

## Composition Over Inheritance

- Default to composition and delegation; use inheritance only for genuine "is-a" substitutability with shared behavior.
- Keep hierarchies shallow (one or two levels). Deep hierarchies make behavior impossible to trace.
- Prefer strategy/policy objects over protected hooks and template-method scaffolding.
- Mark classes final/sealed unless designed and documented for extension.

```
// Instead of: class PdfReport extends Report extends Document
// Prefer:     class Report(renderer: Renderer, source: DataSource)
```

## Designing Interfaces and Types

- Name types after domain concepts, not patterns or layers (`PricingPolicy`, not `PricingManagerImpl`).
- Methods should be verbs describing intent; avoid `process`, `handle`, `doWork` without qualification.
- Make illegal states unrepresentable: use value objects and enums/sum types instead of raw strings, ints, and boolean flags.
- Avoid boolean parameters that select behavior — split into two methods.
- Keep parameter lists short; group related parameters into a value object.
- Prefer immutability for value objects; give mutating operations a clearly separate identity (return a new instance).

## Object Lifecycle and Dependencies

- Constructors validate and assign — no I/O, no heavy work, no side effects.
- Inject collaborators (constructor injection preferred); do not construct dependencies internally or reach for a global/service locator/singleton.
- Avoid mutable global and static state; it destroys testability and thread safety.
- Prefer explicit factories for complex construction over telescoping constructors.

## Error Modeling

- Throw for genuinely exceptional conditions; model expected failures as part of the return type/result object.
- Fail fast at boundaries with meaningful, domain-specific exception types — not generic ones.
- Never catch broadly and continue silently; preserve the original cause when wrapping.
- Do not use exceptions for control flow in the normal path.

## Common Smells and Fixes

| Smell | Fix |
| --- | --- |
| Super class / manager doing everything | Split by responsibility; extract collaborators |
| Anemic model (data-only classes + procedural service) | Move behavior next to the data it operates on |
| Long parameter list | Introduce a parameter/value object |
| Feature envy (method mostly uses another object's data) | Move the method to that object |
| Repeated `switch`/`if` on a type code | Polymorphism or a strategy map |
| Primitive obsession (`string userId`, `int cents`) | Value objects with validation |
| Deep inheritance chain | Flatten into composition |
| Temporal coupling (must call `init()` before `run()`) | Establish validity in the constructor |
| Static/global mutable state | Inject a dependency |
| Comment explaining what a block does | Extract a well-named method |

## Testability as a Design Signal

- If a class is hard to unit test, it is usually over-coupled — treat that as a design defect, not a testing problem.
- Depend on injected abstractions for time, randomness, I/O, and network.
- If a test needs heavy mocking of internals, the boundary is in the wrong place.

## Review Checklist

- [ ] Each class has one clear responsibility and cohesive fields.
- [ ] Invariants established in the constructor; no observable invalid state.
- [ ] Internals encapsulated; no leaked mutable collections or Demeter chains.
- [ ] Composition used unless substitutability genuinely requires inheritance; hierarchies shallow.
- [ ] Dependencies injected as abstractions; no global/static mutable state or hidden construction.
- [ ] Domain concepts modeled as value objects/enums instead of primitives and boolean flags.
- [ ] Interfaces role-focused; no implementer stubbing out unsupported methods.
- [ ] Expected failures modeled in return types; exceptions specific and cause-preserving.
- [ ] Behavior lives with its data; no anemic model plus procedural service.

## Output

Produce a design that satisfies the checklist above, or report the specific smell found and its replacement (e.g. "type-code `switch` → polymorphic strategy", "`new SmtpClient()` inside constructor → inject `IEmailSender`", "`string currencyCode` → `Currency` value object", "5-level hierarchy → composed collaborators").
