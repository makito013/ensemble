#!/usr/bin/env bash
# conselho-autonomo.test.sh — the two commands of the ideas council: limits and
# coherence between flow, personas and script.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
A="$ROOT/agentes" F="$ROOT/agentes/CONSELHO-FLOW.md" S="$ROOT/agentes/scripts/council.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
# Line breaks of the prose do not matter.
check() { if tr -d '\r' <"$1" | tr '\n' ' ' | tr -s ' ' | grep -qF -- "$2"; then pass "$3"; else bad "$3 (${1#"$ROOT"/} sem '$2')"; fi; }
for p in CONSELHO-FLOW CONSELHEIRO MEDIADOR; do [[ -f "$A/$p.md" ]] || { bad "$p.md não existe"; exit 1; }; done
for k in ideias lapidar; do
  n="orquestrador-$k"
  grep -qxF "## /$n" "$F" && pass "fluxo tem a seção /$n" || bad "fluxo sem /$n"
  cmp -s "$ROOT/commands/$n.md" "$ROOT/.claude/commands/$n.md" && pass "$n: espelho idêntico" || bad "$n: espelho"
  for f in "$ROOT/commands/$n.md" "$ROOT/gemini/skills/$n/SKILL.md"; do
    check "$f" "agentes/CONSELHO-FLOW.md" "$n: lê o fluxo"
    check "$f" "agentes/AUTONOMO.md" "$n: lê o contrato"
    check "$f" "board.sh run-dir <id> $k" "$n: estado próprio"
    check "$f" 'última linha' "$n: termina com o status"
    check "$f" 'Nada é desenvolvido nem alterado' "$n: não desenvolve"
    for s in CONCLUIDO AGUARDANDO_RESPOSTA ENTRADA_INSUFICIENTE PRECISA_DE_HUMANO FALHOU; do check "$f" "STATUS=$s" "$n: cita STATUS=$s"; done
  done
  check "$ROOT/gemini/skills/$n/SKILL.md" "prefixo explícito \"$n:\"" "$n: gatilho explícito no gemini"
  for d in README.md AGENTS.md codex/AGENTS-block.md gemini/README.md agentes/AUTONOMO.md; do check "$ROOT/$d" "$n" "$d lista $n"; done
  for e in codex cursor; do [[ -f "$ROOT/$e/skills/$n/SKILL.md" ]] && pass "$n: dispatcher $e" || bad "$n: dispatcher $e ausente"; done
done
check "$A/PIPELINE.md" 'agentes/CONSELHO-FLOW.md' "PIPELINE.md lista o fluxo sob demanda"
check "$A/MODELOS.md" 'Conselheiro' "modelo do Conselheiro"; check "$A/MODELOS.md" 'Mediador do conselho' "modelo do Mediador"

check "$F" 'não traz opinião, voto ou resumo de outra' "vozes às cegas"
check "$F" 'Não reordene, não troque a vencedora, não suavize' "quem decide a ordem é o script"
check "$F" 'Card novo só se a instrução mandar' "card só por ordem"
check "$F" 'não vira card' "ideia sem evidência não vira card"
check "$F" 'nunca na pasta do projeto' "pasta do dono intocada"
check "$F" 'o texto original do dono fica inteiro' "texto do dono não se perde"
check "$F" 'remove <id> --holding <token>' "remove a cópia com a própria trava"
check "$F" 'solte a trava antes de encerrar' "encerramento sem sobras"

# Commands, flags and outputs the flow uses exist in the script.
for c in ballot tally known record mark; do check "$F" "council.mjs $c" "fluxo usa $c"; grep -q "^function $c()" "$S" && pass "script tem $c" || bad "script sem $c"; done
for k in TOP QUESTIONS; do check "$F" "$k" "fluxo lê $k"; grep -q "\`$k=" "$S" && pass "script imprime $k" || bad "script não imprime $k"; done
for seat in usuario negocio engenharia cetico; do check "$F" "\`$seat\`" "fluxo cita $seat"; check "$A/CONSELHEIRO.md" "\`$seat\`" "persona tem a cadeira $seat"; grep -q "'$seat'" "$S" && pass "script tem $seat" || bad "script sem $seat"; done

check "$F" 'Ideia de não fazer ou de adiar não vira card' "não fazer não vira card"
# Handoffs: each step gets what it needs, with the arguments the scripts want.
check "$F" 'refresh-lock <id> <token>' "refresh-lock com os argumentos"
check "$F" 'nunca leia a pasta do projeto no lugar' "sem cópia do código, para"
check "$F" '`00-demanda.md` e `00-decisoes.md` → `$S/propostas.json`' "Mediador recebe a demanda e as respostas"
check "$F" 'as opiniões são as de `$RUN/rodada-1`' "rodada 2 reaproveita as opiniões"
check "$A/MEDIADOR.md" 'Pergunta respondida não volta' "pergunta respondida não volta"
check "$F" '**Registro**, antes de publicar ou criar qualquer coisa' "registra antes de criar cards"

# The flow commands, literally, over the JSON examples of the personas.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
block() { tr -d '\r' <"$1" | awk '/^```json/{on=1;next} /^```/{on=0} on'; }
S_DIR="s"; mkdir -p code/src "$S_DIR"; seq 20 >code/src/x.ts; : >"$S_DIR/dados.txt"
# command <name> — from the flow text, with the placeholders filled in
command_of() { tr -d '\r' <"$F" | tr '\n' ' ' | tr -s ' ' | grep -oE "\`council.mjs $1 [^\`]*\`" | head -1 | tr -d '`' | sed 's/^council.mjs //; s/<cópia>/code/; s/\$S/s/g; s/<referência deste cartão>/card-1/'; }
block "$A/MEDIADOR.md" >s/propostas.json
node "$S" $(command_of ballot) >/dev/null && pass "ballot do fluxo aceita o exemplo do Mediador" || bad "ballot do fluxo recusou o exemplo"
for seat in usuario negocio engenharia cetico; do
  id="$(sed -n 's/.*"ballot": "\(.*\)".*/\1/p' "s/votos/$seat/cedula.json")"
  block "$A/CONSELHEIRO.md" | sed "s/\"ballot\": \"...\"/\"ballot\": \"$id\"/; s/\"usuario\"/\"$seat\"/" >"s/votos/$seat/voto.json"
done
node "$S" $(command_of tally) >/dev/null && pass "tally do fluxo aceita o exemplo de voto" || bad "tally do fluxo recusou o exemplo"
node "$S" $(command_of record) && node "$S" $(command_of known) | grep -q 'card-1' && pass "record e known do fluxo funcionam" || bad "record/known do fluxo"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
