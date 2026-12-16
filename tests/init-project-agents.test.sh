#!/usr/bin/env bash
# init-project-agents.test.sh — /init-project only migrates old installs, always
# through the deterministic script and after a dry run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$ROOT/claude/skills/init-project/SKILL.md"
fail=0
check() { if grep -qF -- "$1" "$FILE"; then echo "PASS: $2"; else echo "FAIL: SKILL.md não contém '$1' ($2)"; fail=1; fi; }
forbidden() { if grep -qF -- "$1" "$FILE"; then echo "FAIL: SKILL.md contém '$1' ($2)"; fail=1; else echo "PASS: $2"; fi; }

check 'migrate-project.sh . --dry-run' "simula antes de migrar"
check 'NOTHING_TO_MIGRATE' "projeto novo não precisa de instalação"
check '--remove-tracked' "arquivo versionado só sai com autorização"
check 'Dado do projeto nunca é tocado' "dados do projeto são preservados"
for d in CONTEXTO.md TEAM.md PIPELINE-STATE.md .pipeline-history/ design-system/ planos/ quadro/; do
  check "$d" "lista $d como dado do projeto"
done
check './.agents-backups/' "diz onde fica o backup"
for o in ADJUST_TRACKED KEEP_NEWER LEFTOVER TO_ADJUST KEEP_LOCAL KEEP_SKILL REMOVE_CUSTOMIZED STALE_BLOCK BLOCKED; do
  check "$o" "explica $o"
  grep -q "$o" "$ROOT/scripts/migrate-project.sh" && echo "PASS: script emite $o" || { echo "FAIL: script não emite $o"; fail=1; }
done
forbidden 'init-manifest-diff' "não cita mais o instalador por projeto"
exit $fail
