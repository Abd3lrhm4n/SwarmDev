---
name: react-best-practices
description: "Write and review modern React (18/19) with function components and hooks: component composition, state colocation, correct useEffect/useMemo/useCallback usage, keys and lists, controlled inputs, context boundaries, data fetching, error boundaries, performance, and accessibility. Use for any React or Next.js implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# React Best Practices

Guidance for implementing and reviewing modern React. Function components and hooks only — no class components in new code. Follow the project's existing conventions where they differ.

## Component Design

- One responsibility per component; extract when a component grows several unrelated concerns.
- Separate **presentational** components (props in, JSX out) from components that own data fetching or state.
- Prefer composition and `children` over configuration flags; avoid boolean prop explosions.
- Never define a component inside another component's body — it remounts on every render.
- Type props with an explicit interface/type; avoid `React.FC` (it adds implicit `children`).

```tsx
type OrderRowProps = {
  order: Order;
  onSelect: (id: string) => void;
};

export function OrderRow({ order, onSelect }: OrderRowProps) {
  return (
    <button type="button" onClick={() => onSelect(order.id)}>
      {order.customer}
    </button>
  );
}
```

## State

- **Colocate state** as close to where it is used as possible; lift it only when a sibling genuinely needs it.
- Do not duplicate props in state — derive during render instead.
- Do not store derived values in state; compute them (memoize only if measurably expensive).
- Use `useReducer` when several fields change together or transitions have rules; `useState` for independent values.
- Always use the updater form when the next value depends on the previous: `setCount(c => c + 1)`.
- Treat state as immutable — never mutate arrays/objects in place.

## Effects

`useEffect` is for **synchronizing with an external system**, not for reacting to renders.

Do not use an effect to:
- transform data for rendering — compute it during render;
- handle a user event — put the logic in the event handler;
- reset state on prop change — use a `key` on the component instead.

Do use an effect for: subscriptions, event listeners, timers, imperative DOM/browser APIs, and non-React data sources.

- Always clean up: return a teardown for every subscription, listener, and timer.
- Include every reactive value in the dependency array; **never** silence the lint rule — restructure instead (move the function inside, wrap in `useCallback`, or extract it out of the component).
- Cancel or ignore stale async results (`AbortController` or an `ignore` flag) to avoid race conditions.

## Memoization

- Start without `useMemo`/`useCallback`; add them for measured hot paths, referential stability required by a dependency array, or props to a `memo`'d child.
- `React.memo` only helps when props are referentially stable — memoizing a component that receives a fresh object/callback each render is wasted work.
- Prefer fixing the render cause (splitting components, moving state down) over layering memoization on top.

## Lists and Keys

- Keys must be stable, unique, and derived from data — **never** the array index for lists that reorder, insert, or delete.
- Do not use `Math.random()` or a generated id created during render as a key.

## Forms and Inputs

- Keep inputs controlled unless there is a specific reason not to; do not switch between controlled and uncontrolled.
- Always pair `value` with `onChange`; use `defaultValue` for uncontrolled fields.
- For complex forms, use the project's form library rather than hand-rolling validation state.

## Context

- Context is for low-frequency, widely-shared values (theme, auth user, locale) — not a substitute for a state manager on hot-updating data.
- Split contexts by update frequency so a fast-changing value does not re-render every consumer.
- Memoize the context `value` object, otherwise every consumer re-renders on each provider render.

## Data Fetching and Async

- Prefer the project's data library (React Query/TanStack Query, SWR, RTK Query, framework loaders) over manual `useEffect` fetching.
- Handle all three states explicitly: loading, error, empty.
- Wrap risky subtrees in an error boundary; use `Suspense` where the project's data layer supports it.
- In Next.js/RSC projects, keep components server-side by default and add `'use client'` only where interactivity is required.

## Performance

- Fix the cause of re-renders before memoizing: move state down, pass `children` through, split components.
- Virtualize long lists rather than rendering thousands of nodes.
- Lazy-load heavy routes/components with `React.lazy` + `Suspense`.
- Avoid creating new object/array/function props inline for `memo`'d children.

## Accessibility

- Use semantic elements (`button`, `nav`, `label`) before ARIA attributes.
- Every interactive element must be keyboard reachable and have an accessible name.
- Associate labels with inputs via `htmlFor`/`id`.
- Never put `onClick` on a `div` in place of a `button`.

## Testing

- React Testing Library: query by role/label/text, not by test id where a semantic query exists.
- Test user-visible behavior, not internal state or hook internals.
- Use `userEvent` over `fireEvent`; use `findBy*` for async appearance instead of arbitrary waits.

## Review Checklist

- [ ] No component defined inside another component; props explicitly typed.
- [ ] State colocated, not duplicated from props, and derived values computed rather than stored.
- [ ] Effects only synchronize with external systems, clean up, and have complete dependency arrays with no lint suppressions.
- [ ] Async effects guard against stale/racing responses.
- [ ] Keys are stable data-derived ids, not indices.
- [ ] Context values memoized and split by update frequency.
- [ ] Loading, error, and empty states all handled.
- [ ] Memoization justified rather than reflexive.
- [ ] Interactive UI is semantic, labeled, and keyboard accessible.

## Output

Produce React that follows the project's existing structure and passes its lint rules, or report the specific anti-pattern found and its replacement (e.g. "derived state in `useEffect` → compute during render", "index as key → stable id", "`eslint-disable react-hooks/exhaustive-deps` → restructure dependencies", "`div` with `onClick` → `button`").
