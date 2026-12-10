#!/usr/bin/env python3
"""Static linter for Liquid templates targeting Fluid (.NET).

Catches the syntax slips and silent-failure traps that most often break Fluid
templates. It is NOT a parser: always follow up with `liquid <file> --validate`
(Fluid.Core.Tool) or FluidParser.Parse when a .NET toolchain is available.

Usage:
    python lint_liquid.py template.liquid [more files...]
    cat template.liquid | python lint_liquid.py -
    python lint_liquid.py --json template.liquid

Exit code: 0 = no errors (warnings allowed), 1 = errors found, 2 = usage error.
"""
import json
import re
import sys

BLOCKS = {
    "if": "endif", "unless": "endunless", "case": "endcase", "for": "endfor",
    "tablerow": "endtablerow", "capture": "endcapture", "comment": "endcomment",
    "raw": "endraw", "macro": "endmacro", "section": "endsection",
    "ifchanged": "endifchanged", "doc": "enddoc",
}
END_TO_OPEN = {v: k for k, v in BLOCKS.items()}
LOOPS = {"for", "tablerow"}
SIMPLE_TAGS = {
    "assign", "increment", "decrement", "cycle", "include", "render", "from",
    "layout", "renderbody", "rendersection", "break", "continue", "echo",
    "liquid", "else", "elsif", "when", "#",
}
RAW_BLOCKS = {"raw", "comment", "doc"}  # content is not parsed as Liquid

KNOWN_FILTERS = set("""
abs append at_least at_most base64_decode base64_encode base64_url_safe_decode
base64_url_safe_encode capitalize ceil compact concat date default divided_by
downcase escape escape_once find find_index first floor format_date format_number
format_string has join json last lstrip map minus modulo newline_to_br plus prepend
raw reject remove remove_first remove_last replace replace_first replace_last
reverse round rstrip size slice sort sort_natural split strip strip_html
strip_newlines sum time_zone times truncate truncatewords uniq upcase url_decode
url_encode where money money_with_currency money_without_currency
money_without_trailing_zeros color_to_hex color_to_rgb color_to_hsl color_extract
color_modify color_lighten color_darken color_saturate color_desaturate
color_brightness color_contrast color_mix color_difference color_to_rgba
""".split())

TOKEN_RE = re.compile(r"(\{\{-?|\{%-?)")
STRING_RE = re.compile(r'"[^"]*"|\'[^\']*\'')


class Issue:
    def __init__(self, level, line, msg):
        self.level, self.line, self.msg = level, line, msg

    def as_dict(self):
        return {"level": self.level, "line": self.line, "message": self.msg}


def line_of(src, idx):
    return src.count("\n", 0, idx) + 1


def strip_strings(expr):
    return STRING_RE.sub('""', expr)


def tokenize(src, issues):
    """Yield (kind, inner_text, line) for each {{ }} / {% %} token.

    Content of raw/comment/doc blocks is skipped (handled via block state)."""
    pos = 0
    tokens = []
    raw_until = None
    while True:
        m = TOKEN_RE.search(src, pos)
        if not m:
            break
        start = m.start()
        opener = m.group(1)
        kind = "out" if opener.startswith("{{") else "tag"
        close = "}}" if kind == "out" else "%}"
        # find the matching close, respecting quoted strings
        i = m.end()
        in_q = None
        end = -1
        while i < len(src):
            c = src[i]
            if in_q:
                if c == in_q:
                    in_q = None
            elif c in "\"'":
                in_q = c
            elif src.startswith(close, i):
                end = i
                break
            i += 1
        if end == -1:
            # Retry without quote awareness to distinguish unclosed tag vs unbalanced quote
            plain = src.find(close, m.end())
            if plain == -1:
                issues.append(Issue("ERROR", line_of(src, start),
                                    f"Unclosed '{opener}': no matching '{close}' found"))
            else:
                issues.append(Issue("ERROR", line_of(src, start),
                                    f"Unbalanced quote inside '{opener} ... {close}'. "
                                    "Use the other quote type for inner quotes"))
                end = plain
            if end == -1:
                break
        inner = src[m.end():end]
        if inner.endswith("-"):
            inner = inner[:-1]
        tokens.append((kind, inner.strip(), line_of(src, start)))
        pos = end + 2
        if kind == "tag" and raw_until is None:
            name = inner.strip().split(None, 1)[0] if inner.strip() else ""
            if name in RAW_BLOCKS:
                raw_until = "end" + name
                # skip ahead to the matching end tag
                endre = re.compile(r"\{%-?\s*" + raw_until + r"\s*-?%\}")
                em = endre.search(src, pos)
                if em:
                    pos = em.start()
                raw_until = None
    return tokens


def check_output(expr, line, issues):
    check_expression(expr, line, issues, ctx="output")
    check_filters(expr, line, issues)


def split_filters(expr):
    """Split on top-level '|' (outside strings)."""
    masked = STRING_RE.sub(lambda m: "x" * len(m.group(0)), expr)
    parts, last = [], 0
    for i, ch in enumerate(masked):
        if ch == "|":
            parts.append(expr[last:i])
            last = i + 1
    parts.append(expr[last:])
    return parts


def check_filters(expr, line, issues):
    parts = split_filters(expr)
    for part in parts[1:]:
        p = part.strip()
        if not p:
            issues.append(Issue("ERROR", line, "Empty filter name after '|'"))
            continue
        m = re.match(r"([A-Za-z_][A-Za-z0-9_]*)\s*(.*)$", p, re.S)
        if not m:
            issues.append(Issue("ERROR", line, f"Invalid filter syntax: '| {p}'"))
            continue
        name, rest = m.group(1), m.group(2).strip()
        if rest.startswith("("):
            issues.append(Issue("ERROR", line,
                                f"Filter '{name}' called with parentheses. Use a colon: "
                                f"'| {name}: arg1, arg2'"))
        elif rest and not rest.startswith(":"):
            issues.append(Issue("ERROR", line,
                                f"Filter '{name}' has arguments without a colon "
                                f"('| {name} {rest[:20]}'). Use '| {name}: ...'"))
        elif rest == ":":
            issues.append(Issue("ERROR", line, f"Filter '{name}:' has no arguments after the colon"))
        if name not in KNOWN_FILTERS:
            issues.append(Issue("WARN", line,
                                f"Unknown filter '{name}'. If it is not a custom filter registered "
                                "on the host, Fluid silently returns the input unchanged "
                                "(unless WithStrictFilters is on). Verify the name"))


def check_expression(expr, line, issues, ctx):
    """Checks that apply to conditions, outputs, and assign right-hand sides."""
    head = split_filters(expr)[0]
    s = strip_strings(head)
    if "&&" in s or "||" in s:
        issues.append(Issue("ERROR", line, "'&&' / '||' are not Liquid. Use 'and' / 'or'"))
    if re.search(r"(?<![=!<>])===(?!=)", s):
        issues.append(Issue("ERROR", line, "'===' is not Liquid. Use '=='"))
    if re.search(r"\bnot\b", s):
        issues.append(Issue("ERROR", line, "'not' is not supported. Use 'unless', '!=' or '== false'"))
    if re.search(r"(?<![=!<>])!(?!=)", s):
        issues.append(Issue("ERROR", line, "'!' negation is not supported. Use 'unless' or '!='"))
    if re.search(r"\?[^?]*:", s):
        issues.append(Issue("ERROR", line, "Ternary '?:' is not Liquid. Use an if/else block"))
    # arithmetic: + * / (ignore ranges '..' and '-' which can be a negative number)
    if re.search(r"[+*/]", s):
        issues.append(Issue("ERROR", line,
                            "Arithmetic operators are not supported. Use filters: "
                            "plus, minus, times, divided_by, modulo"))
    if re.search(r"\w\s-\s\w", s):
        issues.append(Issue("ERROR", line,
                            "Subtraction with '-' is not supported. Use '| minus: n'"))
    # function-call syntax: name( ... ) where name is not a range
    if re.search(r"[A-Za-z_][A-Za-z0-9_.]*\s*\(", s):
        issues.append(Issue("WARN", line,
                            "Function-call syntax needs FluidParserOptions.AllowFunctions = true "
                            "on the host. Prefer a filter if unsure"))


def check_condition(cond, line, issues, tag):
    if not cond.strip():
        issues.append(Issue("ERROR", line, f"'{tag}' has no condition"))
        return
    check_expression(cond, line, issues, ctx="condition")
    s = strip_strings(cond)
    # single '=' used as comparison
    if re.search(r"(?<![=!<>])=(?!=)", s):
        issues.append(Issue("ERROR", line, f"Single '=' in '{tag}' condition. Use '=='"))
    # parentheses (ranges like (1..5) are fine)
    for m in re.finditer(r"\(([^()]*)\)", s):
        if ".." not in m.group(1):
            issues.append(Issue("WARN", line,
                                "Parentheses in a condition need FluidParserOptions.AllowParentheses "
                                "on the host; otherwise it is a parse error"))
            break
    if re.search(r"\band\b", s) and re.search(r"\bor\b", s):
        issues.append(Issue("WARN", line,
                            "'and' and 'or' mixed without parentheses: Fluid evaluates right to left. "
                            "Split into nested ifs or precomputed booleans"))


def lint(src):
    issues = []
    tokens = tokenize(src, issues)
    stack = []  # (name, line)
    for kind, inner, line in tokens:
        if kind == "out":
            if not inner:
                issues.append(Issue("WARN", line, "Empty output tag '{{ }}'"))
                continue
            if re.match(r"(if|elsif|else|unless|for|assign|endif|endfor)\b", inner):
                issues.append(Issue("ERROR", line,
                                    f"Tag keyword inside '{{{{ }}}}': '{inner.split()[0]}'. "
                                    "Statements go in '{% %}'"))
                continue
            check_output(inner, line, issues)
            continue

        if not inner:
            issues.append(Issue("ERROR", line, "Empty tag '{% %}'"))
            continue
        name = inner.split(None, 1)[0]
        rest = inner[len(name):].strip()

        if name.startswith("#"):
            continue
        # misspelled keywords
        if name in ("elseif", "elif"):
            issues.append(Issue("ERROR", line, f"'{name}' is not Liquid. Use 'elsif'"))
            continue
        if name == "else" and re.match(r"if\b", rest):
            issues.append(Issue("ERROR", line, "'else if' is not Liquid. Use 'elsif'"))
            continue
        if name in ("set", "let", "var", "switch", "while", "extends", "block", "import", "end"):
            issues.append(Issue("ERROR", line, f"'{name}' is not a Liquid tag"))
            continue
        if name in ("endelsif", "endelse", "endwhen", "endbreak"):
            issues.append(Issue("ERROR", line, f"'{name}' does not exist"))
            continue

        if name in BLOCKS:
            stack.append((name, line))
            if name in ("if", "unless"):
                check_condition(rest, line, issues, name)
            elif name == "case":
                if not rest:
                    issues.append(Issue("ERROR", line, "'case' has no subject"))
            elif name in LOOPS:
                if not re.match(r"[A-Za-z_][\w-]*\s+in\s+\S", rest):
                    issues.append(Issue("ERROR", line,
                                        f"'{name}' must look like '{name} item in collection'"))
                if re.search(r"\b(limit|offset|cols)\s*=(?!=)", strip_strings(rest)):
                    issues.append(Issue("ERROR", line,
                                        "Loop parameters use a colon: 'limit: 5', not 'limit=5'"))
                if re.search(r"\breversed\s*:", rest):
                    issues.append(Issue("ERROR", line, "'reversed' is a bare keyword, no value"))
                check_expression(rest.split(" in ", 1)[-1], line, issues, "loop")
            elif name == "capture" and not rest:
                issues.append(Issue("ERROR", line, "'capture' needs a variable name"))
            elif name == "macro":
                issues.append(Issue("WARN", line, "'macro' requires AllowFunctions = true on the host"))
            elif name == "section":
                issues.append(Issue("WARN", line, "'section' exists only in the Fluid view engine"))
            continue

        if name in END_TO_OPEN:
            opener = END_TO_OPEN[name]
            if not stack:
                issues.append(Issue("ERROR", line, f"'{name}' without a matching '{opener}'"))
            elif stack[-1][0] != opener:
                top, tline = stack[-1]
                issues.append(Issue("ERROR", line,
                                    f"'{name}' closes '{opener}', but the innermost open block is "
                                    f"'{top}' (line {tline}), which should end with '{BLOCKS[top]}'"))
                # recover: pop to the matching opener if present
                for i in range(len(stack) - 1, -1, -1):
                    if stack[i][0] == opener:
                        del stack[i:]
                        break
            else:
                stack.pop()
            continue

        if name == "elsif":
            if not stack or stack[-1][0] not in ("if", "unless"):
                issues.append(Issue("ERROR", line, "'elsif' outside an if/unless block"))
            else:
                check_condition(rest, line, issues, "elsif")
            continue
        if name == "else":
            if not stack or stack[-1][0] not in ("if", "unless", "case", "for"):
                issues.append(Issue("ERROR", line, "'else' outside an if/unless/case/for block"))
            if rest:
                issues.append(Issue("ERROR", line, "'else' takes no condition. Use 'elsif' for conditions"))
            continue
        if name == "when":
            if not stack or stack[-1][0] != "case":
                issues.append(Issue("ERROR", line, "'when' outside a case block"))
            elif not rest:
                issues.append(Issue("ERROR", line, "'when' has no value"))
            continue
        if name in ("break", "continue"):
            if not any(s[0] in LOOPS for s in stack):
                issues.append(Issue("ERROR", line, f"'{name}' outside a for/tablerow loop"))
            continue
        if name == "assign":
            m = re.match(r"([A-Za-z_][\w-]*)\s*=(?!=)\s*(.+)$", rest, re.S)
            if not m:
                if re.match(r"[\w.\[\]'\"-]+\s*(\+=|-=|\*=)", rest):
                    issues.append(Issue("ERROR", line,
                                        "Compound assignment is not supported. "
                                        "Use '{% assign n = n | plus: 1 %}'"))
                elif re.match(r"[A-Za-z_][\w-]*[.\[]", rest):
                    issues.append(Issue("ERROR", line,
                                        "Cannot assign to a property or index. Assign a plain variable"))
                else:
                    issues.append(Issue("ERROR", line,
                                        "'assign' must look like '{% assign name = value %}'"))
            else:
                check_expression(m.group(2), line, issues, "assign")
                check_filters(m.group(2), line, issues)
            continue
        if name in ("include", "render", "from"):
            first = rest.split(None, 1)[0] if rest else ""
            if not first:
                issues.append(Issue("ERROR", line, f"'{name}' needs a template path"))
            elif first[0] not in "\"'":
                issues.append(Issue("WARN", line,
                                    f"'{name}' path is not a string literal. Compiled templates "
                                    "require literals, and a variable path needs a file provider"))
            issues.append(Issue("WARN", line,
                                f"'{name}' needs a file provider on the host, and the partial must exist"))
            if name == "from":
                issues.append(Issue("WARN", line, "'from' requires AllowFunctions = true"))
            continue
        if name in ("layout", "renderbody", "rendersection"):
            issues.append(Issue("WARN", line, f"'{name}' exists only in the Fluid view engine"))
            continue
        if name in ("increment", "decrement"):
            if not re.match(r"[A-Za-z_][\w-]*$", rest):
                issues.append(Issue("ERROR", line, f"'{name}' takes one variable name"))
            continue
        if name == "cycle":
            if not rest:
                issues.append(Issue("ERROR", line, "'cycle' needs at least one value"))
            continue
        if name == "echo":
            check_output(rest, line, issues)
            continue
        if name == "liquid":
            continue
        if name not in SIMPLE_TAGS:
            issues.append(Issue("WARN", line,
                                f"Unrecognized tag '{name}'. OK only if it is a custom tag registered "
                                "on the host's FluidParser; otherwise it is a parse error"))

    for name, line in stack:
        issues.append(Issue("ERROR", line, f"'{name}' is never closed. Expected '{BLOCKS[name]}'"))

    # deduplicate identical (level, line, msg)
    seen, out = set(), []
    for i in issues:
        key = (i.level, i.line, i.msg)
        if key not in seen:
            seen.add(key)
            out.append(i)
    out.sort(key=lambda i: (i.line, 0 if i.level == "ERROR" else 1))
    return out


def main(argv):
    as_json = "--json" in argv
    paths = [a for a in argv if a != "--json"]
    if not paths or any(a in ("-h", "--help") for a in paths):
        print(__doc__)
        return 2
    total_errors = 0
    results = {}
    for p in paths:
        try:
            src = sys.stdin.read() if p == "-" else open(p, encoding="utf-8").read()
        except OSError as e:
            print(f"Cannot read {p}: {e}", file=sys.stderr)
            return 2
        issues = lint(src)
        errs = [i for i in issues if i.level == "ERROR"]
        total_errors += len(errs)
        results[p] = issues
        if not as_json:
            name = "<stdin>" if p == "-" else p
            for i in issues:
                print(f"{name}:{i.line}: {i.level}: {i.msg}")
            warns = len(issues) - len(errs)
            print(f"{name}: {len(errs)} error(s), {warns} warning(s)")
    if as_json:
        print(json.dumps({p: [i.as_dict() for i in v] for p, v in results.items()}, indent=2))
    return 1 if total_errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))