#!/usr/bin/env bash
# agent-local.sh — which pipeline file does THIS project use? Personas, flows
# and scripts live once in the global install; a project may add an adjustment
# (.agents/ajustes/<NAME>.md, read after the persona) or, as an exception,
# register a full copy (.agents/<NAME>.md) that replaces the global file.
# Rules: agentes/LOCAL.md. Run from the project root; never uses the network.
#
# Usage:
#   agent-local.sh init              create ./.agents/, keep it out of git, print
#                                    GLOBAL=, LEGACY=yes|no and one line per
#                                    LOCAL=<NAME> <path> / AJUSTE=<NAME> <path> /
#                                    STALE=<NAME>
#   agent-local.sh resolve <NAME>    PERSONA= AJUSTE= ORIGEM= DESATUALIZADA=
#   agent-local.sh status            one line per copy and per adjustment
#   agent-local.sh copy <NAME>       register a full copy of the global file
#   agent-local.sh adjust <NAME>     create an empty adjustment
#   agent-local.sh refresh [<NAME>]  three-way merge the copies with the global
#   agent-local.sh accept <NAME>     the copy was merged by hand: mark as current
#   agent-local.sh ensure-ignored <path>
#
# Exit codes: 0 ok; 1 error (refresh: a copy could not be written); 2 usage; 3 refresh left conflicts (<NAME>.md.new);
# 4 unknown name or missing global install; 5 copy would overwrite a file.
set -euo pipefail

usage() { sed -n '2,/^# Exit codes/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "agent-local: $2" >&2; exit "$1"; }

GLOBAL_ROOT="${AGENTES_PIPELINE_HOME:-$(dirname "${BASH_SOURCE[0]}")/../..}"
[[ -d "$GLOBAL_ROOT/agentes" ]] || die 4 "global install not found at $GLOBAL_ROOT"
GLOBAL_ROOT="$(cd "$GLOBAL_ROOT" && pwd -P)"
DATA=".agents"
REGISTRY="$DATA/.copias-locais.json"

# Absolute path an agent's file tool can open: D:/x on Windows, /x elsewhere.
native_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}
project_path() { native_path "$(pwd -P)/$1"; }

NAME=""
parse_name() {
  [[ -n "${1:-}" ]] || usage
  NAME="$(printf '%s' "${1%.md}" | tr '[:lower:]' '[:upper:]')"
  [[ "$NAME" =~ ^[A-Z][A-Z0-9-]*$ ]] || die 2 "invalid name: $1"
}

# Line endings never count as a difference between two versions.
blob_of() { tr -d '\r' <"$1" | git hash-object --stdin; }

# --- registry: one `"<NAME>.md": { "base": "<blob>"|null }` per line ---
registered() {
  [[ -f "$REGISTRY" ]] || return 0
  sed -n 's/^ *"\([A-Z][A-Z0-9-]*\)\.md": *{ *"base": *"\{0,1\}\([0-9a-z]*\)"\{0,1\} *}.*/\1 \2/p' "$REGISTRY"
}
base_of() { registered | awk -v n="$1" '$1 == n { print $2; exit }'; }
is_copy() { [[ -f "$DATA/$1.md" && -n "$(base_of "$1")" ]]; }

register() {
  local name="$1" base="$2" tmp
  mkdir -p "$DATA"
  tmp="$(mktemp "$DATA/.copias-locais.XXXXXX")"
  { registered | awk -v n="$name" '$1 != n'; echo "$name $base"; } | LC_ALL=C sort |
    awk 'BEGIN { print "{\n  \"version\": 1,\n  \"copies\": {" }
         { v = ($2 == "null") ? "null" : "\"" $2 "\""
           printf "%s    \"%s.md\": { \"base\": %s }", (NR > 1 ? ",\n" : ""), $1, v }
         END { print "\n  }\n}" }' >"$tmp"
  mv -f "$tmp" "$REGISTRY"
}

is_stale() {
  local name="$1"
  [[ -f "$GLOBAL_ROOT/agentes/$name.md" ]] || return 1
  [[ "$(base_of "$name")" != "$(blob_of "$GLOBAL_ROOT/agentes/$name.md")" ]]
}

ensure_ignored() {
  local path="${1%/}" exclude
  [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" == true ]] || return 0
  git check-ignore -q "$path/x" && return 0
  # A project that versions this folder decided so; do not hide its new files.
  [[ -z "$(git ls-files -- "$path" | head -n 1)" ]] || return 0
  exclude="$(git rev-parse --git-path info/exclude)"
  mkdir -p "$(dirname "$exclude")"
  if [[ -s "$exclude" && -n "$(tail -c 1 "$exclude")" ]]; then echo >>"$exclude"; fi
  printf '%s/\n' "$path" >>"$exclude"
}

# The registry marks a migrated project, where versioned leftovers are expected.
leftover() {
  [[ -f "$1" ]] || return 1
  [[ ! -f "$REGISTRY" ]] || [[ -z "$(git ls-files -- "$1" 2>/dev/null)" ]]
}

cmd_init() {
  local name base f legacy=no
  mkdir -p "$DATA"
  ensure_ignored "$DATA"
  if leftover "$DATA/.init-manifest.json" || { leftover "$DATA/PIPELINE.md" && ! is_copy PIPELINE; }; then
    legacy=yes
  elif [[ -f agentes/PIPELINE.md && ! -f "$REGISTRY" && "$(pwd -P)" != "$GLOBAL_ROOT" ]]; then
    legacy=yes   # layout from before .agents/ existed
  fi
  echo "GLOBAL=$(native_path "$GLOBAL_ROOT")"
  echo "LEGACY=$legacy"
  while read -r name base; do
    [[ -n "$name" && -f "$DATA/$name.md" ]] || continue
    echo "LOCAL=$name $(project_path "$DATA/$name.md")"
    if is_stale "$name"; then echo "STALE=$name"; fi
  done < <(registered)
  for f in "$DATA"/ajustes/*.md; do
    [[ -f "$f" ]] || continue
    echo "AJUSTE=$(basename "$f" .md) $(project_path "$f")"
  done
}

cmd_resolve() {
  parse_name "${1:-}"
  local persona origin=global stale=nao adjust=""
  if is_copy "$NAME"; then
    persona="$(project_path "$DATA/$NAME.md")"
    origin=local
    if is_stale "$NAME"; then stale=sim; fi
  elif [[ -f "$GLOBAL_ROOT/agentes/$NAME.md" ]]; then
    persona="$(native_path "$GLOBAL_ROOT/agentes/$NAME.md")"
  else
    die 4 "unknown persona: $NAME"
  fi
  if [[ -f "$DATA/ajustes/$NAME.md" ]]; then adjust="$(project_path "$DATA/ajustes/$NAME.md")"; fi
  printf 'PERSONA=%s\nAJUSTE=%s\nORIGEM=%s\nDESATUALIZADA=%s\n' "$persona" "$adjust" "$origin" "$stale"
}

cmd_status() {
  local name base f
  while read -r name base; do
    [[ -n "$name" && -f "$DATA/$name.md" ]] || continue
    if [[ "$base" == null ]]; then echo "$name copia base-desconhecida"
    elif is_stale "$name"; then echo "$name copia desatualizada"
    else echo "$name copia em-dia"; fi
  done < <(registered)
  for f in "$DATA"/ajustes/*.md; do
    if [[ -f "$f" ]]; then echo "$(basename "$f" .md) ajuste"; fi
  done
}

cmd_copy() {
  parse_name "${1:-}"
  local src="$GLOBAL_ROOT/agentes/$NAME.md"
  [[ -f "$src" ]] || die 4 "unknown persona: $NAME"
  [[ ! -e "$DATA/$NAME.md" ]] || die 5 "$DATA/$NAME.md already exists"
  mkdir -p "$DATA"
  ensure_ignored "$DATA"
  cp "$src" "$DATA/$NAME.md"
  register "$NAME" "$(blob_of "$src")"
  echo "COPIED=$NAME"
}

cmd_adjust() {
  parse_name "${1:-}"
  local f="$DATA/ajustes/$NAME.md"
  [[ -f "$GLOBAL_ROOT/agentes/$NAME.md" ]] || is_copy "$NAME" || die 4 "unknown persona: $NAME"
  mkdir -p "$DATA/ajustes"
  ensure_ignored "$DATA"
  [[ -f "$f" ]] || printf '# Ajustes de %s neste projeto\n\n## Regras\n\n## Aprendizados\n' "$NAME" >"$f"
  echo "AJUSTE=$(project_path "$f")"
}

# Versions from before the global layout write pipeline files as .agents/...;
# the migrated copy and the global no longer do, so the base must match them.
rewrite_old_paths() {
  local tool="$GLOBAL_ROOT/scripts/rewrite-pipeline-paths.sh"
  [[ ! -f "$tool" ]] || bash "$tool" "$1"
}

# 0 = refreshed or already current; 3 = conflict left in <NAME>.md.new; 1 = the
# copy could not be written. Runs inside `||`, where set -e is off: every write
# is checked here.
refresh_one() {
  local name="$1" local_file="$DATA/$1.md" src="$GLOBAL_ROOT/agentes/$1.md" base now tmp crlf=0
  if [[ ! -f "$src" ]]; then echo "NO_GLOBAL=$name"; return 0; fi
  base="$(base_of "$name")"
  now="$(blob_of "$src")"
  if [[ "$base" == "$now" ]]; then echo "CURRENT=$name"; return 0; fi
  tmp="$(mktemp -d)"
  tr -d '\r' <"$local_file" >"$tmp/local"
  tr -d '\r' <"$src" >"$tmp/global"
  if grep -q $'\r' "$local_file"; then crlf=1; fi
  if cmp -s "$tmp/local" "$tmp/global"; then
    cp "$tmp/local" "$tmp/merged"
  elif [[ "$base" == null ]] ||
    ! git -C "$GLOBAL_ROOT" cat-file -p "$base" 2>/dev/null | tr -d '\r' >"$tmp/base" ||
    ! rewrite_old_paths "$tmp/base" ||
    ! git merge-file -p "$tmp/local" "$tmp/base" "$tmp/global" >"$tmp/merged" 2>/dev/null; then
    rm -rf "$tmp"
    cp "$src" "$local_file.new" || return 1
    echo "CONFLICT=$name"
    return 3
  fi
  if [[ "$crlf" -eq 1 ]]; then sed -i 's/$/\r/' "$tmp/merged"; fi
  if ! cat "$tmp/merged" >"$local_file"; then
    rm -rf "$tmp"
    echo "agent-local: could not write $local_file; it was not updated" >&2
    return 1
  fi
  rm -rf "$tmp" "$local_file.new"
  register "$name" "$now" || return 1
  echo "REFRESHED=$name"
}

cmd_refresh() {
  local names name one rc=0
  if [[ -n "${1:-}" ]]; then
    parse_name "$1"
    is_copy "$NAME" || die 4 "no local copy registered: $NAME"
    names="$NAME"
  else
    names="$(registered | awk '{ print $1 }')"
  fi
  [[ -n "$names" ]] || return 0
  git -C "$GLOBAL_ROOT" rev-parse --git-dir >/dev/null 2>&1 ||
    die 1 "the global install is not a git repository, cannot merge: $GLOBAL_ROOT"
  for name in $names; do
    [[ -f "$DATA/$name.md" ]] || continue
    refresh_one "$name" || { one=$?; [[ $rc -eq 1 ]] || rc=$one; }
  done
  return "$rc"
}

cmd_accept() {
  parse_name "${1:-}"
  is_copy "$NAME" || die 4 "no local copy registered: $NAME"
  [[ -f "$GLOBAL_ROOT/agentes/$NAME.md" ]] || die 4 "unknown persona: $NAME"
  register "$NAME" "$(blob_of "$GLOBAL_ROOT/agentes/$NAME.md")"
  rm -f "$DATA/$NAME.md.new"
  echo "ACCEPTED=$NAME"
}

case "${1:-}" in
  init) cmd_init ;;
  resolve) cmd_resolve "${2:-}" ;;
  status) cmd_status ;;
  copy) cmd_copy "${2:-}" ;;
  adjust) cmd_adjust "${2:-}" ;;
  refresh) cmd_refresh "${2:-}" ;;
  accept) cmd_accept "${2:-}" ;;
  ensure-ignored) [[ -n "${2:-}" ]] || usage; ensure_ignored "$2" ;;
  *) usage ;;
esac
