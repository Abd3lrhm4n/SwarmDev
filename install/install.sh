#!/usr/bin/env bash
#
# Installs the SwarmDev agents and skills for GitHub Copilot, Claude Code and/or Codex.
#
# Agents are authored once in ./agents as VS Code Copilot *.agent.md files and
# translated at install time into each platform's native format:
#
#   copilot   agents -> ~/.copilot/agents/<file>.agent.md   skills -> ~/.copilot/skills/
#   claude    agents -> ~/.claude/agents/<name>.md          skills -> ~/.claude/skills/
#   codex     agents -> ~/.codex/agents/<name>.toml         skills -> ~/.agents/skills/
#
# Skills use the Agent Skills SKILL.md format and are copied unchanged for every
# platform. Prompts written for one platform live in platforms/<target>/ and win
# over ./agents there. Models, tools and sandboxes come from install/targets.psv;
# the models offered come from install/models.psv.
#
# Usage:
#   ./install/install.sh [--target copilot|claude|codex|all] [--defaults | --interactive]
#                        [--dest DIR] [--skills-dest DIR] [--dry-run] [--no-clobber]
#
# At a terminal, the installer asks which tool to install for (unless --target is
# given) and which model each agent should use, once per tool. Press Enter to keep
# the recommended one. --defaults asks nothing; --interactive asks even when input
# is piped. With piped input and neither flag, nothing is asked.
#
# --dest and --skills-dest require exactly one --target.
#
set -euo pipefail

TARGETS=""
DEST=""
SKILLS_DEST=""
DRY_RUN=0
NO_CLOBBER=0
INTERACTIVE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)      TARGETS="$2"; shift 2 ;;
    --dest)        DEST="$2"; shift 2 ;;
    --skills-dest) SKILLS_DEST="$2"; shift 2 ;;
    --interactive) INTERACTIVE=1; shift ;;
    --defaults)    INTERACTIVE=0; shift ;;
    --dry-run)     DRY_RUN=1; shift ;;
    --no-clobber)  NO_CLOBBER=1; shift ;;
    -h|--help)
      grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
AGENTS_SRC="$REPO_ROOT/agents"
SKILLS_SRC="$REPO_ROOT/skills"

# shellcheck source=lib.sh
. "$SCRIPT_DIR/lib.sh"

if [[ ! -d "$AGENTS_SRC" || ! -d "$SKILLS_SRC" ]]; then
  echo "Could not find 'agents' and 'skills' folders under $REPO_ROOT" >&2
  exit 1
fi

if swarmdev_is_interactive "$INTERACTIVE"; then INTERACTIVE=1; else INTERACTIVE=0; fi
if [[ -z "$TARGETS" ]]; then
  if [[ $INTERACTIVE -eq 1 ]]; then TARGETS="$(swarmdev_select_targets)"; else TARGETS="copilot"; fi
fi

RESOLVED="$(swarmdev_resolve_targets "$TARGETS")"
if [[ -n "$DEST$SKILLS_DEST" && "$(echo "$RESOLVED" | wc -w)" -gt 1 ]]; then
  echo "--dest and --skills-dest require exactly one --target." >&2
  exit 1
fi

swarmdev_read_map "$SCRIPT_DIR/targets.psv"
swarmdev_discover_agents "$AGENTS_SRC"
if [[ $INTERACTIVE -eq 1 ]]; then
  swarmdev_read_catalog "$SCRIPT_DIR/models.psv"
fi

for target in $RESOLVED; do
  AGENTS_DEST="$(swarmdev_agents_dir "$target" "$DEST")"
  SKILLS_DEST_DIR="$(swarmdev_skills_dir "$target" "$DEST" "$SKILLS_DEST")"

  step "Installing SwarmDev for '$target'"
  echo "  agents -> $AGENTS_DEST"
  echo "  skills -> $SKILLS_DEST_DIR"
  if [[ $DRY_RUN -eq 1 ]]; then echo "(dry run - no files will be written)"; fi

  SEL_AGENT=(); SEL_MODEL=(); SEL_EXTRA=()
  if [[ $INTERACTIVE -eq 1 ]]; then
    swarmdev_select_models "$target"
  fi

  if [[ $DRY_RUN -eq 0 ]]; then
    mkdir -p "$AGENTS_DEST" "$SKILLS_DEST_DIR"
  fi

  step "Agents"
  agent_count=${#FOUND_AGENT[@]}
  for (( a=0; a<agent_count; a++ )); do
    f="${FOUND_FILE[$a]}"
    src_name="$(basename "$f")"
    agent_name="${FOUND_AGENT[$a]}"
    idx="$(swarmdev_map_index "$agent_name" || true)"

    if [[ -z "$idx" && "$target" != "copilot" ]]; then
      echo "  skip ($agent_name has no row in targets.psv) $src_name"
      continue
    fi

    sel="$(swarmdev_sel_index "$agent_name" || true)"
    model_override=""
    effort_override=""
    if [[ -n "$sel" ]]; then
      model_override="${SEL_MODEL[$sel]}"
      effort_override="${SEL_EXTRA[$sel]}"
    fi

    out_name="$(swarmdev_agent_filename "$target" "${idx:-0}" "$src_name")"
    out_path="$AGENTS_DEST/$out_name"

    if [[ $NO_CLOBBER -eq 1 && -e "$out_path" ]]; then echo "  skip (exists) $out_name"; continue; fi
    if [[ $DRY_RUN -eq 1 ]]; then echo "  would write $out_name"; continue; fi

    case "$target" in
      copilot)
        if [[ -n "$model_override" ]]; then
          swarmdev_set_copilot_model "$f" "$model_override" > "$out_path"
        else
          cp -f "$f" "$out_path"
        fi
        ;;
      claude)  swarmdev_render_claude "$f" "$idx" "$model_override" "$effort_override" > "$out_path" ;;
      codex)   swarmdev_render_codex  "$f" "$idx" "$model_override" "$effort_override" > "$out_path" ;;
    esac
    echo "  installed $out_name"
  done

  step "Skills"
  for d in "$SKILLS_SRC"/*/; do
    [[ -d "$d" ]] || continue
    name="$(basename "$d")"
    out_path="$SKILLS_DEST_DIR/$name"
    if [[ $NO_CLOBBER -eq 1 && -e "$out_path" ]]; then echo "  skip (exists) $name/"; continue; fi
    if [[ $DRY_RUN -eq 1 ]]; then
      echo "  would copy skill $name/"
    else
      rm -rf "$out_path"; cp -R "$d" "$out_path"; echo "  installed $name/"
    fi
  done

  if [[ "$target" == "claude" ]]; then
    out_path="$SKILLS_DEST_DIR/swarmdev/SKILL.md"
    if [[ $NO_CLOBBER -eq 1 && -e "$out_path" ]]; then echo "  skip (exists) swarmdev/"
    elif [[ $DRY_RUN -eq 1 ]]; then echo "  would write skill swarmdev/"
    else
      mkdir -p "$SKILLS_DEST_DIR/swarmdev"
      swarmdev_render_claude_skill "$AGENTS_SRC/orchestrator.agent.md" > "$out_path"
      echo "  installed swarmdev/ (the /swarmdev command)"
    fi
  fi

  printf '\033[32m%s\033[0m\n' "$(swarmdev_reload_hint "$target")"
done

step "Done."
