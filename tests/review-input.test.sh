#!/usr/bin/env bash
# review-input.test.sh — the review snapshot must work in projects where
# .agents/ is ignored (every project, since the global layout) and never
# include pipeline data in the diff.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global core.autocrlf false

# $1 = case name; $2 = exclude, gitignore, none or tracked
run_case() {
  local p="$TMP/$2"
  mkdir -p "$p/.agents"; cd "$p"; git init -q
  echo um >a.txt
  [[ "$2" == gitignore ]] && echo '.agents/' >.gitignore
  if [[ "$2" == tracked ]]; then echo v1 >.agents/CONTEXTO.md; fi
  git add -A; git commit -qm i
  if [[ "$2" == exclude || "$2" == tracked ]]; then mkdir -p .git/info; echo '.agents/' >>.git/info/exclude; fi
  echo dois >>a.txt; echo novo >b.txt; echo v2 >.agents/CONTEXTO.md
  if bash "$ROOT/agentes/scripts/review-input.sh" .agents/out HEAD >"$TMP/o" 2>"$TMP/e"; then pass "$1: funciona"; else bad "$1: falhou: $(head -2 "$TMP/e")"; return; fi
  grep -q '^+dois' .agents/out/diff.patch && grep -q '^+novo' .agents/out/diff.patch && pass "$1: diff tem o código" || bad "$1: diff sem o código"
  grep -q 'CONTEXTO' .agents/out/diff.patch && bad "$1: .agents/ entrou no diff" || pass "$1: .agents/ fica fora"
}
run_case "ignorada em .git/info/exclude" exclude
run_case "ignorada no .gitignore" gitignore
run_case "não ignorada" none
run_case "versionada e ignorada" tracked
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
