#!/usr/bin/env bash
# board-autonomous.test.sh — board.sh support for autonomous (unattended) runs:
# external card reference lookup, per-card run dir, per-card lock, learning
# candidates queue, and pipeline-status.sh reading state from a run dir.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BOARD="$ROOT/agentes/scripts/board.sh"
STATUS="$ROOT/agentes/scripts/pipeline-status.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

A="$TMP/a"
git -c init.defaultBranch=main init -q "$A"
git -C "$A" config user.name "Dev A"
git -C "$A" config user.email "dev-a@example.com"
git -C "$A" config commit.gpgsign false
echo x >"$A/f"
git -C "$A" add f
git -C "$A" commit -qm init
b() { bash "$BOARD" --root "$A" "$@"; }
rc_of() { set +e; "$@" >/dev/null 2>&1; local rc=$?; set -e; echo "$rc"; }

one="$(b new "busca" "Buscar tarefa")"
two="$(b new "config" "Tela de configuração")"
dir_one="$A/.agents/quadro/tarefas/$one"
dir_two="$A/.agents/quadro/tarefas/$two"

# --- external reference: set + exact lookup ---
b set "$one" Externo 345
b set "$two" Externo "Pessoal/TaskNexus 3456"
grep -qx 'Externo: 345' "$dir_one/CARTAO.md" && pass "set Externo grava o campo" || bad "campo Externo ausente"
[[ "$(b find-external 345)" == "$one" ]] && pass "find-external acha pelo valor exato" || bad "find-external 345: $(b find-external 345 || true)"
[[ "$(rc_of b find-external 34)" == 1 ]] && pass "find-external não casa por prefixo" || bad "find-external 34 deveria sair 1"
[[ "$(b find-external 34 2>/dev/null || true)" == "" ]] && pass "find-external sem resultado não imprime id" || bad "find-external 34 imprimiu algo"
[[ "$(b find-external "Pessoal/TaskNexus 3456")" == "$two" ]] && pass "find-external aceita espaço e barra" || bad "ref com espaço e barra"
[[ "$(b find-external Pessoal/TaskNexus 3456)" == "$two" ]] && pass "find-external junta os argumentos" || bad "ref em vários argumentos"

# most recently updated card wins when two share the same reference
three="$(b new "busca dois" "Buscar tarefa de novo")"
b set "$three" Externo 345
sed -e 's/^Atualizado: .*/Atualizado: 2000-01-01 00:00/' "$dir_one/CARTAO.md" >"$TMP/c" && cat "$TMP/c" >"$dir_one/CARTAO.md"
[[ "$(b find-external 345)" == "$three" ]] && pass "referência repetida: vence o cartão atualizado por último" || bad "desempate por Atualizado"
b set "$three" Externo "-"

# --- closing marker field ---
b set "$one" Fechamento feito
grep -qx 'Fechamento: feito' "$dir_one/CARTAO.md" && pass "set Fechamento grava o campo" || bad "campo Fechamento ausente"

# --- per-card run dir ---
run_one="$(b run-dir "$one")"
run_two="$(b run-dir "$two")"
[[ "$run_one" == "$dir_one/run" && -d "$run_one" ]] && pass "run-dir cria a pasta dentro do cartão" || bad "run-dir: $run_one"
[[ "$run_one" != "$run_two" ]] && pass "cada cartão tem a própria pasta de trabalho" || bad "run-dir compartilhado"
[[ "$(b run-dir "$one")" == "$run_one" ]] && pass "run-dir é idempotente" || bad "run-dir mudou na 2ª chamada"
[[ "$(rc_of b run-dir nao-existe)" == 1 ]] && pass "run-dir recusa cartão inexistente" || bad "run-dir de cartão inexistente"

# --- per-card lock ---
[[ "$(rc_of b lock "$one")" == 0 ]] && pass "lock adquire a trava" || bad "lock falhou"
[[ "$(rc_of b lock "$one")" == 1 ]] && pass "segunda chamada no mesmo cartão é recusada" || bad "lock duplicado aceito"
msg="$(b lock "$one" 2>&1 || true)"
grep -q "cartão em execução: $one" <<<"$msg" && pass "recusa diz qual cartão está em execução" || bad "mensagem da trava"
[[ "$(rc_of b lock "$two")" == 0 ]] && pass "trava é por cartão (outro cartão segue livre)" || bad "trava global"
b unlock "$one"
[[ "$(rc_of b lock "$one")" == 0 ]] && pass "unlock libera a trava" || bad "unlock não liberou"
b unlock "$one"
[[ "$(rc_of b unlock "$one")" == 0 ]] && pass "unlock é idempotente" || bad "unlock sem trava falhou"
b unlock "$two"

# abandoned lock (older than max age) is taken over
b lock "$one"
echo "$(( $(date +%s) - 4 * 3600 ))" >"$dir_one/.lock/created"
[[ "$(rc_of b lock "$one")" == 0 ]] && pass "trava abandonada é assumida" || bad "trava antiga não assumida"
grep -q 'trava abandonada assumida' "$dir_one/CARTAO.md" && pass "assumir trava vai para o log" || bad "log sem registro da trava assumida"
echo "$(( $(date +%s) - 600 ))" >"$dir_one/.lock/created"
[[ "$(rc_of b lock "$one" 5)" == 0 ]] && pass "max-age em minutos é respeitado" || bad "max-age custom ignorado"
[[ "$(rc_of b lock "$one" 5)" == 1 ]] && pass "trava recém-assumida volta a recusar" || bad "trava assumida não segura"
b unlock "$one"

# --- learning candidates queue (one file per card, no shared file) ---
[[ "$(b learnings)" == "nenhuma candidata" ]] && pass "learnings vazio" || bad "learnings: $(b learnings)"
b learn "$one" ANTECIPADOR.md "Perguntar o comportamento offline antes de planejar"
b learn "$two" TL.md "Conferir o script de lint no package.json"
[[ -f "$dir_one/aprendizados-candidatos.md" ]] && pass "learn grava dentro do cartão" || bad "arquivo de candidatas ausente"
grep -q '(persona: ANTECIPADOR.md): Perguntar o comportamento offline' "$dir_one/aprendizados-candidatos.md" && pass "candidata traz persona e regra" || bad "formato da candidata"
out="$(b learnings)"
grep -q "^$one " <<<"$out" && grep -q "^$two " <<<"$out" && pass "learnings lista as candidatas de todos os cartões com o id" || bad "learnings: $out"
[[ "$(rc_of b learn "$one" ANTECIPADOR.md)" == 2 ]] && pass "learn sem regra é erro de uso" || bad "learn sem regra aceito"

# --- shared board keeps run state out of git ---
b lock "$one"
b share >/dev/null
shared="$A/.agents-shared"
[[ -f "$shared/.gitignore" ]] && pass "share cria .gitignore do quadro" || bad ".gitignore do quadro ausente"
echo "state" >"$shared/tarefas/$one/run/PIPELINE-STATE.md"
st="$(git -C "$A" status --porcelain --untracked-files=all)"
grep -q 'CARTAO.md' <<<"$st" && pass "cartões compartilhados ficam visíveis ao git" || bad "cartão invisível: $st"
if grep -qE '/run/|/\.lock/|aprendizados-candidatos' <<<"$st"; then bad "estado de execução visível ao git: $st"; else pass "run/, .lock/ e candidatas ficam fora do git"; fi
[[ "$(b find-external 345)" == "$one" ]] && pass "find-external funciona no quadro compartilhado" || bad "find-external no modo shared"
b unlock "$one"
b unshare >/dev/null

# --- pipeline-status.sh --run-dir ---
s() { bash "$STATUS" "$@"; }
[[ "$(s --run-dir "$run_two")" == "nenhum pipeline em aberto" ]] && pass "run dir sem estado: nenhum pipeline em aberto" || bad "status sem estado: $(s --run-dir "$run_two")"

mkdir -p "$A/.agents/.pipeline-run"
cat >"$A/.agents/PIPELINE-STATE.md" <<'EOF'
# Estado do Pipeline — pipeline interativo global

Perfil ativo: F
Tier: feature

## Próxima ação concreta
Rodar o Dev
EOF
echo g >"$A/.agents/.pipeline-run/07-dev.md"

run_one="$(b run-dir "$one")"
cat >"$run_one/PIPELINE-STATE.md" <<'EOF'
# Estado do Pipeline — buscar tarefa

Perfil ativo: refinamento (1, 6)
Tier: feature

## Planejamento
- [x] 1. Analista — entendimento ok
- [ ] 6. TL — pendente

## Próxima ação concreta
Rodar o TL
EOF
echo a >"$run_one/01-analista.md"
out="$(s --run-dir "$run_one")"
grep -q 'Pipeline em aberto: buscar tarefa' <<<"$out" && pass "status lê o estado da pasta do cartão" || bad "status do run dir: $out"
grep -qF "$run_one/01-analista.md" <<<"$out" && pass "status lista as saídas com o caminho da pasta do cartão" || bad "saídas do run dir: $out"
grep -q 'PIPELINE-STATE.md$' <<<"$out" && bad "status lista o próprio arquivo de estado como saída" || pass "arquivo de estado não entra na lista de saídas"
grep -q 'pipeline interativo global\|07-dev' <<<"$out" && bad "status do cartão vazou o estado global" || pass "estado global não aparece no status do cartão"
grep -q 'Pipeline em aberto: pipeline interativo global' <<<"$(s "$A")" && pass "sem --run-dir o comportamento é o de sempre" || bad "status global mudou"
[[ "$(rc_of s --run-dir)" == 2 ]] && pass "--run-dir sem pasta é erro de uso" || bad "--run-dir sem argumento aceito"

exit $fail
