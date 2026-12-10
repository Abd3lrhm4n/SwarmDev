#!/usr/bin/env bash
#
# Shared helpers for the SwarmDev install/uninstall scripts.
# Source this file: . "$SCRIPT_DIR/lib.sh"
#
# Deliberately avoids bash 4 features (associative arrays, ${var^^}) so it runs
# on the bash 3.2 that ships with macOS.

step() { printf '\033[36m==> %s\033[0m\n' "$1"; }

# Parallel arrays populated by swarmdev_read_map.
MAP_AGENT=(); MAP_TIER=(); MAP_CLAUDE_NAME=(); MAP_CLAUDE_MODEL=(); MAP_CLAUDE_TOOLS=()
MAP_CODEX_NAME=(); MAP_CODEX_MODEL=(); MAP_CODEX_EFFORT=(); MAP_CODEX_SANDBOX=()

# Parallel arrays populated by swarmdev_read_catalog.
CAT_TARGET=(); CAT_TIER=(); CAT_MODEL=(); CAT_EXTRA=(); CAT_DESC=()

# Parallel arrays populated by swarmdev_discover_agents.
FOUND_AGENT=(); FOUND_FILE=(); FOUND_MODEL=()

# Parallel arrays populated by swarmdev_select_models.
SEL_AGENT=(); SEL_MODEL=(); SEL_EXTRA=()

swarmdev_trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

swarmdev_read_map() {
  local path="$1" line a tier cn cm ct xn xm xe xs
  [[ -f "$path" ]] || { echo "Missing platform mapping file: $path" >&2; exit 1; }
  while IFS='|' read -r a tier cn cm ct xn xm xe xs || [[ -n "$a" ]]; do
    line="$(swarmdev_trim "$a")"
    if [[ -z "$line" || "${line:0:1}" == "#" ]]; then
      continue
    fi
    [[ -n "$xs" ]] || { echo "Malformed row in $path: $a" >&2; exit 1; }
    MAP_AGENT+=("$line")
    MAP_TIER+=("$(swarmdev_trim "$tier")")
    MAP_CLAUDE_NAME+=("$(swarmdev_trim "$cn")")
    MAP_CLAUDE_MODEL+=("$(swarmdev_trim "$cm")")
    MAP_CLAUDE_TOOLS+=("$(swarmdev_trim "$ct")")
    MAP_CODEX_NAME+=("$(swarmdev_trim "$xn")")
    MAP_CODEX_MODEL+=("$(swarmdev_trim "$xm")")
    MAP_CODEX_EFFORT+=("$(swarmdev_trim "$xe")")
    MAP_CODEX_SANDBOX+=("$(swarmdev_trim "$xs")")
  done < "$path"
}

# Reads install/models.psv: the per-platform models offered by the picker.
swarmdev_read_catalog() {
  local path="$1" line t tier model extra desc
  [[ -f "$path" ]] || { echo "Missing model catalog file: $path" >&2; exit 1; }
  while IFS='|' read -r t tier model extra desc || [[ -n "$t" ]]; do
    line="$(swarmdev_trim "$t")"
    if [[ -z "$line" || "${line:0:1}" == "#" ]]; then
      continue
    fi
    [[ -n "$desc" ]] || { echo "Malformed row in $path: $t" >&2; exit 1; }
    CAT_TARGET+=("$line")
    CAT_TIER+=("$(swarmdev_trim "$tier")")
    CAT_MODEL+=("$(swarmdev_trim "$model")")
    CAT_EXTRA+=("$(swarmdev_trim "$extra")")
    CAT_DESC+=("$(swarmdev_trim "$desc")")
  done < "$path"
}

swarmdev_tier_guidance() {
  case "$1" in
    low)    printf 'mechanical, high-volume work - favour speed and cost' ;;
    medium) printf 'balanced implementation and documentation work' ;;
    high)   printf 'deep reasoning for planning, design and review' ;;
    *)      printf 'no strong preference' ;;
  esac
}

# swarmdev_map_index <agent-name> -> echoes index, or empty when unmapped.
swarmdev_map_index() {
  local want="$1" i
  for i in "${!MAP_AGENT[@]}"; do
    [[ "${MAP_AGENT[$i]}" == "$want" ]] && { printf '%s' "$i"; return 0; }
  done
  return 1
}

swarmdev_resolve_targets() {
  local requested="$1"
  case ",$requested," in
    *,all,*) printf 'copilot claude codex' ;;
    *) printf '%s' "${requested//,/ }" ;;
  esac
}

# swarmdev_agents_dir <target> <destination-override>
swarmdev_agents_dir() {
  local target="$1" dest="$2" root
  case "$target" in
    copilot) root="$HOME/.copilot" ;;
    claude)  root="$HOME/.claude" ;;
    codex)   root="$HOME/.codex" ;;
    *) echo "Unknown target '$target'" >&2; exit 1 ;;
  esac
  [[ -n "$dest" ]] && root="$dest"
  printf '%s/agents' "$root"
}

# swarmdev_skills_dir <target> <destination-override> <skills-override>
swarmdev_skills_dir() {
  local target="$1" dest="$2" skills="$3"
  [[ -n "$skills" ]] && { printf '%s' "$skills"; return; }
  # Codex reads agents from ~/.codex/agents but skills from ~/.agents/skills.
  if [[ "$target" == "codex" && -z "$dest" ]]; then
    printf '%s/.agents/skills' "$HOME"
    return
  fi
  case "$target" in
    copilot) printf '%s/skills' "${dest:-$HOME/.copilot}" ;;
    claude)  printf '%s/skills' "${dest:-$HOME/.claude}" ;;
    codex)   printf '%s/skills' "$dest" ;;
  esac
}

swarmdev_reload_hint() {
  case "$1" in
    copilot) printf 'Reload the VS Code window so Copilot picks up the new agents and skills.' ;;
    claude)  printf 'Restart Claude Code if ~/.claude/agents did not exist before this session.' ;;
    codex)   printf 'Restart Codex so it picks up the new custom agents and skills.' ;;
  esac
}

swarmdev_strip_quotes() {
  local v first last
  v="$(swarmdev_trim "$1")"
  if [[ ${#v} -ge 2 ]]; then
    first="${v:0:1}"; last="${v:${#v}-1:1}"
    if [[ "$first" == "$last" && ( "$first" == "'" || "$first" == '"' ) ]]; then
      v="${v:1:${#v}-2}"
    fi
  fi
  printf '%s' "$v"
}

# Frontmatter/body accessors. Each re-reads the file; agent counts are tiny.
swarmdev_fm_value() {
  local file="$1" key="$2"
  awk -v key="$key" '
    { sub(/\r$/, "") }
    NR==1 && $0 ~ /^---[[:space:]]*$/ { infm=1; next }
    infm && $0 ~ /^---[[:space:]]*$/ { exit }
    infm && index($0, key ":") == 1 {
      sub("^" key ":[[:space:]]*", "", $0); print; exit
    }' "$file"
}

swarmdev_body() {
  local file="$1" start
  start="$(awk '{ sub(/\r$/, "") } NR>1 && /^---[[:space:]]*$/ { print NR+1; exit }' "$file")"
  [[ -n "$start" ]] || { echo "$file has no closing '---' for its frontmatter." >&2; exit 1; }
  tail -n "+$start" "$file" | tr -d '\r' | awk '{ if (NF==0 && !seen) next; seen=1; print }'
}

# Copilot allows `model: X` or `model: ['X', 'Y']`; the picker works on one value.
swarmdev_primary_model() {
  local v
  v="$(swarmdev_trim "$1")"
  if [[ -z "$v" ]]; then return 0; fi
  if [[ "${v:0:1}" == "[" ]]; then
    v="${v#[}"
    v="${v%]}"
    v="${v%%,*}"
  fi
  swarmdev_strip_quotes "$v"
}

# Fills FOUND_AGENT / FOUND_FILE / FOUND_MODEL from a directory of *.agent.md.
swarmdev_discover_agents() {
  local dir="$1" f name model
  FOUND_AGENT=(); FOUND_FILE=(); FOUND_MODEL=()
  for f in "$dir"/*.agent.md; do
    [[ -e "$f" ]] || continue
    name="$(swarmdev_strip_quotes "$(swarmdev_fm_value "$f" name)")"
    model="$(swarmdev_primary_model "$(swarmdev_fm_value "$f" model)")"
    FOUND_AGENT+=("$name"); FOUND_FILE+=("$f"); FOUND_MODEL+=("$model")
  done
}

# swarmdev_found_index <agent-name> -> echoes index, or empty when not found.
swarmdev_found_index() {
  local want="$1" i n=${#FOUND_AGENT[@]}
  for (( i=0; i<n; i++ )); do
    if [[ "${FOUND_AGENT[$i]}" == "$want" ]]; then printf '%s' "$i"; return 0; fi
  done
  return 1
}

# swarmdev_sel_index <agent-name> -> echoes index into SEL_*, or empty.
swarmdev_sel_index() {
  local want="$1" i n=${#SEL_AGENT[@]}
  for (( i=0; i<n; i++ )); do
    if [[ "${SEL_AGENT[$i]}" == "$want" ]]; then printf '%s' "$i"; return 0; fi
  done
  return 1
}

# Prompt on stderr so the answer can be captured from stdout; reads stdin, which
# makes the picker scriptable (echo "2\n1\n..." | install.sh --interactive).
swarmdev_prompt() {
  local prompt="$1" answer=""
  printf '%s' "$prompt" >&2
  IFS= read -r answer || answer=""
  printf '%s' "$answer"
}

# swarmdev_select_models <target>
# Prompts once per agent and fills SEL_AGENT / SEL_MODEL / SEL_EXTRA.
swarmdev_select_models() {
  local target="$1" i j k n m count def ans agent tier cur mark
  local ci=()
  SEL_AGENT=(); SEL_MODEL=(); SEL_EXTRA=()

  n=${#CAT_TARGET[@]}
  for (( i=0; i<n; i++ )); do
    if [[ "${CAT_TARGET[$i]}" == "$target" ]]; then ci+=("$i"); fi
  done
  count=${#ci[@]}
  if [[ $count -eq 0 ]]; then
    echo "models.psv lists no models for target '$target'." >&2
    exit 1
  fi

  printf '\n\033[36m==> Model selection for '\''%s'\''\033[0m\n' "$target"
  echo "  Tier guide: low = fastest and cheapest, medium = balanced, high = deepest reasoning."
  echo "  Press Enter to keep the recommended default shown in brackets."

  m=${#MAP_AGENT[@]}
  for (( j=0; j<m; j++ )); do
    agent="${MAP_AGENT[$j]}"
    if ! swarmdev_found_index "$agent" >/dev/null; then continue; fi
    tier="${MAP_TIER[$j]}"

    case "$target" in
      claude) cur="${MAP_CLAUDE_MODEL[$j]}" ;;
      codex)  cur="${MAP_CODEX_MODEL[$j]}" ;;
      *)      cur="${FOUND_MODEL[$(swarmdev_found_index "$agent")]}" ;;
    esac

    def=0
    for (( i=0; i<count; i++ )); do
      k="${ci[$i]}"
      if [[ "${CAT_MODEL[$k]}" != "$cur" ]]; then continue; fi
      if [[ "$target" == "codex" && -n "${MAP_CODEX_EFFORT[$j]}" && "${CAT_EXTRA[$k]}" != "${MAP_CODEX_EFFORT[$j]}" ]]; then continue; fi
      def=$(( i + 1 ))
      break
    done
    if [[ $def -eq 0 ]]; then
      for (( i=0; i<count; i++ )); do
        k="${ci[$i]}"
        if [[ "${CAT_TIER[$k]}" == "$tier" ]]; then def=$(( i + 1 )); break; fi
      done
    fi
    if [[ $def -eq 0 ]]; then def=1; fi

    printf '\n  %s - recommended tier: %s (%s)\n' "$agent" "$tier" "$(swarmdev_tier_guidance "$tier")"
    for (( i=0; i<count; i++ )); do
      k="${ci[$i]}"
      if [[ $(( i + 1 )) -eq $def ]]; then mark=" (default)"; else mark=""; fi
      printf '    %d) [%-6s] %s - %s%s\n' "$(( i + 1 ))" "${CAT_TIER[$k]}" "${CAT_MODEL[$k]}" "${CAT_DESC[$k]}" "$mark"
    done

    while true; do
      ans="$(swarmdev_trim "$(swarmdev_prompt "  Model for $agent [$def]: ")")"
      if [[ -z "$ans" ]]; then ans="$def"; fi
      if [[ "$ans" =~ ^[0-9]+$ ]] && [[ "$ans" -ge 1 ]] && [[ "$ans" -le $count ]]; then
        k="${ci[$(( ans - 1 ))]}"
        SEL_AGENT+=("$agent"); SEL_MODEL+=("${CAT_MODEL[$k]}"); SEL_EXTRA+=("${CAT_EXTRA[$k]}")
        break
      fi
      printf '\033[33m  Enter a number between 1 and %d.\033[0m\n' "$count"
    done
  done
}

# swarmdev_rewrite_names <field: claude|codex>  (body on stdin)
swarmdev_rewrite_names() {
  local field="$1" text i from to
  text="$(cat)"
  for i in "${!MAP_AGENT[@]}"; do
    from="${MAP_AGENT[$i]}"
    if [[ "$field" == "claude" ]]; then to="${MAP_CLAUDE_NAME[$i]}"; else to="${MAP_CODEX_NAME[$i]}"; fi
    if [[ "$from" != "$to" ]]; then
      text="${text//"$from"/"$to"}"
    fi
  done
  printf '%s' "$text"
}

# swarmdev_render_claude <file> <index> [model-override]
swarmdev_render_claude() {
  local file="$1" i="$2" model_override="${3:-}" desc body model
  desc="$(swarmdev_fm_value "$file" description)"
  [[ -n "$desc" ]] || desc="'SwarmDev agent'"
  desc="$(printf '%s' "$desc" | swarmdev_rewrite_names claude)"
  body="$(swarmdev_body "$file" | swarmdev_rewrite_names claude)"
  model="${MAP_CLAUDE_MODEL[$i]}"
  if [[ -n "$model_override" ]]; then model="$model_override"; fi
  printf -- '---\nname: %s\ndescription: %s\ntools: %s\nmodel: %s\n---\n\n%s\n' \
    "${MAP_CLAUDE_NAME[$i]}" "$desc" "${MAP_CLAUDE_TOOLS[$i]}" "$model" "$body"
}

# swarmdev_render_codex <file> <index> [model-override] [effort-override]
swarmdev_render_codex() {
  local file="$1" i="$2" model_override="${3:-}" effort_override="${4:-}" desc body model effort
  desc="$(swarmdev_strip_quotes "$(swarmdev_fm_value "$file" description)")"
  desc="$(printf '%s' "$desc" | swarmdev_rewrite_names codex)"
  desc="${desc//\\/\\\\}"
  desc="${desc//\"/\\\"}"
  body="$(swarmdev_body "$file" | swarmdev_rewrite_names codex)"
  if [[ "$body" == *"'''"* ]]; then
    echo "The body of $file contains ''' which cannot be embedded in a TOML literal string." >&2
    exit 1
  fi
  model="${MAP_CODEX_MODEL[$i]}"
  if [[ -n "$model_override" ]]; then model="$model_override"; fi
  effort="${MAP_CODEX_EFFORT[$i]}"
  if [[ -n "$effort_override" ]]; then effort="$effort_override"; fi
  printf 'name = "%s"\ndescription = "%s"\nmodel = "%s"\nmodel_reasoning_effort = "%s"\nsandbox_mode = "%s"\ndeveloper_instructions = %s\n%s\n%s\n' \
    "${MAP_CODEX_NAME[$i]}" "$desc" "$model" "$effort" "${MAP_CODEX_SANDBOX[$i]}" \
    "'''" "$body" "'''"
}

# swarmdev_set_copilot_model <file> <model> -> rewrites the frontmatter `model:` line.
swarmdev_set_copilot_model() {
  local file="$1" model="$2"
  awk -v m="$model" '
    BEGIN { infm = 0; done = 0 }
    { sub(/\r$/, "") }
    NR == 1 && /^---[[:space:]]*$/ { print; infm = 1; next }
    infm && /^---[[:space:]]*$/ {
      if (!done) { print "model: " m; done = 1 }
      print; infm = 0; next
    }
    infm && /^model:/ { if (!done) { print "model: " m; done = 1 } next }
    { print }
  ' "$file"
}

# swarmdev_agent_filename <target> <index> <source-basename>
swarmdev_agent_filename() {
  case "$1" in
    copilot) printf '%s' "$3" ;;
    claude)  printf '%s.md' "${MAP_CLAUDE_NAME[$2]}" ;;
    codex)   printf '%s.toml' "${MAP_CODEX_NAME[$2]}" ;;
  esac
}
