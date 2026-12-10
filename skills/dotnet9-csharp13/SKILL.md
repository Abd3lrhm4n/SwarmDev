---
name: dotnet9-csharp13
description: "Follow modern C# 13 / .NET 9 idioms and conventions when writing or reviewing C# code: primary constructors, collection expressions, pattern matching, records, nullable reference types, async best practices, and current BCL APIs. Use for any C#/.NET implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# .NET 9 / C# 13 Idioms

Guidance for writing idiomatic, modern C# on .NET 9. Apply these when implementing or reviewing C# code. If the target project pins an older language version or has explicit conventions, honor those instead and note the mismatch.

## Language Features to Prefer

### Primary constructors
Use primary constructors for concise dependency injection and simple value capture.

```csharp
public sealed class OrderService(IOrderRepository repository, ILogger<OrderService> logger)
{
    public async Task<Order?> GetAsync(int id, CancellationToken ct) =>
        await repository.FindAsync(id, ct);
}
```

### Collection expressions
Use `[...]` collection expressions and the spread element instead of verbose initializers.

```csharp
int[] ids = [1, 2, 3];
List<string> names = [..existing, "new"];
```

### Records for data
Use `record` / `record struct` for immutable data and DTOs; rely on value equality and `with` expressions.

```csharp
public record OrderSummary(int Id, string Customer, decimal Total);
var updated = summary with { Total = newTotal };
```

### Pattern matching
Prefer switch expressions, property patterns, list patterns, and relational patterns over long `if/else` chains.

```csharp
string Describe(Shape s) => s switch
{
    Circle { Radius: > 0 } c => $"circle r={c.Radius}",
    Rectangle r            => $"rect {r.Width}x{r.Height}",
    _                       => "unknown",
};
```

### Nullable reference types
Keep `<Nullable>enable</Nullable>`. Model absence with `?`, avoid `!` (null-forgiving) except at proven-safe boundaries, and guard at system edges.

### Other C# 13 conveniences
- `params` collections (spans/`IEnumerable`) where it improves call sites.
- `field` keyword in property accessors when appropriate.
- `using` declarations and `await using` for deterministic disposal.
- Target-typed `new()` where the type is obvious.
- Raw string literals (`"""..."""`) for JSON, SQL, and multiline text.

## Async and Concurrency

- Async all the way; never `.Result` / `.Wait()` / `.GetAwaiter().GetResult()` on hot paths.
- Accept and honor `CancellationToken` on I/O-bound public async methods.
- Use `ValueTask` only where profiling justifies it.
- Prefer `IAsyncEnumerable<T>` with `await foreach` for streamed sequences.
- Avoid `async void` except event handlers.

## BCL / Runtime APIs

- Prefer `System.Text.Json` over Newtonsoft unless the project standardizes otherwise.
- Use `TimeProvider` for testable time instead of `DateTime.Now`.
- Use `Span<T>` / `Memory<T>` and `ArrayPool<T>` on measured hot paths only.
- Prefer `HttpClientFactory`-managed clients over `new HttpClient()` per call.
- Use `LoggerMessage` source generators or structured logging templates, not string interpolation in log calls.

## Style and Structure

- `sealed` classes by default unless designed for inheritance.
- `readonly` fields and immutable state where practical.
- File-scoped namespaces.
- Expression-bodied members for one-liners.
- Keep methods small and single-purpose; extract private helpers over deep nesting.

## Review Checklist

- [ ] Primary constructors used for straightforward DI/value capture.
- [ ] Collection expressions instead of verbose initializers.
- [ ] Records for immutable DTOs/value types.
- [ ] Pattern matching replaces long conditional chains where clearer.
- [ ] Nullable annotations correct; no gratuitous `!`.
- [ ] Async paths cancellation-aware and non-blocking.
- [ ] Modern BCL APIs (`System.Text.Json`, `TimeProvider`, `HttpClientFactory`) used.
- [ ] `sealed` / `readonly` / file-scoped namespaces applied by default.

## Output

Produce C# that compiles and follows the idioms above, or report the specific outdated pattern found and its modern replacement (e.g. "constructor boilerplate → primary constructor", "`DateTime.Now` → inject `TimeProvider`").
