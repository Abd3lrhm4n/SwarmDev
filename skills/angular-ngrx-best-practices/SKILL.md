---
name: angular-ngrx-best-practices
description: "Write and review Angular + NgRx code: store slice design with createFeature/createActionGroup, reducer purity, selector composition, effect patterns, entity adapters, facades, standalone components, signals, OnPush change detection, RxJS subscription hygiene, and store testing. Use for any Angular/NgRx implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# Angular + NgRx Best Practices

Guidance for implementing and reviewing Angular applications that use NgRx. Follow the project's existing slice layout (see the `angular-ngrx-structure` skill to locate it) — consistency with the codebase beats the defaults here.

## What Belongs in the Store

Put in the store only state that is **shared across components, survives navigation, or must be debuggable/replayable**.

Keep out of the store: transient UI toggles local to one component, form field values before submit (use reactive forms), and derived data (use a selector instead of storing it).

## Actions

- Actions are **events, not commands** — name them after what happened, not what should change.
- Use the `[Source] Event` convention and `createActionGroup`.
- Never reuse one action across unrelated sources; add a new action instead.

```ts
export const ordersPageActions = createActionGroup({
  source: 'Orders Page',
  events: {
    Opened: emptyProps(),
    'Order Selected': props<{ id: string }>(),
  },
});

export const ordersApiActions = createActionGroup({
  source: 'Orders API',
  events: {
    'Load Succeeded': props<{ orders: Order[] }>(),
    'Load Failed': props<{ error: string }>(),
  },
});
```

## Reducers and State

- Reducers must be **pure and synchronous**: no HTTP, no `Date.now()`, no randomness, no service calls.
- Never mutate state — return new objects; let the reducer own immutability.
- Prefer `createFeature` so the feature key, reducer, and base selectors stay in one place.
- Use `createEntityAdapter` for collections instead of hand-managed arrays; keep normalized data.
- Model loading as a status union (`'idle' | 'loading' | 'loaded' | 'error'`) rather than parallel booleans.

```ts
export const ordersFeature = createFeature({
  name: 'orders',
  reducer: createReducer(
    initialState,
    on(ordersPageActions.opened, (state) => ({ ...state, status: 'loading' as const })),
    on(ordersApiActions.loadSucceeded, (state, { orders }) =>
      adapter.setAll(orders, { ...state, status: 'loaded' as const })),
    on(ordersApiActions.loadFailed, (state, { error }) => ({ ...state, status: 'error' as const, error })),
  ),
});
```

## Selectors

- Components read **only** through selectors — never reach into raw state.
- Compose with `createSelector`; keep projector functions cheap and pure.
- Put derivation, filtering, and joining in selectors, not in components or reducers.
- Use `createSelectorFactory`/parameterized selector factories for per-item selectors instead of filtering in the template.

## Effects

- Effects own **all** side effects: HTTP, navigation, storage, timers, toasts.
- Choose the flattening operator deliberately:
  - `switchMap` — cancel the previous request (typeahead, latest-wins loads).
  - `concatMap` — preserve order, never drop (writes, sequential commands).
  - `exhaustMap` — ignore while in-flight (submit buttons, login).
  - `mergeMap` — genuinely independent parallel work only.
- **Always catch errors inside the inner observable** with `catchError` so the effect stream is not killed.
- Effects should dispatch a follow-up action; use `{ dispatch: false }` for terminal side effects (navigation, logging) and say so explicitly.
- Do not put business rules in effects that belong in a reducer or selector.

```ts
readonly loadOrders$ = createEffect(() =>
  this.actions$.pipe(
    ofType(ordersPageActions.opened),
    switchMap(() =>
      this.orders.getAll().pipe(
        map((orders) => ordersApiActions.loadSucceeded({ orders })),
        catchError((err: unknown) =>
          of(ordersApiActions.loadFailed({ error: toMessage(err) }))),
      ),
    ),
  ),
);
```

## Components

- Standalone components by default; `changeDetection: ChangeDetectionStrategy.OnPush` everywhere.
- Split **container** (dispatches, selects) from **presentational** (inputs/outputs only) components.
- Prefer `store.selectSignal(...)` / signals over manual subscriptions in modern Angular; otherwise use the `async` pipe.
- If you must subscribe manually, use `takeUntilDestroyed()` — never leave an unmanaged subscription.
- Use `inject()` over constructor parameter injection in new code.
- Never call `store.select(...).subscribe()` to grab a value and then dispatch based on it; express it as an effect or `concatLatestFrom`.

## Facades

- A facade is optional. Use one when it removes real duplication across many components; don't add a pass-through layer that only forwards single calls.
- If facades are the project convention, keep them consistent — components should not mix facade and direct store access.

## Local State

- Use `ComponentStore` or `@ngrx/signals` `signalStore` for state scoped to a component subtree that never needs to be global.
- Do not push a component's private UI state into the global store just for convenience.

## Testing

- Reducers: pure input/output assertions — dispatch an action against a known state, assert the next state.
- Selectors: call the projector directly with fake inputs; no store needed.
- Effects: `provideMockActions` with marble tests or plain observables; assert emitted actions, including the failure path.
- Components: `provideMockStore` with `overrideSelector`; assert dispatched actions rather than internal state.

## Review Checklist

- [ ] Actions are events named `[Source] Event`, not shared command-style actions.
- [ ] Reducers pure, immutable, side-effect free; `createFeature`/entity adapter used for collections.
- [ ] Derived data lives in selectors, not in state or components.
- [ ] Every effect catches errors inside the inner observable and uses the right flattening operator.
- [ ] Components are `OnPush`, read via signals/`async` pipe, and have no leaked subscriptions.
- [ ] No component reaches into raw state or performs side effects itself.
- [ ] Only genuinely shared/persistent state is in the global store.
- [ ] Reducer, selector, and effect tests cover both success and failure paths.

## Output

Produce Angular/NgRx code consistent with the project's existing slice layout, or report the specific anti-pattern found and its replacement (e.g. "`mergeMap` on a submit effect → `exhaustMap`", "`catchError` outside inner pipe → move inside", "boolean `loading`/`error` pair → status union", "manual `subscribe` → `async` pipe or `takeUntilDestroyed`").
