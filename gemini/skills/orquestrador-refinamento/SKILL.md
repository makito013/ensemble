---
name: orquestrador-refinamento
description: Refinamento autônomo — recebe a instrução pronta de uma plataforma (card, canais de pergunta e entrega, fechamento), refina sem parar no chat, registra as dúvidas no card e encerra com uma linha STATUS= legível por máquina. Suporta vários cards em paralelo. Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-refinamento:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — refinamento autônomo

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Assuma a persona Orquestrador (skill `orquestrador`) em **modo autônomo, só
refinamento**, para o texto após "orquestrador-refinamento:". Leia
integralmente `~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo) e
`~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md`, e siga a seção "Modo autônomo
(/orquestrador-refinamento)".

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo. Sem demanda na
   instrução: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não rode o assistente de configuração nem pare em gate algum. Ninguém
   está no chat: dúvida real vira pergunta no canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, depois `board.sh lock` e
   `board.sh run-dir`; `unlock` com o token, só se esta execução obteve a
   trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/` neste modo: outros cartões podem estar rodando
   ao mesmo tempo.
4. As etapas são as skills de sempre (`analista`, `po`, `arquiteto`, `bdd`,
   `designer`, `tl`, `antecipador`, `refinador`), escolhidas pelo tamanho
   da demanda. Nunca passe nome de modelo Claude: os subagentes usam o
   modelo da sessão (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
5. Execute o fechamento da instrução só quando o refinamento estiver
   entregue.
6. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

Nunca dispare as skills `dev`, `qa`, `revisor` ou `seguranca`, nem crie
branch, faça merge ou deploy neste modo.

---
*Modo autônomo de refinamento do Orquestrador.*
