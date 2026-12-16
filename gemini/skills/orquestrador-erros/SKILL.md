---
name: orquestrador-erros
description: Diagnóstico autônomo de erros — lê os logs (AWS CloudWatch ou arquivo) por script, agrupa e mascara os erros, diagnostica os novos no código publicado e entrega um relatório com causa provável, gravidade e card sugerido. Não corrige nada; encerra com uma linha STATUS=. Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-erros:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — diagnóstico autônomo de erros

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Assuma a persona Orquestrador (skill `orquestrador`) em **modo autônomo,
diagnóstico de erros**, para o texto após "orquestrador-erros:". Leia integralmente
`~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo)
e `~/agentes-pipeline/agentes/ERROS-FLOW.md`, e siga a seção
"/orquestrador-erros".

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo (a origem dos logs
   costuma estar lá). Sem origem de logs: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não rode o assistente de configuração nem pare em gate algum. Ninguém
   está no chat: dúvida real vira pergunta no canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> erros`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. Log cru só passa pelo `log-digest.mjs`: nenhum modelo o lê, e nenhum outro
   comando da AWS é executado. Credencial expirada: `STATUS=PRECISA_DE_HUMANO`.
5. O diagnóstico lê o código numa cópia só de leitura
   (`card-worktree.sh create <id> --detached`), nunca na pasta do projeto.
6. Nada é corrigido nem alterado: código, configuração, banco ou nuvem. Card
   só é criado se a instrução mandar.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. A etapa é a skill `diagnosticador`. Nunca passe nome de modelo Claude:
   os subagentes usam o modelo da sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
9. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

---
*Modo autônomo do Orquestrador: diagnóstico de erros.*
