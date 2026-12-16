---
description: Lapidação autônoma de uma ideia sua — quatro vozes a criticam sem se ver, um mediador escreve versões melhores e o conselho vota às cegas, com a versão original na disputa. Mostra a maior discordância e leva as perguntas para o card. Não desenvolve nada; encerra com uma linha STATUS=.
argument-hint: "[instrução da plataforma: a ideia ou o card; canais e fechamento]"
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Leia integralmente `~/agentes-pipeline/agentes/AUTONOMO.md`,
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` (núcleo),
`~/agentes-pipeline/agentes/PIPELINE.md` e
`~/agentes-pipeline/agentes/CONSELHO-FLOW.md` e assuma a persona
Orquestrador em **modo autônomo, lapidar uma ideia**, para a seguinte instrução:

$ARGUMENTS

Siga `~/agentes-pipeline/agentes/CONSELHO-FLOW.md`, "/orquestrador-lapidar", sob as
regras de `~/agentes-pipeline/agentes/AUTONOMO.md`:

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo. Sem ideia na
   instrução nem no cartão: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não rode o assistente de configuração nem pare em gate algum. Ninguém
   está no chat: dúvida real vira pergunta no canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> lapidar`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. Cada voz é um subagente novo e não recebe opinião nem voto de outra.
5. A ordem das ideias e a maior discordância são as do `council.mjs`. Nunca as
   mude no resumo.
6. Nada é desenvolvido nem alterado. A descrição do cartão só é reescrita se
   a instrução mandar, e o texto original do dono nunca se perde.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.
