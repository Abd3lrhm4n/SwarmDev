---
name: fluid-templates
description: Write, fix, review, and validate Liquid templates for Fluid (sebastienros/fluid), the .NET Liquid template engine, so they parse and render without errors. Use this skill whenever the user or agent needs to create or edit a .liquid file, an email/report/HTML/JSON/text template, a Liquid template string for a C# or ASP.NET app, an Orchard Core, Elsa, FluentEmail or Semantic Kernel prompt template, or when someone mentions Fluid, FluidParser, TemplateContext, "Liquid template in .NET", ParseException, or asks to debug a template that renders empty or throws. Use it even if they just say "Liquid template" and the project is .NET, because Fluid differs from Shopify/Ruby Liquid in ways that cause silent failures.
---

# Fluid template authoring

Fluid is a .NET implementation of Liquid. Templates fail in three ways, and each needs a different defence:

1. **Parse errors**: a syntax slip (`elseif`, `&&`, a missing `endif`). The parser rejects the template.
2. **Disabled-by-default features**: valid Liquid-like syntax that Fluid only accepts when the host enables it (functions/`macro`, parentheses, `include`/`render` file access, `layout`/`section`).
3. **Silent wrong output**: Fluid is lenient by default. An unknown filter returns its input unchanged, an undefined variable renders as an empty string, and member names are case-sensitive. These produce no error at all, so the template looks fine and is wrong.

Write templates so none of the three can happen, then prove it by validating against a real parser.

## Workflow

### 1. Gather context before writing anything

Guessing here is the main source of broken templates. Establish, from the conversation or the project files:

- **Fluid version**: check the `.csproj` / `Directory.Packages.props` for `Fluid.Core`. 2.x and 3.0 have different C# APIs (see `references/fluid-specifics.md`). Syntax inside templates is the same.
- **The data model**: exact property names, casing, nesting, and which are collections. If the user hasn't given a model or sample JSON, ask for one or state the assumed shape explicitly. Never invent property names and present them as fact.
- **Host configuration**: are functions (`AllowFunctions`), parentheses (`AllowParentheses`), a file provider (for `include`/`render`), strict modes, an HTML encoder, a culture or time zone configured? If unknown, write the template to not depend on them, or list what it needs.
- **Output target**: HTML (encoding matters), email, plain text, JSON, code generation. This decides whitespace handling and escaping.

### 2. Write using the safe subset

Stay inside the constructs documented in `references/syntax.md`. Apply the rules below. When a task seems to need something outside the subset, check `references/fluid-specifics.md` for how Fluid handles it before improvising.

### 3. Lint

```bash
python scripts/lint_liquid.py path/to/template.liquid      # or - for stdin
```

It catches unbalanced blocks, misplaced `else`/`elsif`/`when`, non-Liquid operators, filter call syntax errors, arithmetic operators, features that need host opt-in, and unknown filter names. Fix every `ERROR`. Read every `WARN` and either fix it or consciously accept it. The linter is static and cannot prove a template renders correctly, so it never replaces step 4.

### 4. Validate with the real parser

Prefer the Fluid CLI, which uses the real parser:

```bash
dotnet tool install -g Fluid.Core.Tool          # once
liquid page.liquid --validate                   # parse only
liquid page.liquid --data model.json --strict   # render with sample data
```

`--strict` makes undefined variables throw, which exposes typos and casing mistakes that would otherwise render blank. Exit code 0 is success, 1 is a template/data/render error, 2 is a usage error. `scripts/validate.sh` wraps lint plus CLI and falls back gracefully if `liquid` is missing.

If neither `dotnet` nor `liquid` is available, say so plainly, deliver the template as "linted but not parser-verified", and include the C# harness from `references/fluid-specifics.md` so the user can verify it in one step. Do not claim the template was tested when it wasn't.

### 5. Check the rendered output

Look at whitespace (stray blank lines from tags on their own line), encoding (`&lt;` where HTML was intended, or unescaped user text in HTML), empty values (a blank where data should be means a name or casing mismatch), and number/date formatting.

### 6. Report

Give the template, then a short note covering: assumed data model, any host options it needs (functions, parentheses, file provider, encoder), and how it was validated.

## Rules that prevent most errors

Syntax:
1. Spell it `elsif`, never `elseif`, `elif`, or `else if`. Every block closes with `end` + its name: `endif`, `endunless`, `endcase`, `endfor`, `endcapture`, `endraw`, `endcomment`, `endtablerow`, `endmacro`.
2. Combine conditions with `and` / `or`, never `&&` / `||`. There is no `not` and no ternary `?:`. For negation use `unless`, `!=`, or `== false`.
3. Without `AllowParentheses`, `and`/`or` evaluate right to left and parentheses are a parse error. Avoid mixing `and` with `or` in one condition. Nest `if` blocks or compute a boolean with `assign` in steps.
4. There are no arithmetic operators. `{{ a + b }}` is invalid. Use filters: `{{ a | plus: b }}`, `minus`, `times`, `divided_by`, `modulo`. Chains run left to right.
5. Filter arguments follow a colon, comma-separated: `{{ x | truncate: 20, '...' }}`. Never `| truncate(20)` or `| truncate 20`.
6. `assign` target is a bare name: `{% assign total = a | plus: b %}`. No `assign a.b = 1`, no `+=`.
7. Strings use single or double quotes. Don't rely on backslash escapes. To put a quote inside a string, use the other quote type, or build the string with `capture`.
8. Outside the opt-in features, there are no function calls: `{{ name(x) }}` is a parse error unless `AllowFunctions` is on.

Semantics:
9. Only `nil` and `false` are falsy. `0`, `""`, and `[]` are **truthy**. To test for emptiness use `{% if x != blank %}`, `x == empty`, or `x.size > 0`.
10. Integer divided by integer is integer division: `{{ 7 | divided_by: 2 }}` gives `3`. Use `2.0` for a fractional result.
11. Member names are case-sensitive by default. Match the model exactly (`Person.FirstName`), unless the host set a comparer such as camelCase. Confirm with `--strict`.
12. Don't depend on an unknown filter failing loudly. By default it silently passes the input through. Use only standard filters from `references/syntax.md`, filters the host registered, or ones the user named.
13. Guard optional data with `default`: `{{ user.nickname | default: user.name }}`. Guard collections with `{% if items.size > 0 %}` or a `{% for %}...{% else %}...{% endfor %}`.
14. Dates: `date` uses Ruby strftime codes (`%Y-%m-%d`), `format_date` uses .NET format strings (`yyyy-MM-dd`). Mixing the two gives wrong output with no error. Default culture is invariant.
15. Output is **not** encoded unless the host passes an encoder. In HTML templates fed untrusted data, ask whether an encoder is on. If not, add `| escape`. If an encoder is on, add `| raw` only for content known to be safe HTML.
16. Use whitespace control (`{%- ... -%}`, `{{- ... -}}`) on tags that sit on their own lines, so blocks don't leave blank lines in the output.

Host-dependent features (state the requirement in your report whenever you use one):
17. `{% macro %}`, `{% from %}`, and function-call syntax need `AllowFunctions = true`.
18. `{% include %}` and `{% render %}` need a configured file provider, and the partial must exist at that path. `render` gets an isolated scope: pass what it needs as arguments. `include` shares the caller's scope.
19. `{% layout %}`, `{% renderbody %}`, `{% section %}`, `{% rendersection %}` exist only in the Fluid view engine / MVC view engine.
20. Money and color filters are opt-in (`WithMoneyFilters()`, `WithColorFilters()`).

## Reference files

- `references/syntax.md`: every tag, operator, and standard filter, with correct and incorrect forms. Read this when writing anything beyond trivial output.
- `references/fluid-specifics.md`: how Fluid differs from Shopify Liquid, host options, strict modes, 2.x vs 3.0 C# APIs, a parse/render harness, and safe handling of untrusted templates. Read this when the task touches C# code, configuration, or custom filters/tags.
- `references/common-errors.md`: error message or symptom → cause → fix. Read this first when debugging an existing template.

## Example

User: "Order confirmation email in Liquid for our .NET app. Model has `Customer.Name`, `Order.Items` (each with `Name`, `Qty`, `Price`), `Order.Total`."

Good output (after lint + validate):

```liquid
Hi {{ Customer.Name | default: 'there' }},

Thanks for your order. Here's what you bought:
{% for item in Order.Items -%}
- {{ item.Qty }} x {{ item.Name }}: {{ item.Price | times: item.Qty | format_number: 'N2' }}
{% else -%}
(no items)
{% endfor -%}

Total: {{ Order.Total | format_number: 'N2' }}
```

Report notes: assumed member names are case-sensitive PascalCase as given; `format_number` uses .NET format strings and the invariant culture unless configured; output is plain text so no encoder is needed (add `| escape` per value if this is sent as HTML).