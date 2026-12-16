#!/usr/bin/env bash
# update-global.sh — fast-forwards the global install to what is published.
# The only pipeline script that uses the network. Never touches a repository
# with local changes or on another branch: that is somebody working on it.
#
# Output (KEY=value):
#   FROM= TO= CHANGED=<n> FILE=<path>...   updated (FILE only agentes/, commands/)
#   REINSTALL=yes                          the installer must run again: a command
#                                          or skill was added/removed, or a
#                                          command's frontmatter changed
#   SKIPPED=dirty | SKIPPED=branch <name>  nothing done, exit 0
#   ERROR=not-installed | not-a-git-repo | fetch | diverged   nothing done, exit 2
set -euo pipefail

HOME_DIR="${AGENTES_PIPELINE_HOME:-$(dirname "${BASH_SOURCE[0]}")/..}"
export GIT_TERMINAL_PROMPT=0
stop() { echo "$1"; exit "$2"; }
cd "$HOME_DIR" 2>/dev/null || stop "ERROR=not-installed" 2

[[ "$(git rev-parse --show-prefix 2>/dev/null || echo none)" == "" ]] || stop "ERROR=not-a-git-repo" 2
[[ -z "$(git status --porcelain)" ]] || stop "SKIPPED=dirty" 0
default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)"
default="${default#origin/}"
branch="$(git rev-parse --abbrev-ref HEAD)"
[[ "$branch" == "$default" ]] || stop "SKIPPED=branch $branch" 0

from="$(git rev-parse HEAD)"
git fetch -q origin "$default" || stop "ERROR=fetch" 2
git merge -q --ff-only FETCH_HEAD >/dev/null || stop "ERROR=diverged" 2
to="$(git rev-parse HEAD)"

frontmatter() { git show "$1:$2" 2>/dev/null | tr -d '\r' | awk 'NR > 1 && $0 == "---" { exit } { print }'; }
echo "FROM=$(git rev-parse --short "$from")"
echo "TO=$(git rev-parse --short "$to")"
files="$(git diff --name-only "$from" "$to" -- agentes commands)"
echo "CHANGED=$(printf '%s' "$files" | grep -c . || true)"
[[ -z "$files" ]] || sed 's/^/FILE=/' <<<"$files"

reinstall="$(git diff --name-only --no-renames --diff-filter=AD "$from" "$to" -- \
  'commands/*.md' '*/skills/*/SKILL.md' 'skills/*/SKILL.md' codex/AGENTS-block.md)"
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  if [[ "$(frontmatter "$from" "$f")" != "$(frontmatter "$to" "$f")" ]]; then reinstall="$f"; fi
done < <(git diff --name-only --diff-filter=M "$from" "$to" -- 'commands/*.md')
git diff --quiet "$from" "$to" -- codex/AGENTS-block.md || reinstall="codex/AGENTS-block.md"
[[ -z "$reinstall" ]] || echo "REINSTALL=yes"
