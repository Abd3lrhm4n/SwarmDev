#!/usr/bin/env bash
#
# Removes SwarmDev agents and skills for GitHub Copilot, Claude Code and/or Codex.
#
# Uses the same per-platform names the installer writes. Only items shipped by
# this repository are removed; other agents/skills you have are left untouched.
#
# Usage:
#   ./install/uninstall.sh [--target copilot|claude|codex|all] [--dest DIR]
#                          [--skills-dest DIR] [--dry-run]
#
# --dest and --skills-dest require exactly one --target.
#
set -euo pipefail

TARGETS="copilot"
DEST=""
SKILLS_DEST=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)      TARGETS="$2"; shift 2 ;;
    --dest)        DEST="$2"; shift 2 ;;
    --skills-dest) SKILLS_DEST="$2"; shift 2 ;;
    --dry-run)     DRY_RUN=1; shift ;;
    -h|--help)     grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
AGENTS_SRC="$REPO_ROOT/agents"
SKILLS_SRC="$REPO_ROOT/skills"

# shellcheck source=lib.sh
. "$SCRIPT_DIR/lib.sh"

RESOLVED="$(swarmdev_resolve_targets "$TARGETS")"
if [[ -n "$DEST$SKILLS_DEST" && "$(echo "$RESOLVED" | wc -w)" -gt 1 ]]; then
  echo "--dest and --skills-dest require exactly one --target." >&2
  exit 1
fi

swarmdev_read_map "$SCRIPT_DIR/targets.psv"

for target in $RESOLVED; do
  AGENTS_DEST="$(swarmdev_agents_dir "$target" "$DEST")"
  SKILLS_DEST_DIR="$(swarmdev_skills_dir "$target" "$DEST" "$SKILLS_DEST")"

  step "Uninstalling SwarmDev for '$target'"
  echo "  agents -> $AGENTS_DEST"
  echo "  skills -> $SKILLS_DEST_DIR"
  if [[ $DRY_RUN -eq 1 ]]; then echo "(dry run - nothing will be deleted)"; fi

  step "Agents"
  for f in "$AGENTS_SRC"/*.agent.md; do
    [[ -e "$f" ]] || continue
    src_name="$(basename "$f")"
    agent_name="$(swarmdev_strip_quotes "$(swarmdev_fm_value "$f" name)")"
    idx="$(swarmdev_map_index "$agent_name" || true)"
    if [[ -z "$idx" && "$target" != "copilot" ]]; then continue; fi

    out_name="$(swarmdev_agent_filename "$target" "${idx:-0}" "$src_name")"
    out_path="$AGENTS_DEST/$out_name"
    if [[ -e "$out_path" ]]; then
      if [[ $DRY_RUN -eq 1 ]]; then echo "  would remove $out_name"; else rm -f "$out_path"; echo "  removed $out_name"; fi
    fi
  done

  step "Skills"
  for d in "$SKILLS_SRC"/*/ swarmdev; do
    name="$(basename "$d")"
    # swarmdev is the generated /swarmdev command, Claude Code only.
    if [[ "$name" == "swarmdev" && "$target" != "claude" ]]; then continue; fi
    out_path="$SKILLS_DEST_DIR/$name"
    if [[ -e "$out_path" ]]; then
      if [[ $DRY_RUN -eq 1 ]]; then echo "  would remove $name/"; else rm -rf "$out_path"; echo "  removed $name/"; fi
    fi
  done
done

step "Done."
