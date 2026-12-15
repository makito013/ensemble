#!/usr/bin/env bash
# global-paths.test.sh — templates address pipeline files by the fixed global
# path (~/agentes-pipeline/...) and only project data through ./.agents/.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RW="$ROOT/scripts/rewrite-pipeline-paths.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[[ -f "$RW" ]] || { bad "scripts/rewrite-pipeline-paths.sh não existe"; exit 1; }

# --- mapping ---
cat >"$TMP/in.md" <<'DOC'
leia `.agents/DEV.md` e `./.agents/TL.md`
rode bash .agents/scripts/board.sh list
veja .claude/commands/orquestrador.md
dado: .agents/CONTEXTO.md .agents/TEAM.md .agents/PIPELINE-STATE.md .agents/DESIGN-STATE.md
dado: .agents/.pipeline-run/00-demanda.md .agents/quadro/tarefas/ .agents/ajustes/DEV.md
outro: .claude/commands/meu-comando.md $PROJ/.agents/DEV.md
DOC
cat >"$TMP/want.md" <<'DOC'
leia `~/agentes-pipeline/agentes/DEV.md` e `~/agentes-pipeline/agentes/TL.md`
rode bash ~/agentes-pipeline/agentes/scripts/board.sh list
veja ~/agentes-pipeline/commands/orquestrador.md
dado: .agents/CONTEXTO.md .agents/TEAM.md .agents/PIPELINE-STATE.md .agents/DESIGN-STATE.md
dado: .agents/.pipeline-run/00-demanda.md .agents/quadro/tarefas/ .agents/ajustes/DEV.md
outro: .claude/commands/meu-comando.md $PROJ/.agents/DEV.md
DOC
if bash "$RW" --check "$TMP/in.md" >"$TMP/check.out"; then bad "--check aceitou caminho antigo"; else pass "--check acusa caminho antigo"; fi
grep -q 'in.md:1' "$TMP/check.out" && pass "--check lista arquivo:linha" || bad "--check não lista arquivo:linha"
sed 's/$/\r/' "$TMP/in.md" >"$TMP/crlf.md"
sed 's/$/\r/' "$TMP/want.md" >"$TMP/want-crlf.md"
bash "$RW" "$TMP/in.md" "$TMP/crlf.md"
cmp -s "$TMP/in.md" "$TMP/want.md" && pass "reescreve arquivo do pipeline e preserva dado do projeto" || { bad "mapeamento"; diff "$TMP/in.md" "$TMP/want.md" || true; }
cmp -s "$TMP/crlf.md" "$TMP/want-crlf.md" && pass "CRLF continua CRLF" || bad "fim de linha alterado"
bash "$RW" "$TMP/in.md"
cmp -s "$TMP/in.md" "$TMP/want.md" && pass "idempotente" || bad "segunda passada mudou o arquivo"
bash "$RW" --check "$TMP/in.md" >/dev/null && pass "--check aceita o resultado" || bad "--check recusa o resultado"

# --- every template follows the convention ---
cd "$ROOT"
if out="$(bash "$RW" --check agentes commands .claude/commands gemini/skills codex/skills cursor/skills skills)"; then
  pass "nenhum template aponta arquivo do pipeline por .agents/"
else
  bad "caminho antigo em template:"; printf '%s\n' "$out" | head -20
fi

if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
