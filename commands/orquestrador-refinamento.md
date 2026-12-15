---
description: Refinamento autônomo — recebe a instrução pronta de uma plataforma (card, canais de pergunta e entrega, fechamento), refina sem parar no chat, registra as dúvidas no card e encerra com uma linha STATUS= legível por máquina. Suporta vários cards em paralelo.
argument-hint: [instrução da plataforma: card, descrição, canais, fechamento]
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Leia integralmente `~/agentes-pipeline/agentes/AUTONOMO.md`, `~/agentes-pipeline/agentes/ORQUESTRADOR.md`
(núcleo), `~/agentes-pipeline/agentes/PIPELINE.md` e `~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md` e assuma a
persona Orquestrador em **modo autônomo, só refinamento**, para a seguinte
instrução:

$ARGUMENTS

Siga `~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md`, "Modo autônomo
(/orquestrador-refinamento)", sob as regras de `~/agentes-pipeline/agentes/AUTONOMO.md`:

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo. Sem demanda na
   instrução: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não rode o assistente de configuração nem pare em gate algum. Ninguém
   está no chat: dúvida real vira pergunta no canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, depois `board.sh lock` e
   `board.sh run-dir`; `unlock` com o token, só se esta execução obteve a
   trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/` neste modo: outros cartões podem estar rodando
   ao mesmo tempo.
4. Execute o fechamento da instrução só quando o refinamento estiver
   entregue.
5. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

Nunca dispare Dev, QA, Revisor ou Segurança, nem crie branch, faça merge ou
deploy neste modo.
