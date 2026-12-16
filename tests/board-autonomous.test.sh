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

# the same card written in different ways is one card
for r in "card 345" "Card #345" "  345 " "#345" "cartão 345"; do [[ "$(b find-external "$r" 2>/dev/null || true)" == "$one" ]] && pass "referência equivalente: '$r'" || bad "'$r' não achou o cartão"; done
[[ "$(rc_of b find-external "PR 345")" == 1 ]] && pass "PR 345 não é o card 345" || bad "PR confundido com card"
[[ "$(b claim "card 345" outro "Outro")" == "existing $one" ]] && pass "claim usa a mesma equivalência" || bad "claim duplicou o cartão"
[[ -z "$(awk '/^## /{exit} /^Externo:/{print prev} {prev=$0}' "$dir_one/CARTAO.md")" ]] && bad "campo novo entra depois de linha em branco" || pass "campo novo fica junto dos outros"

# card of a pull request
b set "$one" PR "https://example.invalid/o/r/pull/12"
[[ "$(b find-pr 12)" == "$one" && "$(b find-pr "https://example.invalid/o/r/pull/12/")" == "$one" ]] && pass "find-pr acha pelo número ou link" || bad "find-pr"
[[ "$(rc_of b find-pr 2)" == 1 && "$(rc_of b find-pr x)" == 2 ]] && pass "find-pr não casa por pedaço" || bad "find-pr 2"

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

# --- per-card lock (exclusive, owned by a token) ---
tok="$(b lock "$one")"
[[ -n "$tok" ]] && pass "lock adquire a trava e devolve o token" || bad "lock sem token"
[[ "$(rc_of b lock "$one")" == 1 ]] && pass "segunda chamada no mesmo cartão é recusada" || bad "lock duplicado aceito"
msg="$(b lock "$one" 2>&1 || true)"
grep -q "cartão em execução: $one" <<<"$msg" && pass "recusa diz qual cartão está em execução" || bad "mensagem da trava"
tok_two="$(b lock "$two")"
[[ -n "$tok_two" && "$tok_two" != "$tok" ]] && pass "trava é por cartão (outro cartão segue livre)" || bad "trava global"
b unlock "$one" "token-de-outra-execucao" 2>/dev/null
[[ "$(rc_of b lock "$one")" == 1 ]] && pass "unlock com token alheio não libera a trava" || bad "unlock liberou trava de outra execução"
b unlock "$one" "$tok"
tok="$(b lock "$one")" && pass "unlock com o token certo libera a trava" || bad "unlock não liberou"
b unlock "$one" "$tok"
[[ "$(rc_of b unlock "$one" "$tok")" == 0 ]] && pass "unlock é idempotente" || bad "unlock sem trava falhou"
[[ "$(rc_of b unlock "$one")" == 2 ]] && pass "unlock sem token é erro de uso" || bad "unlock sem token aceito"
b unlock "$two" "$tok_two"

# the holder's limit counts, not the taker's; refresh keeps a long run alive
tok="$(b lock "$one" 720)"; back() { awk -v d="$1" '{ $2 -= d; print }' "$dir_one/.lock" >"$TMP/lk" && cat "$TMP/lk" >"$dir_one/.lock"; }
back 12000; [[ "$(rc_of b lock "$one")" == 1 ]] && pass "quem chega não encurta a trava de quem está" || bad "trava de 720 min tomada aos 200"
b unlock "$one" "$tok"; tok="$(b lock "$one")"; back 10000
[[ "$(rc_of b refresh-lock "$one" "$tok")" == 0 ]] && back 5000; [[ "$(rc_of b lock "$one")" == 1 ]] && pass "refresh-lock renova o prazo" || bad "refresh-lock"
[[ "$(rc_of b refresh-lock "$one" alheio)" == 1 ]] && pass "refresh-lock com token alheio falha" || bad "refresh alheio"
b unlock "$one" "$tok"; [[ "$(rc_of b refresh-lock "$one" "$tok")" == 1 ]] && pass "refresh-lock sem trava falha" || bad "refresh sem trava"

# a lock whose owner has not written its timestamp yet is still held
: >"$dir_one/.lock"
[[ "$(rc_of b lock "$one")" == 1 ]] && pass "trava sem timestamp (recém-criada) é respeitada" || bad "trava sem timestamp foi tomada"
rm -f "$dir_one/.lock"

# abandoned lock (older than max age) is taken over, and the old owner cannot release it
old="$(b lock "$one")"
age_lock() { echo "$(cut -d' ' -f1 "$dir_one/.lock") $(( $(date +%s) - $1 ))" >"$TMP/lk" && cat "$TMP/lk" >"$dir_one/.lock"; }
age_lock $((4 * 3600))
new="$(b lock "$one")" && pass "trava abandonada é assumida" || bad "trava antiga não assumida"
grep -q 'trava abandonada assumida' "$dir_one/CARTAO.md" && pass "assumir trava vai para o log" || bad "log sem registro da trava assumida"
b unlock "$one" "$old" 2>/dev/null
[[ "$(rc_of b lock "$one")" == 1 ]] && pass "dono antigo não derruba a trava de quem assumiu" || bad "dono antigo liberou a trava nova"
age_lock 600
new="$(b lock "$one" 5)" && pass "max-age em minutos é respeitado" || bad "max-age custom ignorado"
[[ "$(rc_of b lock "$one" 5)" == 1 ]] && pass "trava recém-assumida volta a recusar" || bad "trava assumida não segura"
age_lock 600
[[ "$(rc_of b lock "$one" 08)" == 0 ]] && pass "max-age com zero à esquerda é decimal" || bad "max-age 08 quebrou"
[[ ! -e "$dir_one/.lock.takeover" ]] && pass "assumir a trava não deixa marcador para trás" || bad "marcador de takeover ficou"
rm -f "$dir_one/.lock"

# several takers of the same abandoned lock: exactly one wins
tok="$(b lock "$one")"
age_lock $((4 * 3600))
for k in 1 2 3 4; do
  ( if b lock "$one" >/dev/null 2>&1; then echo 0; else echo 1; fi >"$TMP/t$k" ) &
done
wait
[[ "$(cat "$TMP"/t[1-4] | grep -c '^0$')" == 1 ]] && pass "trava abandonada disputada: só uma execução assume" || bad "takeover disputado: $(cat "$TMP"/t[1-4] | tr '\n' ' ')"
rm -f "$dir_one/.lock" "$dir_one/.lock.takeover"

# simultaneous lock attempts: exactly one wins
for k in 1 2 3 4 5 6; do
  ( if b lock "$two" >/dev/null 2>&1; then echo 0; else echo 1; fi >"$TMP/r$k" ) &
done
wait
[[ "$(cat "$TMP"/r[1-6] | grep -c '^0$')" == 1 ]] && pass "tentativas simultâneas: só uma leva a trava" || bad "corrida na trava: $(cat "$TMP"/r[1-6] | tr '\n' ' ')"
rm -f "$dir_two/.lock"

# simultaneous `new` with the same slug never share a card
for k in 1 2 3 4; do ( b new corrida "Corrida $k" >"$TMP/n$k" ) & done
wait
[[ "$(cat "$TMP"/n[1-4] | sort -u | grep -c .)" == 4 ]] && pass "new simultâneo com o mesmo slug gera ids distintos" || bad "new simultâneo colidiu: $(cat "$TMP"/n[1-4] | tr '\n' ' ')"

# --- claim: atomic find-or-create by external reference ---
[[ "$(b claim 345 busca "Buscar tarefa")" == "existing $one" ]] && pass "claim devolve o cartão existente" || bad "claim existing: $(b claim 345 busca x)"
out="$(b claim 900 nova-tarefa "Tarefa nova")"
claimed="${out#new }"
[[ "$out" == new\ * && -f "$A/.agents/quadro/tarefas/$claimed/CARTAO.md" ]] && pass "claim cria o cartão quando não existe" || bad "claim new: $out"
grep -qx 'Externo: 900' "$A/.agents/quadro/tarefas/$claimed/CARTAO.md" && pass "claim grava a referência externa" || bad "claim sem Externo"
for k in 1 2 3 4; do ( b claim 901 paralelo "Paralelo" >"$TMP/c$k" ) & done
wait
[[ "$(cut -d' ' -f2 "$TMP"/c[1-4] | sort -u | grep -c .)" == 1 ]] && pass "claims simultâneos da mesma referência chegam ao mesmo cartão" || bad "claim duplicou o cartão: $(cat "$TMP"/c[1-4] | tr '\n' ' ')"
[[ "$(cat "$TMP"/c[1-4] | grep -c '^new ')" == 1 ]] && pass "só um dos claims simultâneos cria o cartão" || bad "mais de um claim criou cartão"
[[ ! -e "$A/.agents/quadro/.claim.lock" ]] && pass "claim libera o mutex do quadro" || bad "mutex do claim ficou preso"

# values with backslash survive set + lookup (awk -v would eat the escape)
b set "$two" Externo 'Proj\task 12'
[[ "$(b find-external 'Proj\task 12')" == "$two" ]] && pass "referência com barra invertida é reencontrada" || bad "barra invertida corrompida: $(grep '^Externo' "$dir_two/CARTAO.md")"
b log "$two" 'caminho C:\temp\novo'
grep -qF 'caminho C:\temp\novo' "$dir_two/CARTAO.md" && pass "log preserva barra invertida" || bad "log corrompeu barra invertida"
b set "$two" Externo "Pessoal/TaskNexus 3456"

# card saved with CRLF line endings is still found
sed -e 's/$/\r/' "$A/.agents/quadro/tarefas/$claimed/CARTAO.md" >"$TMP/crlf" && cat "$TMP/crlf" >"$A/.agents/quadro/tarefas/$claimed/CARTAO.md"
[[ "$(b find-external 900)" == "$claimed" ]] && pass "cartão com CRLF é encontrado pela referência" || bad "CRLF quebrou find-external"

# --- question round counter ---
b set "$one" Rodada 1
grep -qx 'Rodada: 1' "$dir_one/CARTAO.md" && pass "set Rodada grava a rodada de perguntas" || bad "campo Rodada ausente"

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
tok="$(b lock "$one")"
b share >/dev/null
shared="$A/.agents-shared"
[[ -f "$shared/.gitignore" ]] && pass "share cria .gitignore do quadro" || bad ".gitignore do quadro ausente"
echo "state" >"$shared/tarefas/$one/run/PIPELINE-STATE.md"
st="$(git -C "$A" status --porcelain --untracked-files=all)"
grep -q 'CARTAO.md' <<<"$st" && pass "cartões compartilhados ficam visíveis ao git" || bad "cartão invisível: $st"
if grep -qE '/run/|/\.lock|aprendizados-candidatos' <<<"$st"; then bad "estado de execução visível ao git: $st"; else pass "run/, .lock/ e candidatas ficam fora do git"; fi
[[ "$(b find-external 345)" == "$one" ]] && pass "find-external funciona no quadro compartilhado" || bad "find-external no modo shared"
b unlock "$one" "$tok"
# a board shared before this version has no .gitignore: the first autonomous command adds it
rm -f "$shared/.gitignore"
b run-dir "$one" >/dev/null
grep -qxF 'tarefas/*/run/' "$shared/.gitignore" && pass "quadro já compartilhado ganha o .gitignore no primeiro uso" || bad "quadro compartilhado antigo sem .gitignore"
b unshare >/dev/null

# --- one state folder per responsibility ---
[[ "$(b run-dir "$one" dev)" == "$dir_one/run/dev" && -d "$dir_one/run/dev" ]] && pass "run-dir separa o estado por responsabilidade" || bad "run-dir dev"
for r in '../x' 'a/b' ''; do [[ "$(rc_of b run-dir "$one" "$r")" == 2 ]] && pass "responsabilidade inválida recusada: '$r'" || bad "aceitou '$r'"; done
b set "$one" PR "https://example.invalid/pr/7" >/dev/null && grep -qx 'PR: https://example.invalid/pr/7' "$dir_one/CARTAO.md" && pass "cartão guarda o PR" || bad "campo PR"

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
