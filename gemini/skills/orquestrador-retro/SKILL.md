---
name: orquestrador-retro
description: Retrospectiva autônoma — lê a fila de aprendizados e o histórico do quadro e propõe mudanças nas personas, com o filtro Salvar / Absorver / Descartar. Só propõe; aplica por script apenas o que o dono aprovar, e nunca edita a persona global. Encerra com uma linha STATUS=. Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-retro:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — retrospectiva autônoma

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Atue como Orquestrador em **modo autônomo, retrospectiva**, para o texto após
"orquestrador-retro:". Leia integralmente
`~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo)
e `~/agentes-pipeline/agentes/RETRO-FLOW.md`, e siga a seção
"/orquestrador-retro". Não carregue a skill `orquestrador`: o que este
comando precisa está nesses dois arquivos.

1. Não precisa de demanda: sem instrução, a retrospectiva olha o quadro deste
   projeto. Fila vazia e sem sinais: `STATUS=CONCLUIDO`, sem disparar ninguém.
2. Não pare em gate algum. Ninguém está no chat: as propostas vão para o canal
   que a instrução indicou, e a resposta é lida de lá.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> retro`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. Na primeira chamada só há propostas: nada é alterado, e ela termina em
   `STATUS=AGUARDANDO_RESPOSTA`.
5. Só o que o dono aprovou é aplicado, proposta a proposta, pelo `retro.mjs
   apply`. Você nunca edita persona, ajuste nem fila à mão.
6. A persona global nunca é editada: regra global vai para a fila do
   repositório-fonte.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. A etapa é a skill `curador`. Nunca passe nome de modelo Claude:
   o subagente usa o modelo da sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
9. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.

---
*Modo autônomo do Orquestrador: retrospectiva.*
