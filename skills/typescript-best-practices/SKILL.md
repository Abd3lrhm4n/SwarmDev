---
name: typescript-best-practices
description: "Write and review idiomatic, strict TypeScript: strict compiler settings, type-vs-interface choices, discriminated unions, generics, narrowing, avoiding any/casts, module and error-handling conventions. Use for any TypeScript or TSX implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# TypeScript Best Practices

Guidance for writing type-safe, maintainable TypeScript. Apply when implementing or reviewing `.ts`/`.tsx` code. Framework-specific rules (Angular, React) live in their own skills — this covers the language itself. Project conventions in `tsconfig.json` and the ESLint config take precedence.

## Compiler Baseline

Assume and preserve strict settings; do not weaken them to make code compile.

- `strict: true` (implies `strictNullChecks`, `noImplicitAny`, `strictFunctionTypes`).
- `noUncheckedIndexedAccess`, `noImplicitOverride`, `exactOptionalPropertyTypes` where the project enables them.
- Never add `// @ts-ignore`; use `// @ts-expect-error` with a comment only when the error is genuinely expected and temporary.

## Typing Discipline

- **Never use `any`.** Use `unknown` at boundaries and narrow before use.
- Avoid type assertions (`as`). Prefer narrowing, user-defined type guards, or fixing the source type.
- Let inference work for locals and return values of trivial functions; annotate exported function signatures explicitly.
- `interface` for object shapes that may be extended or implemented; `type` for unions, intersections, mapped and conditional types.
- Use `readonly` and `as const` for data that must not mutate.

```ts
type Result<T> =
  | { ok: true; value: T }
  | { ok: false; error: Error };

function isOk<T>(r: Result<T>): r is { ok: true; value: T } {
  return r.ok;
}
```

## Discriminated Unions Over Optional Soup

Model mutually exclusive states as a tagged union instead of an object full of optional fields, and exhaust it with a `switch`.

```ts
type LoadState =
  | { status: 'idle' }
  | { status: 'loading' }
  | { status: 'loaded'; items: readonly Item[] }
  | { status: 'error'; message: string };

function render(state: LoadState): string {
  switch (state.status) {
    case 'idle': return '';
    case 'loading': return 'Loading…';
    case 'loaded': return `${state.items.length} items`;
    case 'error': return state.message;
    default: {
      const never: never = state;
      return never;
    }
  }
}
```

## Generics and Utility Types

- Add a type parameter only when it connects two positions; a single-use `T` is usually a sign it should be a concrete type.
- Constrain type parameters (`<T extends object>`) instead of leaving them open.
- Reuse built-ins — `Pick`, `Omit`, `Partial`, `Required`, `Record`, `ReturnType`, `Awaited` — before hand-writing mapped types.
- Derive types from a single source of truth (`typeof`, `keyof`, schema inference) rather than duplicating shapes.

## Null Safety

- Prefer `?.` and `??` over truthiness checks that also swallow `0` and `''`.
- Avoid the non-null assertion `!`; narrow with an explicit guard and throw a meaningful error when the value is genuinely required.
- Distinguish `null` (deliberate absence) from `undefined` (not set) and be consistent within a module.

## Async and Errors

- Always `await` or explicitly `void` a promise; never leave a floating promise.
- Type `catch` parameters as `unknown` and narrow (`err instanceof Error`) before touching properties.
- Use `Promise.all` / `Promise.allSettled` for independent work instead of sequential `await`s in a loop.
- Do not mix callbacks and promises in the same API surface.

## Modules and Structure

- Named exports over default exports; one primary concept per file.
- `import type { ... }` for type-only imports so they are erased at build time.
- No barrel-file cycles; keep public surface explicit.
- Keep files free of side effects at import time.

## Review Checklist

- [ ] No `any`, no `@ts-ignore`, no gratuitous `as` casts or `!` assertions.
- [ ] Exported signatures explicitly annotated; inference used for trivial locals.
- [ ] Mutually exclusive states modeled as discriminated unions and exhaustively handled.
- [ ] `unknown` + narrowing used at untyped boundaries (JSON, `catch`, third-party).
- [ ] Immutability expressed via `readonly` / `as const` where it matters.
- [ ] No floating promises; independent async work parallelized.
- [ ] Types derived from one source of truth rather than duplicated.

## Output

Produce TypeScript that compiles under `strict` with no suppressions, or report the specific unsafe pattern found and its replacement (e.g. "`as User` cast → type guard", "optional-field object → discriminated union", "`catch (e: any)` → `catch (e: unknown)` + `instanceof` narrowing").
