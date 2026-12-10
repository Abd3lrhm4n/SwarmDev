# Fluid specifics: differences, host options, C# integration

Contents: Fluid vs Shopify Liquid · host options that change what is valid · strict modes · 2.x vs 3.0 APIs · parse/render harness · custom filters · untrusted templates · CLI

Source of truth: https://github.com/sebastienros/fluid (README). The README on `main` describes Fluid 3.0 (in development). Stable releases are on NuGet.org as `Fluid.Core`. Always check which version the project references.

## Fluid vs Shopify Liquid

| Area | Fluid behaviour |
|------|-----------------|
| Unknown filter | Returns input unchanged. No error unless `WithStrictFilters()` |
| Undefined variable | Renders empty. No error unless `WithStrictVariables()` (throws `FluidException`) or an `Undefined` delegate is set |
| Member names | Case-sensitive as written in C#. Change with `WithModelNamesComparer(...)` (e.g. camelCase) |
| Culture | Invariant by default (`1234.56`, English month names). Set with `WithCultureInfo` |
| Time zone | Context time zone is used when parsing zone-less date strings. It does not convert on output: use `\| time_zone: 'Europe/Zurich'` |
| `date` vs `format_date` | `date` = Ruby strftime. `format_date` = .NET format strings |
| Output encoding | None by default. MVC view engine uses HTML encoding. `raw` filter / `{% raw %}` bypass it |
| `and`/`or` | Right to left, no parentheses unless `AllowParentheses` |
| Functions / `macro` / `from` | Off unless `AllowFunctions` |
| `include` / `render` / `from` | Need a file provider. Default provider finds nothing |
| Extra operators | `startswith`, `endswith` |
| Extra filters | `format_date`, `format_number`, `format_string`, `time_zone`, `json`, `raw`; opt-in money and color filters |
| JSON models | `JsonObject` / `JsonArray` map to Liquid dictionaries / arrays. JSON date strings work directly with `date` |
| Execution limits | `MaxRecursion` = 100 by default. `MaxSteps`, `MaxOutputSize`, `MaxCollectionSize` unlimited by default |

When behaviour is uncertain, the README suggests verifying against the reference Shopify implementation (https://shopify.dev/docs/api/liquid), and Fluid's own tests compare to it. Where the two disagree on a Fluid-only feature, follow Fluid.

## Host options that change what is valid

Parser options (construct `FluidParser` once, reuse it):

```csharp
var parser = new FluidParser(new FluidParserOptions
{
    AllowFunctions = true,     // macro, from, name(args) calls
    AllowParentheses = true    // grouping in and/or and filter args
});
```

If a template uses these and the parser wasn't configured, the result is a parse error.

If you cannot see the host code, **write the template without them**, or say clearly which options it requires.

## Strict modes (use them while authoring)

```csharp
var options = new TemplateOptionsBuilder()   // 3.0 API
    .WithStrictVariables()   // undefined variable throws FluidException "Undefined variable 'x'"
    .WithStrictFilters()     // unknown filter throws FluidException "Undefined filter 'x'"
    .Build();
```

Enable both in tests and during development to turn silent wrong output into an error. The CLI equivalent is `--strict`.

To list every missing variable instead of failing on the first, set an `Undefined` delegate that records the name and returns `NilValue.Instance`.

## Version differences in C# (check the csproj)

Template syntax is the same across versions. The C# configuration API is not, so match the project's version.

Fluid 3.0 (README on `main`):

```csharp
private static readonly FluidParser Parser = new();
private static readonly TemplateOptions Options = new TemplateOptionsBuilder()
    .WithCultureInfo(new CultureInfo("en-US"))
    .AddFilter("downcase", Downcase)
    .ConfigureMemberAccess(s => s.Register<Person>())   // only needed for custom mappings / AOT
    .Build();                                           // immutable, thread-safe, reuse it

var context = new TemplateContext(model, Options);       // new per render
```

- Built-in value types have private constructors: use `StringValue.Create("x")`, `ArrayValue.Create(...)`, `NilValue.Instance`, `BooleanValue.True`. `StringValue.Create(null)` returns `nil`; use `StringValue.Empty` for an empty string.
- Models are readable through public properties and fields without prior registration (reflection fallback). Prefer a dedicated model type for untrusted templates, and `[FluidRegister]` + the source generator for NativeAOT/trimming.

Fluid 2.x (current NuGet stable at the time of writing; confirm in the project):

```csharp
private static readonly FluidParser Parser = new();
var options = new TemplateOptions { CultureInfo = new CultureInfo("en-US") };
options.Filters.AddFilter("downcase", Downcase);
options.MemberAccessStrategy.Register<Person>();         // allow-list types explicitly
var context = new TemplateContext(model, options);
```

- In 2.x, model types generally must be registered (`MemberAccessStrategy.Register<T>()`) or the template sees nothing. An all-empty render with a correct template often means this.
- If unsure which version, look at which of `TemplateOptionsBuilder` or `new TemplateOptions()` + `MemberAccessStrategy` the codebase already uses, and copy that style.

## Parse and render harness (use when the CLI is unavailable)

```csharp
using Fluid;

var parser = new FluidParser();
var source = File.ReadAllText(args[0]);

try
{
    var template = parser.Parse(source);          // throws ParseException with position
    var options = new TemplateOptionsBuilder()
        .WithStrictVariables()
        .WithStrictFilters()
        .Build();
    var context = new TemplateContext(model, options);   // model: your object or JsonObject
    Console.WriteLine(await template.RenderAsync(context));
}
catch (ParseException ex)
{
    var p = ex.Position;
    Console.WriteLine($"Parse error at line {p?.Line}, column {p?.Column}: {ex.Message}");
}
catch (FluidException ex)
{
    Console.WriteLine($"Render error: {ex.Message}");
}
```

`parser.TryParse(source, out var template, out var error)` is the non-throwing form: `error` is a string. Line and column in `ParseException.Position` are one-based. Use `RenderAsync` rather than `Render` when any filter, provider, or accessor is async.

To use a `JsonObject` as the model: `JsonNode.Parse(json).AsObject()`.

## Custom filters

Signature: `(FluidValue input, FilterArguments arguments, TemplateContext context) => ValueTask<FluidValue>`.

```csharp
public static ValueTask<FluidValue> Shout(FluidValue input, FilterArguments args, TemplateContext ctx)
    => StringValue.Create(input.ToStringValue(ctx).ToUpperInvariant() + "!");   // 3.0
```

Register on the options builder, then call in templates as `{{ name | shout }}`. Arguments: `args.At(0)`, `args["named"]`. Return `NilValue.Instance` for nil. Honor `context.CancellationToken` in long work. Remember to tell the user a custom filter must be registered on the host, or the template silently passes input through.

## Untrusted or user-authored templates

Fluid is a template engine, not a sandbox. If the template text comes from end users, recommend (from the README):

1. Cap template length before parsing.
2. Pass a dedicated model with only permitted data. Never entities, services, config, or secrets.
3. Set `WithMaxRecursion`, `WithMaxSteps`, `WithMaxOutputSize`, `WithMaxCollectionSize`.
4. Set a per-render cancellation deadline on `TemplateContext.CancellationToken`.
5. Keep the default (empty) file provider unless partials are required, and then use a tenant-scoped allow-list provider.
6. Expose only trusted custom filters and tags.

## Thread safety and caching

- `FluidParser`: thread-safe, expensive to create. Make it a singleton/static.
- Parsed `IFluidTemplate`: thread-safe, cache and reuse it.
- `TemplateOptions`: immutable (3.0), create once.
- `TemplateContext`: **not** thread-safe. Create a new one for every render.

## Command-line tool

```bash
dotnet tool install -g Fluid.Core.Tool
liquid page.liquid --validate                         # parse only
echo '{"name":"World"}' | liquid -e "Hello {{ name | upcase }}!"
liquid page.liquid --data model.json --output out.html --strict
liquid page.liquid --data model.json -I ./partials    # include path for include/render
```

Options: `-t/--template`, `-e/--inline`, `-d/--data`, `-o/--output`, `-s/--set key=value`, `-I/--include-path`, `--culture`, `--timezone`, `--strict`, `--env`, `--validate`, `--max-steps`, `--max-recursion`. Exit codes: 0 success, 1 template/data/render error, 2 usage error. JSON root-object properties become top-level variables. The tool exposes JSON-derived data only, so it cannot exercise .NET-type-specific behaviour such as custom accessors or custom filters.

## Compiled templates (source generator)

If the project uses `[FluidTemplates("Templates/*.liquid")]`, templates are compiled at build time, so syntax errors fail the build. Restrictions: no custom tags or operators, no `tablerow`, `ifchanged`, or `doc`; `include`/`from` paths must be string literals.