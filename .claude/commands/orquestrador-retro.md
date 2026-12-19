---
description: Retrospectiva autônoma — lê a fila de aprendizados e o histórico do quadro e propõe mudanças nas personas, com o filtro Salvar / Absorver / Descartar. Só propõe; aplica por script apenas o que o dono aprovar, e nunca edita a persona global. Encerra com uma linha STATUS=.
argument-hint: "[instrução da plataforma: card, canais e fechamento; ou <id local> seguido da resposta às propostas]"
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Leia integralmente `~/agentes-pipeline/agentes/AUTONOMO.md` e
`~/agentes-pipeline/agentes/RETRO-FLOW.md` e atue como Orquestrador em
**modo autônomo, retrospectiva**, para a seguinte instrução. Não carregue
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` nem
`~/agentes-pipeline/agentes/PIPELINE.md`: o que este comando precisa está
nesses dois arquivos.

$ARGUMENTS

Siga `~/agentes-pipeline/agentes/RETRO-FLOW.md`, "/orquestrador-retro", sob as
regras de `~/agentes-pipeline/agentes/AUTONOMO.md`:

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
8. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida de um resumo curto.
