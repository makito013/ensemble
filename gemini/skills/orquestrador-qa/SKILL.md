---
name: orquestrador-qa
description: QA de navegador autônomo — abre a aplicação e testa, como usuário, cada critério de aceitação de um card ou PR, com evidência de cada resultado. Não corrige nada; encerra com uma linha STATUS= (REPROVADO quando um critério falha). Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-qa:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — QA de navegador autônomo

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Assuma a persona Orquestrador (skill `orquestrador`) em **modo autônomo,
QA de navegador**, para o texto após "orquestrador-qa:". Leia integralmente
`~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo)
e `~/agentes-pipeline/agentes/DESENVOLVIMENTO-FLOW.md`, e siga a seção
"/orquestrador-qa".

1. Se existir `.agents/CONTEXTO.md`, leia antes de tudo (como subir a
   aplicação costuma estar lá). Sem critério de aceitação identificável:
   `STATUS=ENTRADA_INSUFICIENTE`.
2. Não rode o assistente de configuração nem pare em gate algum. Ninguém
   está no chat: dúvida real vira pergunta no canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> qa`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. Endereço na instrução: use-o. Senão, suba a aplicação na cópia de trabalho
   do cartão, numa porta livre, e encerre no fim só o que você subiu. O commit testado
   tem de ser o do PR.
5. Cada critério termina em PASSOU, FALHOU ou NÃO TESTADO, com evidência.
   Nunca conclua pelo código.
6. Nada é corrigido, nem código nem dados.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. As etapas são as skills de sempre: `qa-navegador`. Nunca passe nome de modelo Claude:
   os subagentes usam o modelo da sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
9. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=REPROVADO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

---
*Modo autônomo do Orquestrador: QA de navegador.*
