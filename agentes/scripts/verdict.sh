#!/usr/bin/env bash
# verdict.sh — reads the verdict of a QA, Revisor, Segurança or QA-Navegador
# report: the first non-blank line after its only "### Veredito" heading
# (fenced code is skipped). The emoji and the word must agree. Anything unclear
# is INVALIDO, never a pass.
#
# Usage: verdict.sh <report.md>
# Prints VERDICT=APROVADO|RESSALVAS|REPROVADO|NAO_TESTADO|INVALIDO
#
# Exit codes: 0 APROVADO or RESSALVAS; 1 any other verdict; 2 no report.
set -euo pipefail
[[ $# -eq 1 && -s "$1" ]] || { echo "usage: verdict.sh <report.md>" >&2; exit 2; }

line="$(tr -d '\r' <"$1" | awk '
  /^[ \t]*```/ { fence = !fence; next }
  fence { next }
  /^#+ +Veredito( Final)?[ \t]*$/ { n++; want = 1; next }
  want && NF { text = $0; want = 0 }
  END { if (n == 1) print text }')"

count() { awk -v s="$line" -v t="$1" 'BEGIN { n = 0; while ((i = index(s, t)) > 0) { n++; s = substr(s, i + length(t)) } print n }'; }
ok=$(($(count ✅) + $(count 🟢))) warn=$(($(count ⚠) + $(count 🟡)))
no=$(($(count ❌) + $(count 🔴))) untested=$(count ❔)
says() { grep -qE "$1" <<<"$line"; }
verdict=INVALIDO
if [[ $((ok + warn + no + untested)) -eq 1 ]]; then
  if [[ $ok -eq 1 ]]; then
    if says 'APROVADO|LIBERADO' && ! says 'NÃO|NAO|RESSALVA|RECOMENDA|REPROVADO|BLOQUEADO'; then verdict=APROVADO; fi
  elif [[ $warn -eq 1 ]]; then
    if says 'RESSALVA|RECOMENDA' && ! says 'REPROVADO|BLOQUEADO'; then verdict=RESSALVAS; fi
  elif [[ $no -eq 1 ]]; then
    if says 'REPROVADO|BLOQUEADO'; then verdict=REPROVADO; fi
  elif says 'TESTADO'; then verdict=NAO_TESTADO; fi
fi
echo "VERDICT=$verdict"
case "$verdict" in APROVADO | RESSALVAS) exit 0 ;; *) exit 1 ;; esac
