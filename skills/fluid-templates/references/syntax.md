# Liquid syntax reference for Fluid

Contents: delimiters · values and types · truthiness · operators · tags · filters · whitespace control · things that do not exist

## Delimiters

| Form | Purpose |
|------|---------|
| `{{ expr }}` | Output a value, optionally through filters |
| `{% tag %}` | Logic / statements |
| `{{- expr -}}`, `{%- tag -%}` | Same, stripping whitespace on the marked side |
| `{% # note %}` | Inline comment (verify with `--validate` if your Fluid version is old) |
| `{% comment %}...{% endcomment %}` | Block comment |
| `{% raw %}...{% endraw %}` | Output Liquid syntax literally |
| `{% liquid ... %}` | Several tags without delimiters, one per line; use `echo` to output |

## Values and types

- Strings: `'text'` or `"text"`. No reliable backslash escapes: use the other quote type.
- Numbers: `42`, `-3`, `3.14`. Integers and decimals behave differently under `divided_by`.
- Booleans: `true`, `false`. Null: `nil`.
- Ranges: `(1..5)`, `(1..n)`. Only usable in `for` and as filter input.
- Arrays and objects come from the model. Access: `a.b`, `a['b']`, `a[0]`, `a[var]`, `a.size`, `a.first`, `a.last`.
- Special comparison values: `empty` and `blank`.

## Truthiness

Only `nil` and `false` are falsy. Everything else is truthy, including `0`, `''`, `[]`.

```liquid
{% if name %}...{% endif %}            wrong idea: '' is truthy, so this is always true
{% if name != blank %}...{% endif %}   correct emptiness test for strings
{% if items.size > 0 %}...{% endif %}  correct for collections
{% if items != empty %}...{% endif %}  also correct
```

## Operators

Comparison: `==`, `!=`, `<>` (same as `!=`), `<`, `>`, `<=`, `>=`.
String/collection tests: `contains`. Fluid extras: `startswith`, `endswith`.
Logic: `and`, `or`.

Rules:
- `and`/`or` evaluate right to left, and parentheses are a parse error unless the host enabled `AllowParentheses`. Example: `a or b and c` is evaluated as `a or (b and c)`.
- `contains` on a string checks substring. On an array it checks membership. The left side must be string or array.
- Comparing different types (e.g. number to string) is false, not an error: `{% if 5 == '5' %}` is false.
- Not available: `&&`, `||`, `!`, `not`, `===`, `?:`, `+ - * /` as operators, `%`.

## Tags

### Control flow

```liquid
{% if a == 1 %}
  ...
{% elsif a == 2 %}
  ...
{% else %}
  ...
{% endif %}

{% unless done %}...{% else %}...{% endunless %}

{% case status %}
  {% when 'new' %}...
  {% when 'open', 'pending' %}...
  {% else %}...
{% endcase %}
```

Several `when` values are separated by a comma or `or`.

- `elsif` only inside `if`/`unless`. `when` only inside `case`. `else` allowed in `if`, `unless`, `case`, `for`.
- Content between `{% case %}` and the first `{% when %}` should be empty or whitespace only.

### Loops

```liquid
{% for item in items limit: 5 offset: 2 reversed %}
  {{ forloop.index }}: {{ item.name }}
  {% if item.hidden %}{% continue %}{% endif %}
  {% if forloop.last %}{% break %}{% endif %}
{% else %}
  nothing to show
{% endfor %}

{% for i in (1..5) %}{{ i }}{% endfor %}
{% for i in (1..count) %}{{ i }}{% endfor %}
```

`forloop` members: `index` (1-based), `index0`, `rindex`, `rindex0`, `first`, `last`, `length`, `parentloop`. Parameters: `limit:`, `offset:`, `reversed` (bare keyword, no colon). `break`/`continue` only inside a loop.

Loop variables are scoped to the loop. Assignments inside a loop persist after it.

`{% tablerow item in items cols: 3 %}...{% endtablerow %}` emits `<tr>/<td>` markup and provides `tablerowloop`. Not supported by the compiled-template source generator.

### Variables

```liquid
{% assign name = user.first | append: ' ' | append: user.last %}
{% capture greeting %}Hello {{ name }}{% endcapture %}
{% increment counter %}
{% decrement counter %}
{% cycle 'odd', 'even' %}
{% cycle 'g1': 'a', 'b' %}
```

`increment` outputs 0, 1, 2... and is independent of `assign` variables. `cycle` alternates values; a group name before a colon separates counters.

- `assign` takes a bare variable name on the left and an expression with optional filters on the right. No arithmetic operators.
- `capture` stores rendered text as a string. Inside `{{ }}` output, captured content is not double-encoded.
- `increment`/`decrement` counters are separate from `assign` variables of the same name.

### Partials (need a file provider on the host)

```liquid
{% render 'card', title: item.name, price: item.price %}
{% render 'card' with item as product %}
{% render 'card' for items as product %}
{% include 'header' %}
```

`render` runs in an isolated scope (pass data as arguments); `include` shares the caller's scope.

Paths are string literals. The compiled-template generator requires literals.

### Fluid extras

- `{% macro name(arg, opt='x') %}...{% endmacro %}` and `{% from 'file' import name %}`, plus call syntax `{{ name('a', opt='b') }}`: need `AllowFunctions`.
- `{% layout 'x' %}`, `{% renderbody %}`, `{% section name %}...{% endsection %}`, `{% rendersection name %}`: view engine only.
- `{% ifchanged %}...{% endifchanged %}`: supported by the runtime parser, not by the compiled-template generator.

## Standard filters

Chains evaluate left to right. Arguments after a colon, comma-separated.

**Strings**: `append`, `prepend`, `capitalize`, `downcase`, `upcase`, `strip`, `lstrip`, `rstrip`, `strip_html`, `strip_newlines`, `newline_to_br`, `remove`, `remove_first`, `remove_last`, `replace`, `replace_first`, `replace_last`, `slice: start, length`, `split: 'sep'`, `truncate: n, 'ellipsis'`, `truncatewords: n, 'ellipsis'`, `escape`, `escape_once`, `url_encode`, `url_decode`, `base64_encode`, `base64_decode`.

**Numbers**: `abs`, `at_least`, `at_most`, `ceil`, `floor`, `round: places`, `plus`, `minus`, `times`, `divided_by`, `modulo`.

**Arrays**: `compact`, `concat`, `first`, `last`, `join: 'sep'`, `map: 'prop'`, `reverse`, `size`, `sort: 'prop'`, `sort_natural: 'prop'`, `sum: 'prop'`, `uniq`, `where: 'prop', value`.

**General**: `default: value`, `date: 'strftime'`, `json`, `raw`.

**Fluid extras**: `format_date: '.NET format'`, `format_number: '.NET format'`, `format_string: args...`, `time_zone: 'IANA id'`. Opt-in: money filters (`money`, `money_with_currency`, `money_without_currency`, `money_without_trailing_zeros`) and color filters (`color_to_hex`, `color_to_rgb`, ...).

Any other filter name is either a host-registered custom filter or a silent no-op. Verify with `--strict` / `WithStrictFilters()`.

Details that cause wrong output:
- `{{ 7 | divided_by: 2 }}` is `3`. `{{ 7 | divided_by: 2.0 }}` is `3.5`.
- `round` with no argument gives an integer. `round: 2` keeps two decimals.
- `size` on a string is its length; on an array, its count.
- `map` then `join` for projecting a property: `{{ users | map: 'name' | join: ', ' }}`.
- `date` input may be a date value, an ISO string, or the literals `'now'` / `'today'`: `{{ 'now' | date: '%Y-%m-%d' }}`. Parsing a string without a zone assumes the context time zone. Convert for display with `time_zone`.
- `default` triggers on `nil`, `false`, and empty string, not on `0`.
- `split` returns an array: `{% assign parts = 'a,b,c' | split: ',' %}`.
- `where` filters objects by property truthiness or equality: `{{ products | where: 'available', true }}`.

## Whitespace control

By default every space and newline in the template is output. A tag alone on a line leaves an empty line. Fix with hyphens:

```liquid
{%- if x -%}   strips whitespace on both sides of the tag
{{- value }}   strips to the left only
```

A hyphen must touch the delimiter: `{%- ` and ` -%}`. `{% - if %}` is wrong. Whitespace-only `if`/`unless`/`case`/`else` blocks that contain only tags that print nothing (`assign`, `capture`, comments) render nothing.

## Things that do not exist (frequent hallucinations)

| Wrong | Right |
|-------|-------|
| `{% elseif x %}`, `{% elif x %}`, `{% else if x %}` | `{% elsif x %}` |
| `{% endelsif %}`, `{% end %}` | close the opening block: `{% endif %}` |
| `a && b`, `a \|\| b` | `a and b`, `a or b` |
| `{% if not x %}`, `{% if !x %}` | `{% unless x %}` or `{% if x == false %}` |
| `{{ a + b }}`, `{{ a * 2 }}` | `{{ a \| plus: b }}`, `{{ a \| times: 2 }}` |
| `{{ x ? 'a' : 'b' }}` | `{% if x %}a{% else %}b{% endif %}` |
| `{{ name \| upcase() }}`, `{{ s \| truncate(20) }}` | `{{ name \| upcase }}`, `{{ s \| truncate: 20 }}` |
| `{% assign a.b = 1 %}`, `{% assign n += 1 %}` | `{% assign n = n \| plus: 1 %}` |
| `{% set x = 1 %}`, `{% var x %}`, `{% let x %}` | `{% assign x = 1 %}` |
| `{% for i = 1 to 5 %}`, `{% while %}` | `{% for i in (1..5) %}` |
| `{% switch %}` | `{% case %}` |
| `{{ list.length }}`, `{{ list.count }}` | `{{ list.size }}` |
| `{% import %}`, `{% extends %}`, `{% block %}` | `{% render %}` / `{% from %}` / `{% layout %}` + `{% section %}` |
| `{# comment #}` (Jinja/Twig style, not standard Liquid) | `{% comment %}...{% endcomment %}` |
| `{{ 'a' + 'b' }}` | `{{ 'a' \| append: 'b' }}` |
| `{% break %}` outside a loop | restructure with `if` |