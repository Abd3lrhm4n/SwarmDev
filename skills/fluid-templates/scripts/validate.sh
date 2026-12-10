#!/usr/bin/env bash
# Validate a Fluid/Liquid template: static lint, then the real Fluid parser if available.
# Usage: validate.sh template.liquid [model.json]
set -u
tpl="${1:-}"; model="${2:-}"
[ -z "$tpl" ] && { echo "usage: validate.sh template.liquid [model.json]"; exit 2; }
here="$(cd "$(dirname "$0")" && pwd)"

echo "== 1/2 static lint =="
python3 "$here/lint_liquid.py" "$tpl"; lint_rc=$?

echo; echo "== 2/2 Fluid parser =="
if command -v liquid >/dev/null 2>&1; then
  liquid "$tpl" --validate; parse_rc=$?
  if [ $parse_rc -eq 0 ] && [ -n "$model" ]; then
    echo "-- render with --strict --"
    liquid "$tpl" --data "$model" --strict; parse_rc=$?
  fi
  [ $parse_rc -eq 0 ] && echo "Parser: OK" || echo "Parser: FAILED (exit $parse_rc)"
  [ $lint_rc -eq 0 ] && [ $parse_rc -eq 0 ]; exit $?
else
  echo "The 'liquid' CLI is not installed (dotnet tool install -g Fluid.Core.Tool)."
  echo "RESULT: linted only, NOT verified by the real Fluid parser."
  exit $lint_rc
fi