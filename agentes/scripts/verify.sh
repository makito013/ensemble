#!/usr/bin/env bash
# verify.sh — runs the verification commands and decides by exit code, so no
# model judges whether the tests passed.
#
# Usage: verify.sh [--dir <code>] --out <folder> [--baseline <folder>] <commands-file>
#   <commands-file>  one shell command per line; blank lines and # ignored
#   --dir            where the commands run (default: current directory)
#   --out            gets <n>.log, results.txt and verificacao.txt (the report
#                    for the reviewers); results of a previous run are replaced.
#                    The report starts with VERIFY=incomplete until the end, so
#                    an interrupted run never looks green
#   --baseline       --out folder of a run made before the change: a command
#                    that already failed there is KNOWN_FAIL, not FAIL; one that
#                    could not run (time out, command not found) is always FAIL
# VERIFY_TIMEOUT: seconds per command (default 1800, where `timeout` exists).
#
# Prints PASS|FAIL|KNOWN_FAIL <n> <command>, then VERIFY=pass|fail|known|none.
# KNOWN_FAIL still needs a look: compare the two logs, the command may fail now
# for a new reason as well.
#
# Exit codes: 0 all passed; 1 new failure; 2 usage; 3 no commands; 4 only
# commands that already failed in the baseline.
set -euo pipefail

usage() { sed -n '2,/^# Exit codes/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
DIR="." OUT="" BASELINE="" FILE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir) DIR="${2:-}"; shift 2 || usage ;;
    --out) OUT="${2:-}"; shift 2 || usage ;;
    --baseline) BASELINE="${2:-}"; shift 2 || usage ;;
    -*) usage ;;
    *) [[ -z "$FILE" ]] || usage; FILE="$1"; shift ;;
  esac
done
[[ -n "$OUT" && -d "$DIR" && -f "$FILE" ]] || usage
[[ -z "$BASELINE" || -f "$BASELINE/results.txt" ]] || { echo "verify: no results in $BASELINE" >&2; exit 2; }
mkdir -p "$OUT"
for log in "$OUT"/*.log; do
  if [[ "$(basename "$log")" =~ ^[0-9]+\.log$ ]]; then rm -f "$log"; fi
done
OUT="$(cd "$OUT" && pwd -P)"
: >"$OUT/results.txt"
BODY="$(mktemp)"
trap 'rm -f "$BODY"' EXIT
report() { { printf 'VERIFY=%s\n\n' "$1"; cat "$BODY"; } >"$OUT/verificacao.txt"; }
finish() { report "$1"; echo "VERIFY=$1"; exit "$2"; }
report incomplete

LIMIT="${VERIFY_TIMEOUT:-1800}"
guard=()
if command -v timeout >/dev/null 2>&1; then guard=(timeout -k 5 "$LIMIT"); fi

failed_before() {
  case "$1" in 124 | 126 | 127 | 137) return 1 ;; esac
  [[ -n "$BASELINE" ]] || return 1
  # ENVIRON, not -v: awk would interpret backslashes in the command.
  VERIFY_COMMAND="$2" awk -F'\t' '{ cmd = substr($0, length($1) + 2) } cmd == ENVIRON["VERIFY_COMMAND"] && $1 != 0 { f = 1 } END { exit !f }' "$BASELINE/results.txt"
}

n=0 new=0 known=0
while IFS= read -r line <&3 || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
  n=$((n + 1)) rc=0
  (cd "$DIR" && ${guard[@]+"${guard[@]}"} bash -o pipefail -c "$line") >"$OUT/$n.log" 2>&1 </dev/null || rc=$?
  if [[ $rc -eq 124 && ${#guard[@]} -gt 0 ]]; then echo "verify: tempo esgotado (${LIMIT}s)" >>"$OUT/$n.log"; fi
  printf '%s\t%s\n' "$rc" "$line" >>"$OUT/results.txt"
  if [[ $rc -eq 0 ]]; then verdict=PASS
  elif failed_before "$rc" "$line"; then
    verdict=KNOWN_FAIL known=$((known + 1))
  else verdict=FAIL new=$((new + 1)); fi
  echo "$verdict $n $line"
  if [[ $rc -eq 124 ]]; then echo "  tempo esgotado"; fi
  { printf '$ %s\n' "$line"
    tail -n 60 "$OUT/$n.log"
    printf 'exit %s %s (saída completa: %s.log)\n\n' "$rc" "$verdict" "$n"; } >>"$BODY"
  report incomplete
done 3<"$FILE"

if [[ $n -eq 0 ]]; then finish none 3; fi
if [[ $new -gt 0 ]]; then finish fail 1; fi
if [[ $known -gt 0 ]]; then finish known 4; fi
finish pass 0
