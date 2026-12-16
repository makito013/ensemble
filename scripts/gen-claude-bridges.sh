#!/usr/bin/env bash
# gen-claude-bridges.sh — makes every commands/*.md available as a global
# Claude Code command in one profile. Each one is a file symlink to the source;
# where the system refuses file symlinks (Windows without developer mode), a
# bridge is written instead: same frontmatter, fixed body that reads the global
# command. install.ps1 has a native equivalent using the same template.
#
# A destination that is neither a link into <commands-dir> nor a bridge is the
# user's own command and is never touched. Links and bridges whose source no
# longer exists are removed.
#
# Usage: gen-claude-bridges.sh [--force-bridge] <commands-dir> <dest-commands-dir>
# Output: SKIPPED=<name> per untouched user command, then
#         LINKED=<n> BRIDGED=<n> SKIPPED=<n> PRUNED=<n>
set -euo pipefail

FORCE=0
if [[ "${1:-}" == --force-bridge ]]; then FORCE=1; shift; fi
[[ $# -eq 2 && -d "$1" ]] || { echo "usage: $0 [--force-bridge] <commands-dir> <dest-commands-dir>" >&2; exit 2; }
SRC="$(cd "$1" && pwd -P)"
DEST="$2"
TEMPLATE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/templates/claude-bridge.md"
MARKER='<!-- agentes-pipeline:bridge -->'
mkdir -p "$DEST"

is_bridge() { [[ -f "$1" && ! -L "$1" ]] && tr -d '\r' <"$1" | grep -qxF "$MARKER"; }
# A link is ours when it points at <any>/commands/<same name> of this source.
is_our_link() {
  [[ -L "$1" ]] || return 1
  local target dir
  target="$(readlink "$1")"
  if command -v cygpath >/dev/null 2>&1; then target="$(cygpath -u "$target")"; fi
  dir="$(cd "$(dirname "$target")" 2>/dev/null && pwd -P)" || return 1
  [[ "$dir" == "$SRC" ]]
}

try_link() {
  [[ "$FORCE" -eq 0 ]] || return 1
  rm -f "$2"
  # nativestrict: fail instead of silently copying when links are not allowed.
  MSYS="${MSYS:-} winsymlinks:nativestrict" ln -s "$1" "$2" 2>/dev/null || return 1
  [[ -L "$2" && -r "$2" ]] || { rm -f "$2"; return 1; }
}

write_bridge() {
  local src="$1" dest="$2" name="$3" tmp
  tmp="$(mktemp "$DEST/.bridge.XXXXXX")"
  {
    tr -d '\r' <"$src" | awk 'NR == 1 && $0 != "---" { exit } { print } NR > 1 && $0 == "---" { print ""; exit }'
    tr -d '\r' <"$TEMPLATE" | sed "s/{{name}}/$name/g"
  } >"$tmp"
  chmod 644 "$tmp"
  mv -f "$tmp" "$dest"
}

linked=0 bridged=0 skipped=0 pruned=0
for src in "$SRC"/*.md; do
  [[ -f "$src" ]] || continue
  name="$(basename "$src" .md)"
  dest="$DEST/$name.md"
  if is_our_link "$dest" && [[ "$FORCE" -eq 0 ]]; then linked=$((linked + 1)); continue; fi
  if [[ -e "$dest" || -L "$dest" ]] && ! is_bridge "$dest" && ! is_our_link "$dest"; then
    echo "SKIPPED=$name"
    skipped=$((skipped + 1))
    continue
  fi
  if try_link "$src" "$dest"; then linked=$((linked + 1)); else
    write_bridge "$src" "$dest" "$name"
    bridged=$((bridged + 1))
  fi
done

for dest in "$DEST"/*.md; do
  [[ -e "$dest" || -L "$dest" ]] || continue
  [[ -f "$SRC/$(basename "$dest")" ]] && continue
  if is_bridge "$dest" || is_our_link "$dest"; then rm -f "$dest"; pruned=$((pruned + 1)); fi
done
echo "LINKED=$linked BRIDGED=$bridged SKIPPED=$skipped PRUNED=$pruned"
