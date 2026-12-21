---
name: orquestrador-docs
description: Documentação autônoma depois de uma entrega — olha o que o PR mudou, corrige a documentação que ficou errada, documenta o que é novo e atualiza o CONTEXTO.md depois do merge. Só escreve documentação, nunca faz merge; encerra com uma linha STATUS=. Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-docs:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — documentação autônoma

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Atue como Orquestrador em **modo autônomo, documentação**, para o texto após
"orquestrador-docs:". Leia integralmente
`~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo)
e `~/agentes-pipeline/agentes/DOCS-FLOW.md`, e siga a seção
"/orquestrador-docs". Não carregue a skill `orquestrador`: o que este comando
precisa está nesses dois arquivos (e, para commit e push, na seção "Regras
comuns aos três comandos" de
`~/agentes-pipeline/agentes/DESENVOLVIMENTO-FLOW.md`).

1. Sem cartão com PR nem PR na instrução: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não pare em gate algum. Ninguém está no chat, e este comando não faz
   perguntas: o que não deu para decidir entra no relatório.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> docs`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. Só documentação é alterada, e só na cópia de trabalho do cartão
   (`card-worktree.sh`). O `docs-sync.mjs guard` tem de passar antes de
   qualquer commit.
5. O `CONTEXTO.md` só muda pelo `docs-sync.mjs context`, e só com o PR já
   mergeado.
6. Nunca faça merge, deploy nem push na branch principal. PR aberto recebe um
   commit; PR mergeado ganha um PR de documentação.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. A etapa é a skill `documentador`. Nunca passe nome de modelo Claude:
   o subagente usa o modelo da sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
9. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

---
*Modo autônomo do Orquestrador: documentação.*
