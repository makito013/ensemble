#!/usr/bin/env bash
# card-worktree.sh — one isolated working copy of the code per card, so several
# cards can be developed at once and the owner's folder is never touched.
# Run from the project root; the board and the run state stay there.
#
# Usage:
#   card-worktree.sh create <id> [--branch <name>]
#       default branch: feat/<id>, cut from the published default branch. An
#       existing branch (local or on origin) is checked out as it is. Calling
#       again returns the same copy. Prints:
#         STATE=new|existing  WORKTREE=<absolute path>  BRANCH=  BASE_BRANCH=
#         BASE=<commit the branch started from>  FETCH=ok|failed|no-remote
#   card-worktree.sh list              one line per copy: <id> <branch> <path>
#   card-worktree.sh remove <id> [--merged]
#       refuses uncommitted changes and unpushed commits; --merged (the PR was
#       merged, maybe squashed) skips only the second check. Keeps the branch.
#
# Ignored files (.env...) are copied only when the project lists them in
# .worktreeinclude (one git pathspec per line).
#
# Exit codes: 0 ok; 1 refused or failed; 2 usage.
set -euo pipefail

usage() { sed -n '2,/^# Exit codes/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "card-worktree: $2" >&2; exit "$1"; }
native_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
DIR=".agents/.worktrees"
ACTION="${1:-}"; [[ -n "$ACTION" ]] || usage; shift
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die 1 "not a git repository"
export GIT_TERMINAL_PROMPT=0

valid_id() { [[ "${1:-}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$1" != *..* ]] || die 2 "invalid id: ${1:-}"; }
has_ref() { git rev-parse --verify --quiet "$1" >/dev/null; }

default_branch() {
  local b
  b="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$b" ]]; then echo "${b#origin/}"; return 0; fi
  for b in main master; do
    if has_ref "refs/remotes/origin/$b" || has_ref "refs/heads/$b"; then echo "$b"; return 0; fi
  done
  die 1 "cannot tell the default branch"
}

copy_included() {
  local pattern file
  [[ -f .worktreeinclude ]] || return 0
  while IFS= read -r pattern || [[ -n "$pattern" ]]; do
    pattern="${pattern%$'\r'}"
    case "$pattern" in '' | '#'*) continue ;; esac
    # Only untracked + ignored files: versioned ones come from the branch.
    git ls-files -z --others --ignored --exclude-standard -- "$pattern" | while IFS= read -r -d '' file; do
      case "$file" in .agents/*) continue ;; esac
      mkdir -p "$1/$(dirname "$file")"
      cp -p "$file" "$1/$file"
    done
  done <.worktreeinclude
}

cmd_create() {
  local id="${1:-}" branch="" base path start state=new fetch=no-remote
  valid_id "$id"; shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --branch) branch="${2:-}"; [[ -n "$branch" ]] || usage; shift 2 ;;
      *) usage ;;
    esac
  done
  if git remote get-url origin >/dev/null 2>&1; then
    if git fetch --quiet origin 2>/dev/null; then fetch=ok; else fetch=failed; fi
  fi
  base="$(default_branch)"
  path="$DIR/$id"
  if [[ -e "$path/.git" ]]; then
    state=existing
    branch="$(git -C "$path" rev-parse --abbrev-ref HEAD)"
  else
    branch="${branch:-feat/$id}"
    case "$branch" in "$base" | main | master) die 2 "never work on the main branch: $branch" ;; esac
    git check-ref-format --branch "$branch" >/dev/null 2>&1 || die 2 "invalid branch name: $branch"
    git worktree prune
    mkdir -p "$DIR"
    bash "$HERE/agent-local.sh" ensure-ignored .agents
    start="$base"
    if has_ref "refs/remotes/origin/$base"; then start="origin/$base"; fi
    if has_ref "refs/heads/$branch"; then
      git worktree add -q "$path" "$branch" >&2 || die 1 "cannot check out $branch (in use by another copy?)"
    elif has_ref "refs/remotes/origin/$branch"; then
      git worktree add -q --track -b "$branch" "$path" "origin/$branch" >&2 || die 1 "cannot check out $branch"
    else
      git worktree add -q --no-track -b "$branch" "$path" "$start" >&2 || die 1 "cannot create $branch"
    fi
    copy_included "$path"
  fi
  start="$base"
  if has_ref "refs/remotes/origin/$base"; then start="origin/$base"; fi
  echo "STATE=$state"
  echo "WORKTREE=$(native_path "$(cd "$path" && pwd -P)")"
  echo "BRANCH=$branch"
  echo "BASE_BRANCH=$base"
  echo "BASE=$(git merge-base "$start" "$branch")"
  echo "FETCH=$fetch"
}

cmd_list() {
  local w
  for w in "$DIR"/*/; do
    [[ -e "$w/.git" ]] || continue
    w="${w%/}"
    echo "$(basename "$w") $(git -C "$w" rev-parse --abbrev-ref HEAD) $(native_path "$(cd "$w" && pwd -P)")"
  done
}

cmd_remove() {
  local id="${1:-}" merged="${2:-}" path
  valid_id "$id"
  [[ -z "$merged" || "$merged" == --merged ]] || usage
  path="$DIR/$id"
  [[ -e "$path/.git" ]] || die 1 "no working copy for $id"
  [[ -z "$(git -C "$path" status --porcelain)" ]] || die 1 "uncommitted changes in $path"
  if [[ -z "$merged" && -n "$(git -C "$path" log --oneline -1 HEAD --not --remotes)" ]]; then
    die 1 "commits not pushed in $path"
  fi
  # --force only because of ignored files (node_modules, .env); the checks
  # above already proved there is no work to lose.
  git worktree remove --force "$path"
  echo "REMOVED=$id"
}

case "$ACTION" in
  create) cmd_create "$@" ;;
  list) cmd_list ;;
  remove) cmd_remove "$@" ;;
  *) usage ;;
esac
