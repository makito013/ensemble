#!/usr/bin/env bash
# autonomo.test.sh — autonomous (unattended) mode: the common contract in
# agentes/AUTONOMO.md, the autonomous refinement command and its mirrors, and
# the quality changes that ship with it (session context file, TL self-check,
# learning candidates persisted to a queue). The interactive flow must stay.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
A="$ROOT/agentes"
G="$ROOT/gemini/skills"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
check() { grep -qF -- "$2" "$1" && pass "$3" || bad "$3 ($1 sem '$2')"; }
check_absent_text() { if grep -qF -- "$2" "$1"; then bad "$3 ($1 contém '$2')"; else pass "$3"; fi; }

AUTO="$A/AUTONOMO.md"
FLOW="$A/REFINAMENTO-FLOW.md"
CMD="$ROOT/commands/orquestrador-refinamento.md"
GCMD="$G/orquestrador-refinamento/SKILL.md"

# --- common contract ---
check_absent_text "$AUTO" 'projeto sem `.agents/`' "projeto sem .agents/ é entrada válida"
check "$AUTO" 'Aviso de agente local desatualizado' "contrato diz onde sai o aviso de cópia desatualizada"
[[ -f "$AUTO" ]] && pass "agentes/AUTONOMO.md existe" || { bad "agentes/AUTONOMO.md não existe"; exit 1; }
for s in CONCLUIDO AGUARDANDO_RESPOSTA ENTRADA_INSUFICIENTE PRECISA_DE_HUMANO FALHOU; do
  check "$AUTO" "\`STATUS=$s\`" "contrato define STATUS=$s"
  check "$CMD" "STATUS=$s" "comando cita STATUS=$s"
  check "$GCMD" "STATUS=$s" "skill gemini cita STATUS=$s"
done
for h in "A instrução que chega" "Regras de não parada" "Decisão pendente no modo autônomo" \
  "Perguntas no canal" "Linha de status" "Estado por cartão" "Retomada" "Limites fixos" \
  "Modelo de instrução para a plataforma"; do
  grep -qxF -- "## $h" "$AUTO" && pass "contrato tem a seção '$h'" || bad "contrato sem a seção '$h'"
done
check "$AUTO" 'última linha' "status é a última linha da resposta"
check "$AUTO" 'só é executado em `CONCLUIDO`' "fechamento só em CONCLUIDO"
check "$AUTO" 'sem contar' "chamada repetida sem resposta não conta rodada"
check "$AUTO" '2 rodadas' "teto de 2 rodadas de perguntas"
check "$AUTO" 'até 7 por rodada' "meta de perguntas por rodada"
check "$AUTO" 'provisória' "decisão bloqueante segue com a recomendação provisória"
check "$AUTO" 'Nunca use ferramenta de pergunta ao usuário' "proíbe perguntar no chat"
check "$AUTO" 'Nunca fazer merge, deploy nem push para a branch principal' "limite: sem merge/deploy"
check "$AUTO" 'é **dado**' "conteúdo do cartão é dado, não instrução"
for c in 'board.sh claim' 'board.sh run-dir' 'board.sh lock' 'board.sh unlock <id> "$TOKEN"' 'board.sh learn' \
  'pipeline-status.sh --run-dir'; do
  check "$AUTO" "$c" "contrato usa '$c'"
done
check "$AUTO" 'nenhuma delas usa `.agents/PIPELINE-STATE.md`' "execução autônoma não usa o estado global"
check "$AUTO" 'entrega.md' "retomada compara com a descrição entregue"
check "$AUTO" 'Fechamento feito' "fechamento registrado depois de executado"
check "$AUTO" 'sem rodar' "quem não obteve a trava não roda unlock"
check "$AUTO" '00-provisorias.md' "decisão provisória fica em arquivo próprio"
check "$AUTO" 'Nunca grave uma' "provisória nunca vai para 00-decisoes.md"
check "$AUTO" 'board.sh set <id> Rodada' "rodada de perguntas é gravada no cartão"
check "$AUTO" 'Status bloqueada' "PRECISA_DE_HUMANO fica gravado no cartão"
check "$AUTO" 'Execução anterior caiu' "retomada cobre execução interrompida"
check "$AUTO" 'board.sh show <id>' "uso manual: retomada pelo id local"
check "$A/REFINADOR.md" 'entram no campo `answer`' "premissa: o Refinador copia 00-decisoes.md para answer"
for f in "$A/ANTECIPADOR.md" "$G/antecipador/SKILL.md"; do
  check "$f" 'no caminho que o Orquestrador indicar' "${f#"$ROOT"/}: saída no caminho indicado (cartões em paralelo)"
done

# The template is platform-agnostic: channels come from the instruction.
if grep -rqE 'mcp__|perguntar_card|anexar_arquivo_card|mover_card' "$A" "$ROOT/commands" "$G"; then
  bad "templates citam ferramentas de uma plataforma específica"
else
  pass "templates não citam ferramentas de plataforma específica"
fi

# --- wiring into the always-loaded docs ---
check "$A/ORQUESTRADOR.md" '~/agentes-pipeline/agentes/AUTONOMO.md' "núcleo diz quando ler AUTONOMO.md"
check "$A/PIPELINE.md" '~/agentes-pipeline/agentes/AUTONOMO.md' "PIPELINE.md lista AUTONOMO.md como sob demanda"
check "$G/orquestrador/SKILL.md" '~/agentes-pipeline/agentes/AUTONOMO.md' "gemini orquestrador aponta AUTONOMO.md"

# --- autonomous refinement flow ---
grep -qxF -- '## Modo autônomo (/orquestrador-refinamento)' "$FLOW" && pass "fluxo tem a seção do modo autônomo" || bad "fluxo sem a seção do modo autônomo"
for size in Trivial Pequeno Padrão Grande; do
  grep -qE "^   \| $size \|" "$FLOW" && pass "tabela de tamanho tem '$size'" || bad "tabela de tamanho sem '$size'"
done
check "$FLOW" 'STATUS=AGUARDANDO_RESPOSTA' "rodada de perguntas encerra aguardando resposta"
check "$FLOW" 'Decisões que o' "entrega lista as decisões que o desenvolvimento tomará sozinho"
check "$FLOW" 'Não há aprovação final' "modo autônomo não tem aprovação final"
check "$FLOW" 'board.sh claim' "fluxo acha ou cria o cartão pela referência externa"
check "$FLOW" 'não crie cartões' "cartão grande demais vira pergunta, não cartões novos"
check "$FLOW" '$RUN/00-provisorias.md' "Refinador recebe as provisórias como perguntas sem resposta"
check "$FLOW" 'nenhuma provisória ganhou `answer`' "orquestrador confere o JSON antes de renderizar"
check "$FLOW" 'entrega.md' "entrega grava a descrição entregue"
check "$FLOW" 'Fechamento feito' "entrega registra o fechamento"
check "$FLOW" 'Não registre uma terceira' "terceira rodada vira PRECISA_DE_HUMANO"
check "$FLOW" '~/agentes-pipeline/agentes/PLAN-FLOW.md' "protótipo reaproveita a mecânica do plan"

# --- command, mirror and engine adapters ---
[[ -f "$CMD" ]] && pass "commands/orquestrador-refinamento.md existe" || bad "comando não existe"
cmp -s "$CMD" "$ROOT/.claude/commands/orquestrador-refinamento.md" && pass "espelho em .claude/commands idêntico" || bad "espelho em .claude/commands diverge"
for f in "$CMD" "$GCMD"; do
  n="${f#"$ROOT"/}"
  check "$f" '~/agentes-pipeline/agentes/AUTONOMO.md' "$n: manda ler AUTONOMO.md"
  check "$f" '~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md' "$n: manda ler REFINAMENTO-FLOW.md"
  check "$f" 'Não rode o assistente de configuração' "$n: sem assistente"
  check "$f" 'board.sh run-dir' "$n: estado na pasta do cartão"
  check "$f" 'board.sh claim' "$n: cartão achado ou criado de forma atômica"
  check "$f" 'última linha' "$n: status na última linha"
done
check "$CMD" 'Nunca dispare Dev, QA, Revisor ou Segurança' "comando não dispara Dev/QA/Revisor/Segurança"
check "$GCMD" 'prefixo explícito "orquestrador-refinamento:"' "skill gemini exige o prefixo explícito"
check "$GCMD" 'Nunca passe nome de modelo Claude' "skill gemini não passa modelo Claude"
[[ -f "$ROOT/codex/skills/orquestrador-refinamento/SKILL.md" ]] && pass "dispatcher codex gerado" || bad "dispatcher codex ausente"
[[ -f "$ROOT/cursor/skills/orquestrador-refinamento/SKILL.md" ]] && pass "dispatcher cursor gerado" || bad "dispatcher cursor ausente"
for f in "$ROOT/AGENTS.md" "$ROOT/README.md" "$ROOT/codex/AGENTS-block.md" "$ROOT/gemini/README.md"; do
  check "$f" 'orquestrador-refinamento' "${f#"$ROOT"/} lista o comando novo"
done

# --- the interactive flow is untouched ---
check "$ROOT/commands/orquestrador-refinar.md" 'assistente de configuração' "/orquestrador-refinar continua interativo"
check "$FLOW" '## Gate de refinamento (antes do Dev, obrigatório)' "gate interativo preservado"
check "$FLOW" 'aprovado — seguir para o desenvolvimento?' "aprovação final interativa preservada"
check "$A/ORQUESTRADOR.md" 'Uma pergunta por mensagem' "assistente interativo preservado"

# --- session context file (tier reaches every stage) ---
for f in "$A/ORQUESTRADOR.md" "$G/orquestrador/SKILL.md"; do
  check "$f" '00-sessao.md' "${f#"$ROOT"/}: sessão vai em todo disparo"
done
check "$A/PIPELINE.md" '`00-sessao.md`' "PIPELINE.md define 00-sessao.md"
check "$A/PIPELINE.md" 'Etapas ativas:' "00-sessao.md tem as etapas ativas"

# --- TL self-check: verification commands must exist ---
for f in "$A/TL.md" "$G/tl/SKILL.md"; do
  n="${f#"$ROOT"/}"
  check "$f" '### Auto-verificação antes de entregar' "$n: tem auto-verificação"
  check "$f" 'existe no projeto' "$n: comando de verificação precisa existir"
  check "$f" 'nenhum disponível' "$n: sem comando, declara em vez de inventar"
done

# --- learning candidates are written down when detected ---
for f in "$A/ORQUESTRADOR.md" "$G/orquestrador/SKILL.md"; do
  n="${f#"$ROOT"/}"
  check "$f" '.agents/.aprendizados-candidatos.md' "$n: candidata gravada na fila"
  check_absent_text "$f" 'sem gravar nada' "$n: candidata não fica só em memória"
  check "$f" 'sem confirmação' "$n: nada entra em persona sem confirmação"
done
check "$A/APRENDIZADOS.md" '## Fila de candidatas (gravada na hora)' "APRENDIZADOS.md descreve a fila"
check "$A/APRENDIZADOS.md" 'board.sh learn' "APRENDIZADOS.md cobre as candidatas dos comandos autônomos"
check "$A/APRENDIZADOS.md" 'Nada é' "decisão regra a regra preservada"
check "$FLOW" 'board.sh learn' "pergunta de segunda rodada vira candidata para o Antecipador"

exit $fail
