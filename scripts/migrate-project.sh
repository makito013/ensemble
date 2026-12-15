#!/usr/bin/env bash
# migrate-project.sh — converts a per-project install of the pipeline into the
# global layout. Template copies go away; what the project changed survives as
# an adjustment (.agents/ajustes/) or, when the change is more than added
# lines, as a registered full copy. Project data is never touched, everything
# removed is in the backup, and versioned files are never modified.
#
# Usage: migrate-project.sh <project-dir> [--dry-run] [--remove-tracked]
#   --dry-run         print the same decisions and change nothing
#   --remove-tracked  also delete VERSIONED pipeline commands/skills from the
#                     working tree (the owner commits the removal)
#
# Output: one decision per line —
#   MOVE agentes -> .agents     install from before .agents/ existed
#   REMOVE <path>               unchanged template (or replaced by the global)
#   REMOVE_CUSTOMIZED <path>    had local changes that only the backup keeps
#   TO_ADJUST <path>            added lines moved to .agents/ajustes/<NAME>.md
#   KEEP_LOCAL <path> base=<blob|null>   registered as a full local copy
#   KEEP_SKILL <path>           customized Antigravity skill, left in place
#   SKIP_TRACKED <path>         versioned and harmless: left in place
#   BLOCKED <path>              versioned and would break: see exit 3
#   STALE_BLOCK AGENTS.md       versioned file with the old pipeline block
# then REMOVED= TO_ADJUST= KEPT_LOCAL= SKIPPED_TRACKED= BACKUP=, or
# NOTHING_TO_MIGRATE.
#
# Exit codes: 0 ok; 2 usage, or both ./agentes and ./.agents are installs;
# 3 blocked by versioned files, nothing changed; 4 the global commands are not
# installed in this Claude profile yet, nothing changed.
set -euo pipefail

usage() { sed -n '2,/^# Exit codes/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
GLOBAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
DRY=0 REMOVE_TRACKED=0 PROJECT=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --remove-tracked) REMOVE_TRACKED=1 ;;
    -*) usage ;;
    *) [[ -z "$PROJECT" ]] || usage; PROJECT="$arg" ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" ]] || usage
cd "$PROJECT"
PROJECT="$(pwd -P)"
SELF=0; [[ "$PROJECT" == "$GLOBAL" ]] && SELF=1

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT

# --- what is installed here ---
REG=".agents/.copias-locais.json"
registered() { [[ -f "$REG" ]] && grep -qF "\"$1.md\":" "$REG"; }
new_install=0 old_install=0
if [[ -f .agents/.init-manifest.json ]] || { [[ -f .agents/PIPELINE.md ]] && ! registered PIPELINE; }; then new_install=1; fi
if [[ "$SELF" -eq 0 && -f agentes/PIPELINE.md && ! -f "$REG" ]]; then old_install=1; fi
if [[ $new_install -eq 1 && $old_install -eq 1 ]]; then
  echo "migrate-project: both ./agentes and ./.agents look like installs; keep one and run again" >&2
  exit 2
fi
if [[ $new_install -eq 0 && $old_install -eq 0 ]]; then echo "NOTHING_TO_MIGRATE"; exit 0; fi
if [[ ! -e "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/commands/orquestrador.md" ]]; then
  echo "migrate-project: global commands missing in ${CLAUDE_CONFIG_DIR:-$HOME/.claude}; run install.sh/install.ps1 first" >&2
  [[ "$DRY" -eq 1 ]] || exit 4
fi

A=".agents"            # where the persona copies are read from
if [[ $old_install -eq 1 ]]; then A="agentes"; fi

git ls-files >"$W/tracked" 2>/dev/null || : >"$W/tracked"
is_tracked() { awk -v p="$1" '$0 == p || index($0, p "/") == 1 { f = 1; exit } END { exit !f }' "$W/tracked"; }

# Every version a template ever had: "<path> <blob>".
git -C "$GLOBAL" log --all --raw --no-abbrev --no-renames --format= -- \
  agentes commands .claude/commands gemini/skills codex/skills cursor skills 2>/dev/null |
  awk -F'\t' '{ split($1, m, " "); if (m[4] !~ /^0+$/) print $2, m[4] }' | LC_ALL=C sort -u >"$W/versions"
blobs_of() { awk -v p="$1" 'substr($0, 1, length($0) - 41) == p { print substr($0, length($0) - 39) }' "$W/versions"; }

# $1 = local file, $2 = template path in the global repo.
# Sets CLASS: same | added | changed | unknown, BASE (blob or null) and, for
# `added`, writes the added lines grouped by section to $W/rules, $W/learned.
classify() {
  local blob n best=999999 total
  CLASS=unknown BASE=null
  tr -d '\r' <"$1" >"$W/local"
  if [[ -f "$GLOBAL/$2" ]]; then
    tr -d '\r' <"$GLOBAL/$2" >"$W/cand"
    if cmp -s "$W/local" "$W/cand"; then CLASS=same; return 0; fi
  fi
  blob="$(git hash-object --no-filters "$W/local")"
  blobs_of "$2" >"$W/blobs"
  if grep -qx "$blob" "$W/blobs"; then CLASS=same; BASE="$blob"; return 0; fi
  while IFS= read -r blob; do
    git -C "$GLOBAL" cat-file -p "$blob" 2>/dev/null | tr -d '\r' >"$W/cand" || continue
    n="$(diff "$W/cand" "$W/local" | grep -c '^[<>]' || true)"
    if [[ "$n" -lt "$best" ]]; then best="$n"; BASE="$blob"; cp "$W/cand" "$W/base"; fi
  done <"$W/blobs"
  [[ "$BASE" != null ]] || return 0
  if [[ "$best" -eq 0 ]]; then CLASS=same; return 0; fi
  total="$(wc -l <"$W/base")"
  # diff exits 1 when files differ: never test it through a pipe (pipefail).
  diff "$W/base" "$W/local" >"$W/diff" || true
  if grep -q '^<' "$W/diff"; then
    CLASS=changed
    # More lines changed than the template has: not derived from it any more.
    if [[ "$best" -gt "$total" ]]; then BASE=null; fi
    return 0
  fi
  CLASS=added
  sed -n 's/^[0-9]*a\([0-9]*\),\{0,1\}\([0-9]*\)$/\1 \2/p' "$W/diff" >"$W/hunks"
  awk -v rules="$W/rules" -v learned="$W/learned" '
    BEGIN { printf "" >rules; printf "" >learned }
    FILENAME == ARGV[1] { to = ($2 == "") ? $1 : $2; for (i = $1; i <= to; i++) add[i] = 1; next }
    { line = $0; heading = (line ~ /^#+ /) }
    heading && !(FNR in add) { section = line; sub(/^#+ */, "", section) }
    !(FNR in add) { kind = ""; next }
    line ~ /^## Aprendizados[ \t]*$/ { kind = "learned"; next }
    line ~ /^- [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ { kind = "learned"; print line >learned; next }
    heading { kind = "" }
    kind == "learned" && line ~ /^[ \t]+[^ \t]/ { print line >learned; next }
    line ~ /^[ \t]*$/ { next }
    { if (section != shown) { printf "### Em \"%s\"\n\n", section >rules; shown = section }
      kind = "rule"; print line >rules }
  ' "$W/hunks" "$W/local"
}

# --- plan: "<action> <path>[ base=<blob>]" ---
: >"$W/plan"
mkdir -p "$W/adjust"
plan() { echo "$*" >>"$W/plan"; }
queue_adjust() {   # $1 = persona name; appends what classify() separated
  cat "$W/rules" >>"$W/adjust/$1.rules"
  touch "$W/adjust/$1.learned"
  grep -vxF -f "$W/adjust/$1.learned" "$W/learned" >"$W/new" || true
  if [[ ! -s "$W/adjust/$1.learned" ]]; then cp "$W/learned" "$W/new"; fi
  cat "$W/new" >>"$W/adjust/$1.learned"
}

awk '{ p = substr($0, 1, length($0) - 41) } p ~ /^agentes\/[^\/]+\.md$/ { sub(/^agentes\//, "", p); print p }' "$W/versions" >"$W/names"
(cd "$GLOBAL/agentes" && ls *.md) >>"$W/names"
LC_ALL=C sort -u -o "$W/names" "$W/names"
while IFS= read -r f; do
  case "$f" in CONTEXTO.md | TEAM.md | PIPELINE-STATE.md | DESIGN-STATE.md) continue ;; esac
  name="${f%.md}"
  if [[ -f "$A/$f.new" ]] && ! is_tracked "$A/$f.new"; then plan "REMOVE .agents/$f.new"; fi
  [[ -f "$A/$f" ]] || continue
  if registered "$name"; then continue; fi
  if [[ "$A" == .agents ]] && is_tracked "$A/$f"; then plan "SKIP_TRACKED .agents/$f"; continue; fi
  classify "$A/$f" "agentes/$f"
  case "$CLASS" in
    same) plan "REMOVE .agents/$f" ;;
    added) plan "TO_ADJUST .agents/$f"; queue_adjust "$name" ;;
    *) plan "KEEP_LOCAL .agents/$f base=$BASE" ;;
  esac
done <"$W/names"

# Files replaced by the global version whatever their content. $1 = path in the
# project, $2 = template path, $3 = skip|block when versioned.
plan_replaced() {
  local action=REMOVE
  [[ -e "$1" ]] || return 0
  if is_tracked "$1"; then
    if [[ "$3" == skip ]]; then plan "SKIP_TRACKED ${4:-$1}"; return 0; fi
    if [[ "$REMOVE_TRACKED" -eq 0 ]]; then plan "BLOCKED ${4:-$1}"; return 0; fi
  fi
  if [[ -f "$1" ]]; then
    classify "$1" "$2"
    if [[ "$CLASS" != same ]]; then action=REMOVE_CUSTOMIZED; fi
  fi
  plan "$action ${4:-$1}"
}
templates_in() { awk -v d="$1/" 'index($0, d) == 1 { p = substr($0, length(d) + 1, length($0) - 41 - length(d)); print p }' "$W/versions"; }

{ templates_in agentes/scripts; ls "$GLOBAL/agentes/scripts"; } | LC_ALL=C sort -u >"$W/scripts"
while IFS= read -r f; do
  if [[ "$A" == .agents ]]; then plan_replaced "$A/scripts/$f" "agentes/scripts/$f" skip
  elif [[ -f "$A/scripts/$f" ]]; then plan "REMOVE .agents/scripts/$f"; fi
done <"$W/scripts"
if [[ -f .agents/.init-manifest.json ]]; then plan "REMOVE .agents/.init-manifest.json"; fi

{ templates_in gemini/skills | sed 's#/.*##'; ls "$GLOBAL/gemini/skills"; } | LC_ALL=C sort -u >"$W/skills"
if [[ -L .agents/skills ]]; then
  plan "REMOVE .agents/skills"
else
  while IFS= read -r s; do
    dir=".agents/skills/$s"
    [[ -d "$dir" ]] || continue
    if is_tracked "$dir" && [[ "$REMOVE_TRACKED" -eq 0 ]]; then plan "BLOCKED $dir"; continue; fi
    if [[ -f "$dir/SKILL.md" ]]; then
      classify "$dir/SKILL.md" "gemini/skills/$s/SKILL.md"
      name="$(printf '%s' "$s" | tr '[:lower:]' '[:upper:]')"
      if [[ "$CLASS" == added && -f "$GLOBAL/agentes/$name.md" ]]; then queue_adjust "$name"
      elif [[ "$CLASS" != same ]]; then plan "KEEP_SKILL $dir"; continue; fi
    fi
    plan "REMOVE $dir"
  done <"$W/skills"
fi

if [[ "$SELF" -eq 0 ]]; then
  { templates_in commands; (cd "$GLOBAL/commands" && ls *.md); } | grep '\.md$' | LC_ALL=C sort -u >"$W/commands"
  while IFS= read -r f; do plan_replaced ".claude/commands/$f" "commands/$f" block; done <"$W/commands"
  if [[ -d .claude/skills/coding-standards ]]; then
    if is_tracked .claude/skills/coding-standards; then plan "SKIP_TRACKED .claude/skills/coding-standards"
    else plan "REMOVE .claude/skills/coding-standards"; fi
  fi
  for e in codex cursor; do
    { templates_in "$e/skills" | sed 's#/.*##'; ls "$GLOBAL/$e/skills"; } | LC_ALL=C sort -u >"$W/eskills"
    while IFS= read -r s; do plan_replaced ".$e/skills/$s" - block; done <"$W/eskills"
  done
  plan_replaced .cursor/rules/coding-standards.mdc cursor/rules/coding-standards.mdc skip
  if [[ -f AGENTS.md ]] && grep -qF '<!-- agentes-pipeline:begin -->' AGENTS.md && is_tracked AGENTS.md; then
    plan "STALE_BLOCK AGENTS.md"
  fi
fi

# --- report, then act ---
if [[ $old_install -eq 1 ]]; then echo "MOVE agentes -> .agents"; fi
cat "$W/plan"
if grep -q '^BLOCKED ' "$W/plan"; then
  echo "migrate-project: the project versions pipeline commands or skills that would stop working; nothing changed (use --remove-tracked to delete them, then commit)" >&2
  exit 3
fi
count() { grep -c "^$1" "$W/plan" || true; }
BACKUP=none
if [[ "$DRY" -eq 0 ]]; then
  BACKUP=".agents-backups/$(date +%Y%m%d-%H%M%S)"
  n=1; while [[ -e "$BACKUP" ]]; do n=$((n + 1)); BACKUP="${BACKUP%%_*}_$n"; done
  mkdir -p "$BACKUP"
  if [[ $old_install -eq 1 ]]; then
    cp -Rp agentes "$BACKUP/agentes"
    mkdir -p .agents
    cp -Rp agentes/. .agents/
    if ! is_tracked agentes; then rm -rf agentes; fi
  elif [[ -d .agents ]]; then
    mkdir -p "$BACKUP/.agents"
    for entry in .agents/* .agents/.[!.]*; do
      [[ -e "$entry" ]] || continue
      case "$entry" in .agents/.backup-*) continue ;; esac   # older in-tree backups
      cp -Rp "$entry" "$BACKUP/.agents/"
    done
  fi
  if [[ -f AGENTS.md ]]; then cp -p AGENTS.md "$BACKUP/"; fi
  sed -n 's/^REMOVE[_A-Z]* \(\.c.*\)/\1/p' "$W/plan" | while IFS= read -r p; do
    mkdir -p "$BACKUP/$(dirname "$p")"
    cp -Rp "$p" "$BACKUP/$p"
  done

  : >"$W/registry"
  if [[ -f "$REG" ]]; then
    sed -n 's/^ *"\(.*\)\.md": *{ *"base": *"\{0,1\}\([0-9a-z]*\)"\{0,1\} *}.*/\1 \2/p' "$REG" >"$W/registry"
  fi
  while read -r action path extra; do
    case "$action" in
      REMOVE | REMOVE_CUSTOMIZED | TO_ADJUST) rm -rf "${path:?}${extra:+ $extra}" ;;
      KEEP_LOCAL)
        bash "$GLOBAL/scripts/rewrite-pipeline-paths.sh" "$path"
        name="$(basename "$path" .md)"
        echo "$name ${extra#base=}" >>"$W/registry" ;;
    esac
  done <"$W/plan"
  rmdir .agents/scripts .agents/skills .claude/commands .claude/skills .claude \
    .codex/skills .codex .cursor/skills .cursor/rules .cursor 2>/dev/null || true

  for rules in "$W"/adjust/*.rules; do
    [[ -f "$rules" ]] || continue
    name="$(basename "$rules" .rules)"
    out=".agents/ajustes/$name.md"
    mkdir -p .agents/ajustes
    if [[ -f "$out" ]]; then
      { echo; cat "$rules" "$W/adjust/$name.learned"; } >>"$out"
    else
      { printf '# Ajustes de %s neste projeto\n\n## Regras\n\n' "$name"
        cat "$rules"
        printf '\n## Aprendizados\n'
        cat "$W/adjust/$name.learned"; } >"$out"
    fi
    bash "$GLOBAL/scripts/rewrite-pipeline-paths.sh" "$out"
  done

  # Always written: its presence marks the project as migrated.
  LC_ALL=C sort -u "$W/registry" |
    awk 'BEGIN { print "{\n  \"version\": 1,\n  \"copies\": {" }
         { v = ($2 == "null") ? "null" : "\"" $2 "\""
           printf "%s    \"%s.md\": { \"base\": %s }", (NR > 1 ? ",\n" : ""), $1, v }
         END { print "\n  }\n}" }' >"$REG"
  if [[ "$SELF" -eq 0 && -f AGENTS.md ]] && grep -qF '<!-- agentes-pipeline:begin -->' AGENTS.md && ! is_tracked AGENTS.md; then
    bash "$GLOBAL/scripts/agents-md-block.sh" apply AGENTS.md "$GLOBAL/codex/AGENTS-block.md"
  fi
  bash "$GLOBAL/agentes/scripts/agent-local.sh" ensure-ignored .agents
  bash "$GLOBAL/agentes/scripts/agent-local.sh" ensure-ignored .agents-backups
fi
echo "REMOVED=$(count REMOVE)"
echo "TO_ADJUST=$(count 'TO_ADJUST ')"
echo "KEPT_LOCAL=$(count 'KEEP_LOCAL ')"
echo "SKIPPED_TRACKED=$(count 'SKIP_TRACKED ')"
echo "BACKUP=$BACKUP"
