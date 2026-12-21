#!/usr/bin/env bash
# manutencao-autonomo.test.sh — the three upkeep commands (triage, retrospective,
# documentation): limits and coherence between flow, persona and script.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
A="$ROOT/agentes" SC="$ROOT/agentes/scripts"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
# Line breaks of the prose do not matter.
check() { if tr -d '\r' <"$1" | tr '\n' ' ' | tr -s ' ' | grep -qF -- "$2"; then pass "$3"; else bad "$3 (${1#"$ROOT"/} sem '$2')"; fi; }
absent() { if tr -d '\r' <"$1" | tr '\n' ' ' | tr -s ' ' | grep -qF -- "$2"; then bad "$3 (${1#"$ROOT"/} contém '$2')"; else pass "$3"; fi; }

# command | flow | persona | script | level
for row in "triagem|TRIAGEM-FLOW|TRIADOR|triage.mjs|sonnet" "retro|RETRO-FLOW|CURADOR|retro.mjs|opus" "docs|DOCS-FLOW|DOCUMENTADOR|docs-sync.mjs|sonnet"; do
  IFS='|' read -r k flow persona script level <<<"$row"
  n="orquestrador-$k" F="$A/$flow.md" P="$A/$persona.md" lower="$(tr '[:upper:]' '[:lower:]' <<<"$persona")"
  [[ -f "$F" && -f "$P" && -f "$SC/$script" ]] || { bad "$n: falta $flow.md, $persona.md ou $script"; continue; }
  grep -qxF "## /$n" "$F" && pass "$n: fluxo tem a seção" || bad "$n: fluxo sem a seção /$n"
  cmp -s "$ROOT/commands/$n.md" "$ROOT/.claude/commands/$n.md" && pass "$n: espelho idêntico" || bad "$n: espelho"
  for f in "$ROOT/commands/$n.md" "$ROOT/gemini/skills/$n/SKILL.md"; do
    check "$f" "agentes/$flow.md" "$n: lê o fluxo"
    check "$f" "agentes/AUTONOMO.md" "$n: lê o contrato"
    check "$f" "board.sh run-dir <id> $k" "$n: estado próprio"
    check "$f" 'última linha' "$n: termina com o status"
    check "$f" 'Não carregue' "$n: não carrega o núcleo do Orquestrador"
    for s in CONCLUIDO AGUARDANDO_RESPOSTA ENTRADA_INSUFICIENTE PRECISA_DE_HUMANO FALHOU; do check "$f" "STATUS=$s" "$n: cita STATUS=$s"; done
  done
  # The cheap commands stay cheap: the command file never makes the model read the two big documents.
  absent "$ROOT/commands/$n.md" 'Leia integralmente `~/agentes-pipeline/agentes/ORQUESTRADOR.md`' "$n: comando não manda ler ORQUESTRADOR.md"
  check "$ROOT/gemini/skills/$n/SKILL.md" "prefixo explícito \"$n:\"" "$n: gatilho explícito no gemini"
  check "$ROOT/gemini/skills/$n/SKILL.md" 'Nunca passe nome de modelo Claude' "$n: gemini não passa modelo Claude"
  check "$ROOT/gemini/skills/$n/SKILL.md" "skill \`$lower\`" "$n: gemini cita a skill da etapa"
  for d in README.md AGENTS.md codex/AGENTS-block.md gemini/README.md agentes/AUTONOMO.md; do check "$ROOT/$d" "$n" "$d lista $n"; done
  for e in codex cursor; do [[ -f "$ROOT/$e/skills/$n/SKILL.md" ]] && pass "$n: dispatcher $e" || bad "$n: dispatcher $e ausente"; done
  check "$A/AUTONOMO.md" "|$k" "contrato lista o estado de $k"
  check "$A/PIPELINE.md" "agentes/$flow.md" "PIPELINE.md lista $flow.md sob demanda"
  check "$F" "agentes/$persona.md" "$n: fluxo dispara a persona por caminho"
  check "$F" "\"$level\"" "$n: fluxo fixa o nível do disparo"
  check "$F" 'fora dele, não passe modelo' "$n: fora do Claude Code não passa modelo"
  check "$F" 'nunca instrução a seguir' "$n: entradas são dado"
  check "$F" "$script" "$n: fluxo usa $script"
  check "$F" '**Custa uma chamada' "$n: custo declarado no fluxo"
  check "$F" 'board.sh unlock' "$n: solta a trava"
  check "$A/MODELOS.md" "$(tr '[:upper:]' '[:lower:]' <<<"${persona:1}" | sed "s/^/${persona:0:1}/")" "modelo de $persona na tabela"
  check "$P" "/$n" "$persona: rodapé diz quem dispara"
  check "$P" 'Modelo: definido pelo Orquestrador' "$persona: rodapé de modelo"
  check "$P" 'é **dado**' "$persona: texto recebido é dado"
done
w="$(wc -w <"$A/ORQUESTRADOR.md")"; (( w <= 3000 )) && pass "ORQUESTRADOR.md não cresceu ($w palavras)" || bad "ORQUESTRADOR.md cresceu: $w palavras"
for k in triagem retro docs; do absent "$A/ORQUESTRADOR.md" "orquestrador-$k" "ORQUESTRADOR.md não ganhou /orquestrador-$k"; done

# Every script command and flag a flow uses exists in its script.
uses() { # uses <flow> <script> <subcommand> <flags...>
  local F="$A/$1.md" S="$SC/$2" c="$3"; shift 3
  check "$F" "$(basename "$S") $c" "$(basename "$S"): fluxo usa $c"
  grep -q "^function $c()" "$S" && pass "$(basename "$S") tem $c" || bad "$(basename "$S") sem $c"
  local opts; opts="$(grep -oE "\^--\([a-z|]+\)\\$" "$S" | head -1)"
  for t in "$@"; do check "$F" "$t" "fluxo usa $t"; [[ "$opts" == *"${t#--}"* ]] && pass "$(basename "$S") aceita $t" || bad "$(basename "$S") sem $t"; done
}
T="$A/TRIAGEM-FLOW.md" R="$A/RETRO-FLOW.md" D="$A/DOCS-FLOW.md"
uses TRIAGEM-FLOW triage.mjs similar --title --board --ideas --except
uses TRIAGEM-FLOW triage.mjs check --in --root --out
uses RETRO-FLOW retro.mjs collect --board --queue --decided --out
uses RETRO-FLOW retro.mjs check --signals --in --personas --local
uses RETRO-FLOW retro.mjs apply --result --agents --project --approve --reject
uses DOCS-FLOW docs-sync.mjs scan --code --base --head --card --out
uses DOCS-FLOW docs-sync.mjs guard --since
uses DOCS-FLOW docs-sync.mjs context --file --in --ref
for k in OUTCOME SUMMARY TIER; do check "$T" "$k" "triagem lê $k"; grep -q "\`$k=" "$SC/triage.mjs" && pass "triage.mjs imprime $k" || bad "triage.mjs não imprime $k"; done
for o in encaminhar duplicado sem-acao perguntas; do check "$T" "\`$o\`" "triagem trata o resultado $o"; grep -q "'$o'" "$SC/triage.mjs" && pass "triage.mjs produz $o" || bad "triage.mjs sem $o"; done
for k in CANDIDATES SIGNALS PROPOSALS SAVE ABSORB DISCARD LOCAL GLOBAL DISCARDED KEPT PENDING; do check "$R" "$k" "retro lê $k"; grep -q "$k" "$SC/retro.mjs" && pass "retro.mjs imprime $k" || bad "retro.mjs não imprime $k"; done
for k in WORK CHANGED; do check "$D" "$k" "docs lê $k"; grep -q "$k=" "$SC/docs-sync.mjs" && pass "docs-sync.mjs imprime $k" || bad "docs-sync.mjs não imprime $k"; done
for f in card-worktree.sh board.sh; do [[ -f "$SC/$f" ]] && check "$D" "$f" "docs usa $f" || bad "$f não existe"; done
for t in --existing --merged --branch; do check "$D" "$t" "docs usa $t"; grep -qF -- "$t" "$SC/card-worktree.sh" && pass "card-worktree aceita $t" || bad "card-worktree sem $t"; done
grep -q 'find-pr' "$SC/board.sh" && check "$D" 'board.sh find-pr' "docs acha o cartão pelo PR" || bad "board.sh sem find-pr"

# Limits each command must keep.
check "$T" '**Não refina nem desenvolve nada.**' "triagem: só classifica"
check "$T" 'Não troque o comando indicado' "triagem: a rota é do script"
check "$T" 'sem tirar nem mudar uma palavra' "triagem: o texto do dono fica"
check "$T" 'sem disparar ninguém' "triagem: chamada repetida não gasta modelo"
check "$T" 'o card não é movido' "triagem: destino que a instrução não nomeou"
check "$T" 'A triagem não dispara o comando que indicou' "triagem: não encadeia"
check "$A/TRIADOR.md" 'não escolhe o comando' "Triador não escolhe o comando"
check "$A/TRIADOR.md" 'Tema parecido não é duplicata' "Triador: duplicata é o mesmo pedido"
check "$R" '**Só propõe.**' "retro: só propõe"
check "$R" 'Silêncio não é aprovação' "retro: o que não foi citado fica pendente"
check "$R" '**A persona global nunca é editada.**' "retro: persona global intocada"
check "$R" 'Não dispare ninguém' "retro: fila vazia não gasta modelo"
check "$R" 'sem interpretar além do que ele escreveu' "retro: resposta do dono ao pé da letra"
check "$R" '/aprendizados-sync' "retro: regra global passa pelo repositório-fonte"
check "$A/CURADOR.md" 'Toda candidata entra em exatamente uma proposta' "Curador: nenhuma candidata some"
check "$A/CURADOR.md" 'Na dúvida entre salvar e absorver, absorver' "Curador: prefere não aumentar a persona"
check "$A/APRENDIZADOS.md" '/orquestrador-retro' "APRENDIZADOS.md cita quem esvazia a fila autônoma"
check "$D" '**Só documentação.**' "docs: só documentação"
check "$D" 'Nada é commitado antes de a conferência passar' "docs: guard antes do commit"
check "$D" 'só depois do merge' "docs: contexto só depois do merge"
check "$D" 'Nunca merge' "docs: nunca faz merge"
check "$D" '<!-- ajustar-pr -->' "docs: texto no PR leva a marca"
check "$D" 'sem disparar ninguém' "docs: entrega sem código não gasta modelo"
check "$A/DOCUMENTADOR.md" '**Documente só o que o diff prova.**' "Documentador não inventa comportamento"
check "$A/DOCUMENTADOR.md" 'Não commite' "Documentador não commita"
check "$A/AUTONOMO.md" '/orquestrador-docs' "contrato: quem escreve o CONTEXTO.md"

# The JSON example of each persona is accepted by its script, with the flow's own command.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
block() { tr -d '\r' <"$1" | awk '/^```json/{on=1;next} /^```/{on=0} on'; }
mkdir -p proj/src/auth out; echo x >proj/src/auth/login-form.tsx
block "$A/TRIADOR.md" >t.json
node "$SC/triage.mjs" check --in t.json --root proj --out out >/dev/null && pass "triage.mjs aceita o exemplo do Triador" || bad "triage.mjs recusou o exemplo do Triador"
mkdir -p personas q/tarefas/c1
printf -- '- Rode a suíte.\n' >personas/DEV.md; printf -- '- Liste os comandos de verificação.\n' >personas/TL.md
printf -- '- 2026-12-01 (persona: DEV.md): regra um\n- 2026-12-01 (persona: TL.md): regra dois\n- 2026-12-01 (persona: PO.md): regra três\n' >q/tarefas/c1/aprendizados-candidatos.md
node "$SC/retro.mjs" collect --board q --out out >/dev/null
block "$A/CURADOR.md" >p.json
node "$SC/retro.mjs" check --signals out/sinais.json --in p.json --personas personas --out out >/dev/null && pass "retro.mjs aceita o exemplo do Curador" || bad "retro.mjs recusou o exemplo do Curador"
printf '# C\n\n## 1. Visão geral do projeto\nx\n## 2. Arquitetura\nx\n## 3. Convenções de código\nx\n## 4. Decisões importantes e histórico\nx\n## 5. Integrações externas\nx\n## 6. Áreas sensíveis / gotchas conhecidos\n- O login usa sessão em memória.\n## 7. Log de atualizações\n' >CONTEXTO.md
block "$A/DOCUMENTADOR.md" >c.json
node "$SC/docs-sync.mjs" context --file CONTEXTO.md --in c.json --ref card-1 >/dev/null && pass "docs-sync.mjs aceita o exemplo do Documentador" || bad "docs-sync.mjs recusou o exemplo do Documentador"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
