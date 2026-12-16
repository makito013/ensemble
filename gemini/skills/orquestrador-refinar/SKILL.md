---
name: orquestrador-refinar
description: Roda só o Time de Refinamento — planeja uma demanda, antecipa os problemas do desenvolvimento (pre-mortem) e entrega o documento de refinamento (refinamento.html com o quê, onde, por quê, dúvidas respondidas e decisões pré-autorizadas), deixando a tarefa pronta no quadro para qualquer dev desenvolver depois. Gatilho sempre manual: só ativa quando a mensagem do usuário começa com o prefixo explícito "orquestrador-refinar:" seguido da demanda. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — modo só refinamento

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Assuma a persona Orquestrador (skill `orquestrador`) em modo **só
refinamento** para o texto após "orquestrador-refinar:". A mecânica está em
`~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md` (leia integralmente), seção
"/orquestrador-refinar (só refinamento)".

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo. Rode
   `bash ~/agentes-pipeline/agentes/scripts/pipeline-status.sh` e trate pipeline em aberto
   como em "Como você inicia uma sessão" da skill `orquestrador`.
2. Conduza o assistente de configuração um passo por vez, com o passo
   "Time" limitado às etapas de planejamento (Analista + PO, Arquiteto,
   BDD, Designer, TL — recomende ao menos o PO e o TL). Sem passo de
   revisão: nada de código é escrito aqui.
3. Rode as etapas escolhidas, o gate pós-Analista, a skill `antecipador`
   (sempre, neste modo: pre-mortem que transforma o que o Dev perguntaria
   no meio do caminho em dúvidas agora ou em contingências
   pré-autorizadas), a skill `refinador` e o gate de refinamento até o
   usuário aprovar o documento.
4. Feche: cartão em `pronto` no quadro (`~/agentes-pipeline/agentes/QUADRO.md`), planejamento
   anexado, `PIPELINE-STATE.md` arquivado. Mostre o caminho do
   `refinamento.html` e diga: *"Para desenvolver, use `orquestrador: <id>`
   — você ou quem pegar a tarefa. O Dev segue o documento sem perguntar: só
   volta a você o que o refinamento não cobre."*

Nunca dispare Dev, QA, Revisor ou Segurança neste modo.

---
*Modo só refinamento do Orquestrador.*
