---
name: react-redux-best-practices
description: "Write and review Redux state in React apps using Redux Toolkit: slice design with createSlice, typed hooks, memoized selectors, createAsyncThunk vs RTK Query, entity adapters, normalization, immutability rules, middleware, and store testing. Use for any Redux/RTK implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# React + Redux Best Practices

Guidance for implementing and reviewing Redux state in React applications. **Redux Toolkit (RTK) is the baseline** — hand-written action type constants, switch reducers, and manual `connect` wiring are legacy patterns; do not write new code that way. Follow the project's existing slice layout where it differs.

## What Belongs in Redux

Put in Redux state that is **shared across distant components, needs to persist across route changes, or must be inspectable/time-travelable**.

Keep out: component-local UI state (use `useState`), server cache handled by RTK Query/React Query, form field values before submit, and derived data (use a selector).

## Store and Slices

- One `configureStore` with slice reducers; never hand-roll `createStore` + `applyMiddleware`.
- Keep the default middleware (serializability and immutability checks) enabled; if you must disable a check, scope it narrowly and comment why.
- One `createSlice` per domain concept, colocated with its selectors and thunks in a feature folder.
- Export the action creators RTK generates — do not write action type strings by hand.

```ts
const ordersSlice = createSlice({
  name: 'orders',
  initialState,
  reducers: {
    orderSelected(state, action: PayloadAction<string>) {
      state.selectedId = action.payload;
    },
  },
  extraReducers: (builder) => {
    builder
      .addCase(fetchOrders.pending, (state) => { state.status = 'loading'; })
      .addCase(fetchOrders.fulfilled, (state, action) => {
        state.status = 'loaded';
        ordersAdapter.setAll(state, action.payload);
      })
      .addCase(fetchOrders.rejected, (state, action) => {
        state.status = 'error';
        state.error = action.error.message ?? 'Unknown error';
      });
  },
});
```

## Reducers and Immutability

- Reducers must be pure: no fetching, no `Date.now()`, no randomness, no dispatching.
- Inside `createSlice` you may write "mutating" code — Immer produces the new state. **Do not mix**: either mutate the draft or return a new object, never both in the same case.
- Never mutate state outside a reducer (no `state.items.push(...)` from a component or thunk).
- Do not put non-serializable values (class instances, `Date`, `Promise`, functions) in state or action payloads.

## Normalization

- Use `createEntityAdapter` for collections; store entities by id and keep arrays of ids for ordering.
- Do not nest server data deeply — flatten relationships and reference by id.
- Use the adapter's generated selectors (`getSelectors`) rather than hand-written lookups.

## Selectors and Hooks

- Define **typed** hooks once and use them everywhere:

```ts
export const useAppDispatch: () => AppDispatch = useDispatch;
export const useAppSelector: TypedUseSelectorHook<RootState> = useSelector;
```

- Export selectors from the slice file; components should not know the state shape.
- Select the narrowest value needed — selecting a whole slice re-renders on every unrelated change.
- **Never return a new object/array from a `useSelector` without memoization** — it re-renders on every action. Use `createSelector` or `useSelector(fn, shallowEqual)`.
- Use `createSelector` for expensive derivation; skip memoization for trivial field access.

## Async Logic

- **Server data caching → RTK Query.** It handles caching, invalidation, loading flags, and dedup; do not hand-write thunks + slices that only mirror an endpoint.
- **Non-cache async workflows → `createAsyncThunk`.** Handle `pending`/`fulfilled`/`rejected` in `extraReducers`; model status as a union (`'idle' | 'loading' | 'loaded' | 'error'`), not parallel booleans.
- Use `rejectWithValue` to carry a typed error payload rather than throwing raw errors.
- Use `condition` to avoid duplicate in-flight requests.
- Keep business rules in reducers/selectors; keep thunks as orchestration.
- Do not dispatch from inside a reducer or subscribe to the store manually in components.

## Components

- Use hooks (`useAppSelector`/`useAppDispatch`), not `connect`/`mapStateToProps` in new code.
- Dispatch plain action creators from event handlers; avoid dispatching from `useEffect` when a handler will do.
- Keep presentational components store-free — pass data and callbacks as props.

## Middleware and DevTools

- Use `createListenerMiddleware` for reactive side effects instead of ad-hoc subscriptions or sagas in new code.
- Keep Redux DevTools enabled in development only.
- Don't log or persist state containing tokens, credentials, or PII.

## Testing

- Reducers: call the reducer with a known state and action; assert the next state.
- Selectors: call with a fake `RootState`; test the memoized projector directly.
- Thunks: dispatch against a real store built by `configureStore` with mocked API, and assert resulting state — prefer this over asserting dispatched-action sequences.
- Components: render with a real store (`Provider` + a test store factory) rather than a mock store.

## Review Checklist

- [ ] RTK `createSlice`/`configureStore` used; no hand-written action constants or switch reducers.
- [ ] Only genuinely shared/persistent state in Redux; server cache handled by RTK Query.
- [ ] Reducers pure; no mixing draft mutation with returning new state; nothing non-serializable in state or payloads.
- [ ] Collections normalized via `createEntityAdapter`.
- [ ] Typed `useAppSelector`/`useAppDispatch` hooks used; selectors exported from the slice.
- [ ] No unmemoized object/array returned from `useSelector`.
- [ ] Async status modeled as a union; errors carried via `rejectWithValue`.
- [ ] Default middleware checks left enabled; no secrets in persisted/logged state.
- [ ] Reducer, selector, and thunk tests cover success and failure paths.

## Output

Produce Redux code consistent with the project's slice layout, or report the specific anti-pattern found and its replacement (e.g. "manual thunk mirroring an endpoint → RTK Query", "`useSelector` returning `.map(...)` → `createSlice` selector with `createSelector`", "boolean `isLoading`/`isError` pair → status union", "`connect` HOC → typed hooks").
