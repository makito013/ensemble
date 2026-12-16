#!/usr/bin/env bash
# card-worktree.sh — one isolated working copy of the code per card, so several
# cards can be developed at once and the owner's folder is never touched.
# Run from the project root; the board and the run state stay there.
#
# Usage:
#   card-worktree.sh create <id> [--branch <name> | --existing <name> | --detached]
#       default branch: feat/<id>, cut from the published default branch.
#       --branch: create it, or check it out as it is if it exists.
#       --existing: the branch of a pull request. The copy has exactly what is
#       published: an old local branch is fast-forwarded; refused when the
#       branch is not on origin, origin cannot be read, or the local branch has
#       commits that were never pushed.
#       --detached: a copy only to read the published default branch, with no
#       branch of its own; calling again brings it up to date.
#       Calling again returns the same copy; refused if it is on another branch.
#       Prints:
#         STATE=new|existing  WORKTREE=<absolute path>  BRANCH=  BASE_BRANCH=
#         BASE=<commit the branch started from>  HEAD=<current commit>
#         FETCH=ok|failed|no-remote
#   card-worktree.sh push <id>         pushes the branch of the copy to the same
#       name on origin, whatever its upstream is; never the default branch
#   card-worktree.sh list              one line per copy: <id> <branch> <path>
#   card-worktree.sh remove <id> [--merged <commit>] [--holding <lock token>]
#       refuses a card that is running, uncommitted changes and unpushed
#       commits. --merged: head commit of the merged pull request; replaces the
#       last check by "nothing was committed after it". --holding: the caller
#       is the run that holds the card lock. A read-only copy has no work to
#       lose and is removed as it is. Keeps the branch.
#
# Ignored files (.env...) are copied only when the project lists them in
# .worktreeinclude (one git pathspec per line) and the branch ignores them too.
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

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# What origin says now; the local records only when it does not answer.
default_branch() {
  local b
  b="$(git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's|^ref: refs/heads/\(.*\)[[:space:]]HEAD$|\1|p' || true)"
  if [[ -n "$b" ]]; then echo "$b"; return 0; fi
  b="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$b" ]]; then echo "${b#origin/}"; return 0; fi
  for b in main master; do
    if has_ref "refs/remotes/origin/$b" || has_ref "refs/heads/$b"; then echo "$b"; return 0; fi
  done
  die 1 "cannot tell the default branch"
}

# Case-insensitive: on Windows and macOS "Main" and "main" are the same ref.
refuse_main() {
  case "$(lower "$1")" in "$(lower "$2")" | main | master) die 2 "never work on the main branch: $1" ;; esac
}

# Copies <project>/<file> to the same place in the copy. A file the card branch
# does not ignore could be committed by mistake: refused.
copy_included() {
  local pattern file prefix target
  [[ -f .worktreeinclude ]] || return 0
  prefix="$(git rev-parse --show-prefix)"
  while IFS= read -r pattern || [[ -n "$pattern" ]]; do
    pattern="${pattern%$'\r'}"
    case "$pattern" in '' | '#'*) continue ;; esac
    # Only untracked + ignored files: versioned ones come from the branch.
    while IFS= read -r -d '' file; do
      case "$file" in .agents/*) continue ;; esac
      target="$prefix$file"
      if ! git -C "$1" check-ignore -q -- "$target"; then
        echo "card-worktree: $target is not ignored by the card branch; commit the .gitignore rule first" >&2
        return 1
      fi
      mkdir -p "$1/$(dirname "$target")" && cp -p "$file" "$1/$target" || return 1
    done < <(git ls-files -z --others --ignored --exclude-standard -- "$pattern")
  done <.worktreeinclude
}

# A copy deleted by hand stays registered and blocks its branch. Only ours: a
# plain `git worktree prune` would drop an owner's worktree on an absent drive.
forget_lost_copies() {
  local w
  git worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r w; do
    case "$w" in */"$DIR"/*) [[ -e "$w" ]] || git worktree remove --force "$w" ;; esac
  done
}

cmd_create() {
  local id="${1:-}" branch="" existing=no detached=no base path start current state=new fetch=no-remote
  valid_id "$id"; shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --branch | --existing)
        [[ -n "${2:-}" && -z "$branch" ]] || usage
        if [[ "$1" == --existing ]]; then existing=yes; fi
        branch="$2"; shift 2 ;;
      --detached) detached=yes; shift ;;
      *) usage ;;
    esac
  done
  [[ $detached == no || -z "$branch" ]] || usage
  if git remote get-url origin >/dev/null 2>&1; then
    if git fetch --quiet origin 2>/dev/null; then fetch=ok; else fetch=failed; fi
  fi
  base="$(default_branch)"
  path="$DIR/$id"
  start="$base"
  if has_ref "refs/remotes/origin/$base"; then start="origin/$base"; fi
  if [[ -e "$path/.git" ]]; then
    state=existing
    current="$(git -C "$path" rev-parse --abbrev-ref HEAD)"
    if [[ "$current" == HEAD ]]; then
      [[ -z "$branch" ]] || die 1 "the copy of $id is read-only, not on $branch"
      detached=yes
    elif [[ $detached == yes ]]; then
      die 1 "the copy of $id is on $current, not read-only"
    fi
    [[ -z "$branch" || "$branch" == "$current" ]] || die 1 "the copy of $id is on $current, not on $branch"
    branch="$current"
  fi
  if [[ $detached == yes ]]; then
    if [[ $state == new ]]; then
      forget_lost_copies
      mkdir -p "$DIR"
      bash "$HERE/agent-local.sh" ensure-ignored "$DIR"
      git worktree add -q --detach "$path" "$start" >&2 || die 1 "cannot create the read-only copy"
      : >"$(git -C "$path" rev-parse --absolute-git-dir)/card-readonly"
    else
      git -C "$path" checkout -q --detach "$start" >&2 || die 1 "cannot update $path"
    fi
    start="$(git -C "$path" rev-parse HEAD)"
    printf '%s\n' "STATE=$state" "WORKTREE=$(native_path "$(cd "$path" && pwd -P)")" "BRANCH=" \
      "BASE_BRANCH=$base" "BASE=$start" "HEAD=$start" "FETCH=$fetch"
    return 0
  fi
  branch="${branch:-feat/$id}"
  refuse_main "$branch" "$base"
  git check-ref-format --branch "$branch" >/dev/null 2>&1 || die 2 "invalid branch name: $branch"
  if [[ $existing == yes ]]; then
    [[ $fetch == ok ]] || die 1 "cannot read origin, so $branch may be out of date"
    # ls-remote: a deleted branch may still have a local tracking ref.
    git ls-remote --exit-code --heads origin "refs/heads/$branch" >/dev/null 2>&1 || die 1 "branch not on origin: $branch"
    if has_ref "refs/heads/$branch" && ! git merge-base --is-ancestor "refs/heads/$branch" "refs/remotes/origin/$branch"; then
      die 1 "local branch $branch has commits that are not on origin"
    fi
  fi
  if [[ $state == new ]]; then
    forget_lost_copies
    mkdir -p "$DIR"
    bash "$HERE/agent-local.sh" ensure-ignored "$DIR"
    if has_ref "refs/heads/$branch"; then
      git worktree add -q "$path" "$branch" >&2 || die 1 "cannot check out $branch (in use by another copy?)"
    elif has_ref "refs/remotes/origin/$branch"; then
      git worktree add -q --track -b "$branch" "$path" "origin/$branch" >&2 || die 1 "cannot check out $branch"
    else
      git worktree add -q --no-track -b "$branch" "$path" "$start" >&2 || die 1 "cannot create $branch"
    fi
    if ! copy_included "$path"; then
      git worktree remove --force "$path"
      die 1 "cannot copy the files listed in .worktreeinclude"
    fi
  fi
  if [[ $existing == yes ]]; then
    git -C "$path" merge -q --ff-only "refs/remotes/origin/$branch" >&2 || die 1 "cannot update $branch in $path"
  fi
  echo "STATE=$state"
  echo "WORKTREE=$(native_path "$(cd "$path" && pwd -P)")"
  echo "BRANCH=$branch"
  echo "BASE_BRANCH=$base"
  echo "BASE=$(git merge-base "$start" "$branch")"
  echo "HEAD=$(git rev-parse "refs/heads/$branch")"
  echo "FETCH=$fetch"
}

cmd_push() {
  local path="$DIR/${1:-}" branch base
  [[ $# -eq 1 ]] || usage
  valid_id "$1"
  [[ -e "$path/.git" ]] || die 1 "no working copy for $1"
  branch="$(git -C "$path" symbolic-ref --quiet --short HEAD)" || die 1 "the copy of $1 is not on a branch"
  base="$(default_branch)"
  refuse_main "$branch" "$base"
  git -C "$path" push origin "HEAD:refs/heads/$branch" >&2 || die 1 "push refused"
  echo "PUSHED=$branch"
  echo "HEAD=$(git -C "$path" rev-parse HEAD)"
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
  local id="${1:-}" merged="" holding="" path token=""
  valid_id "$id"; shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --merged) [[ "${2:-}" =~ ^[0-9a-f]{7,64}$ ]] || usage; merged="$2"; shift 2 ;;
      --holding) [[ -n "${2:-}" ]] || usage; holding="$2"; shift 2 ;;
      *) usage ;;
    esac
  done
  path="$DIR/$id"
  [[ -e "$path/.git" ]] || die 1 "no working copy for $id"
  if bash "$HERE/board.sh" show "$id" >/dev/null 2>&1; then
    if [[ -n "$holding" ]]; then
      bash "$HERE/board.sh" refresh-lock "$id" "$holding" 2>/dev/null || die 1 "the lock of $id is not held by this run"
    else
      token="$(bash "$HERE/board.sh" lock "$id" 2>/dev/null)" || die 1 "card is running: $id"
      # shellcheck disable=SC2064
      trap "bash '$HERE/board.sh' unlock '$id' '$token'" EXIT
    fi
  fi
  if [[ ! -e "$(git -C "$path" rev-parse --absolute-git-dir)/card-readonly" ]]; then
    [[ -z "$(git -C "$path" status --porcelain --untracked-files=all)" ]] || die 1 "uncommitted changes in $path"
    if [[ -n "$merged" ]]; then
      git -C "$path" merge-base --is-ancestor HEAD "$merged" 2>/dev/null || die 1 "commits after the merged one in $path"
    elif [[ -n "$(git -C "$path" log --oneline -1 HEAD --not --remotes)" ]]; then
      die 1 "commits not pushed in $path"
    fi
  fi
  # --force because of ignored files (node_modules, .env) and of whatever was
  # left in a read-only copy; the checks above proved there is no work to lose.
  git worktree remove --force "$path"
  echo "REMOVED=$id"
}

case "$ACTION" in
  create) cmd_create "$@" ;;
  push) cmd_push "$@" ;;
  list) cmd_list ;;
  remove) cmd_remove "$@" ;;
  *) usage ;;
esac
