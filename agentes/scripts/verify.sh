#!/usr/bin/env bash
# verify.sh — runs the verification commands and decides by exit code, so no
# model judges whether the tests passed.
#
# Usage: verify.sh [--dir <code>] --out <folder> [--baseline <folder>] <commands-file>
#   <commands-file>  one shell command per line; blank lines and # ignored
#   --dir            where the commands run (default: current directory)
#   --out            gets <n>.log, results.txt and verificacao.txt (the report
#                    for the reviewers); results of a previous run are replaced
#   --baseline       --out folder of a run made before the change: a command
#                    that already failed there is KNOWN_FAIL, not FAIL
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
rm -f "$OUT"/*.log "$OUT/results.txt" "$OUT/verificacao.txt"
OUT="$(cd "$OUT" && pwd -P)"
: >"$OUT/results.txt"
: >"$OUT/verificacao.txt"

LIMIT="${VERIFY_TIMEOUT:-1800}"
guard=()
if command -v timeout >/dev/null 2>&1; then guard=(timeout -k 5 "$LIMIT"); fi

n=0 new=0 known=0
while IFS= read -r line <&3 || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
  n=$((n + 1)) rc=0
  (cd "$DIR" && ${guard[@]+"${guard[@]}"} bash -c "$line") >"$OUT/$n.log" 2>&1 </dev/null || rc=$?
  if [[ $rc -eq 124 && ${#guard[@]} -gt 0 ]]; then echo "verify: tempo esgotado (${LIMIT}s)" >>"$OUT/$n.log"; fi
  printf '%s\t%s\n' "$rc" "$line" >>"$OUT/results.txt"
  if [[ $rc -eq 0 ]]; then verdict=PASS
  elif [[ -n "$BASELINE" ]] && awk -F'\t' -v c="$line" '{ cmd = substr($0, length($1) + 2) } cmd == c && $1 != 0 { f = 1 } END { exit !f }' "$BASELINE/results.txt"; then
    verdict=KNOWN_FAIL known=$((known + 1))
  else verdict=FAIL new=$((new + 1)); fi
  echo "$verdict $n $line"
  if [[ $rc -eq 124 ]]; then echo "  tempo esgotado"; fi
  { printf '$ %s\n' "$line"
    tail -n 60 "$OUT/$n.log"
    printf 'exit %s %s (saída completa: %s.log)\n\n' "$rc" "$verdict" "$n"; } >>"$OUT/verificacao.txt"
done 3<"$FILE"

if [[ $n -eq 0 ]]; then echo "VERIFY=none"; exit 3; fi
if [[ $new -gt 0 ]]; then echo "VERIFY=fail"; exit 1; fi
if [[ $known -gt 0 ]]; then echo "VERIFY=known"; exit 4; fi
echo "VERIFY=pass"
