# Common Fluid errors: symptom → cause → fix

Contents: parse errors · render exceptions · silent wrong output · whitespace problems · debugging procedure

## Parse errors (`ParseException`, `TryParse` returns false, `liquid --validate` exits 1)

`ParseException.Position` gives line and column (one-based). Fluid's top-level grammar must consume the whole template, so a tag the parser can't handle usually reports `Unexpected trailing input` at the first unparsed character. Look at the tag at or just before that position.

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `Unexpected trailing input` at a `{% elseif` / `{% elif` / `{% else if` | Wrong keyword | `{% elsif cond %}` |
| Error at end of file, or "expected endif/endfor..." | Block not closed, or closed with the wrong name | Match every `if`→`endif`, `for`→`endfor`, `unless`→`endunless`, `case`→`endcase`, `capture`→`endcapture`. Count them |
| Error at `&&` or `\|\|` | Non-Liquid operators | `and`, `or` |
| Error at `(` in a condition | Parentheses without `AllowParentheses` | Remove them: nest `if` blocks or precompute with `assign` |
| Error at `(` after a name, `{{ f(x) }}` | Function call syntax without `AllowFunctions` | Use a filter (`{{ x \| f }}`) or enable functions on the parser |
| Error at `macro` or `from` | Same: functions disabled | Enable `AllowFunctions`, or inline the content / use `render` |
| Error at `+`, `*`, `/` in `{{ }}` or `assign` | Arithmetic operators | `plus`, `times`, `divided_by` filters |
| Error at `?` or `:` in an expression | Ternary | `if/else` block |
| Error at `!` or `not` | Negation operator | `unless`, `!=`, `== false` |
| `{% assign x %}` fails | No value | `{% assign x = value %}` |
| Error at `.` in `assign a.b = ...` | Can't assign to properties | Assign a plain variable |
| Error in `for` tag | Missing `in`, wrong parameter form (`limit=5`, `reversed: true`) | `{% for x in xs limit: 5 reversed %}` |
| Error inside `{{ x \| f(1) }}` or `{{ x \| f 1 }}` | Filter args not colon-style | `{{ x \| f: 1 }}` |
| Error on a string with an inner quote | `'it's'` ends the string early | `"it's"` or `{% capture %}` |
| Template looks fine but errors near `{% include` / `render` / `layout` | Custom or view-engine tag not registered on this parser | Check the host. `layout`, `renderbody`, `section`, `rendersection` only exist in the view engine |
| `{% break %}` or `{% continue %}` complaint | Used outside a loop | Remove, or move inside `for` |
| Error pointing at `{% raw %}` content | `raw` block not closed, so the parser keeps reading Liquid | Close with `{% endraw %}` |

## Render exceptions (`FluidException` and friends)

| Message | Cause | Fix |
|---------|-------|-----|
| `Undefined variable 'x'` | `WithStrictVariables()` is on and `x` isn't in the model/context | Fix the name or casing, add `x` to the model, or guard with `default` / `if`. For a nested path, the message names the first missing segment |
| `Undefined filter 'x'` | `WithStrictFilters()` is on and `x` isn't registered | Use a standard filter, register the custom filter, or fix the typo |
| Max recursion / `MaxSteps` / output limit exceeded | Self-including partial, huge loop, limits set for untrusted templates | Remove the recursion, lower `limit:`, raise limits if the use is legitimate |
| Partial not found (`include`/`render`) | No file provider, wrong path, wrong extension, or path outside the provider root | Configure a provider, check the literal path (Fluid tries the path, then adds `DefaultFileExtension`, usually `.liquid`) |
| `OperationCanceledException` | Cancellation token or deadline fired | Reduce work or raise the deadline |
| Cast / conversion failure in a custom filter | Input type not what the filter expected | Convert via `input.ToStringValue(ctx)` / `ToNumberValue(ctx)` |

## Silent wrong output (no error at all)

These are the dangerous ones: nothing throws, the output is just wrong. Reproduce with `--strict` / `WithStrictVariables()` + `WithStrictFilters()`.

| Symptom | Cause | Fix |
|---------|-------|-----|
| A value renders blank | Name or casing doesn't match (`firstName` vs `FirstName`), or the property isn't exposed (2.x without `Register<T>()`) | Match the model exactly. Run with strict variables. Check member-name comparer |
| A filter has no effect | Unknown filter name (typo or custom filter not registered), so input passes through | Run with strict filters. Check spelling against `syntax.md` |
| `{% if name %}` always true | `""` and `0` are truthy | `{% if name != blank %}` |
| `{% if a or b and c %}` gives surprising results | Right-to-left evaluation, no parentheses | Split into nested `if` blocks or precomputed booleans |
| `{{ 7 \| divided_by: 2 }}` shows `3` | Integer division | `divided_by: 2.0` |
| `{% if 5 == '5' %}` is false | Number vs string comparison | Convert: `'5' \| plus: 0`, or compare like types |
| Dates in wrong format, or `%Y` printed literally | `format_date` given strftime codes (or `date` given .NET codes) | `date: '%Y-%m-%d'` vs `format_date: 'yyyy-MM-dd'` |
| Dates off by hours | Zone-less string parsed in the context zone, no conversion on output | Convert with `\| time_zone: 'Region/City'`, and set the context time zone explicitly |
| Numbers show `.` where a locale needs `,` | Invariant culture default | Configure `WithCultureInfo`, or use `format_number` with the culture set |
| `&lt;b&gt;` shows in the page | Encoder is on and content is HTML | `{{ html \| raw }}` for trusted HTML only |
| `<script>` from user data appears raw | No encoder is on | Use `\| escape`, or enable `HtmlEncoder` at render |
| Text after a variable assigned in a partial is empty | `render` has an isolated scope: assignments don't flow back, and the caller's variables aren't visible | Pass values as arguments, or use `include` if shared scope is intended |
| `for` over a string prints once | A string isn't an array | `split` it first |
| Nothing prints inside `for ... in collection` | Collection is `nil`/missing, loop silently skips | Add `{% else %}` branch, or check with strict variables |
| `{{ list }}` prints concatenated items | Arrays render as the items back-to-back | `{{ list \| join: ', ' }}` |

## Whitespace problems

| Symptom | Fix |
|---------|-----|
| Blank lines where tags used to be | Add `-` to the tag delimiters: `{%- if x -%}` |
| Words run together after trimming | `-` removes *all* adjacent whitespace, including the space you wanted. Trim only the side you need: `{%- ` (left) or ` -%}` (right) |
| Indentation lost in code/YAML/Markdown output | Don't trim the side that carries the indentation. Test with real data |
| Hyphen ignored | Must touch the delimiter: `{%-` and `-%}`, never `{% -` |

## Debugging procedure

1. Run `python scripts/lint_liquid.py file.liquid` to catch syntax mistakes statically.
2. Run `liquid file.liquid --validate`. Use the reported line and column.
3. Cut the template down to the smallest piece that still fails (comment out halves, or test one tag via `liquid -e '...'`).
4. Render with `--data` and `--strict`, to turn silent failures into exceptions.
5. If rendering works in the CLI but not in the app, the difference is host configuration: parser options, filters registered, member access (2.x), encoder, culture, time zone, file provider. Compare those against the harness in `fluid-specifics.md`.
6. Confirm against Shopify's reference implementation for standard Liquid behaviour: https://shopify.dev/docs/api/liquid