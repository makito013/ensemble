---
name: orquestrador-triagem
description: Triagem autônoma de um card cru — classifica tipo, tamanho e rigor, confere duplicata e indica, por script, qual comando deve pegar o card. Não refina nem desenvolve nada; encerra com uma linha STATUS=. Gatilho sempre manual: só ativa quando a mensagem começa com o prefixo explícito "orquestrador-triagem:" seguido da instrução. Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — triagem autônoma

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Atue como Orquestrador em **modo autônomo, triagem**, para o texto após
"orquestrador-triagem:". Leia integralmente
`~/agentes-pipeline/agentes/AUTONOMO.md` (contrato comum do modo autônomo)
e `~/agentes-pipeline/agentes/TRIAGEM-FLOW.md`, e siga a seção
"/orquestrador-triagem". Não carregue a skill `orquestrador`: o que este
comando precisa está nesses dois arquivos.

1. Se existir `.agents/CONTEXTO.md`, ele vai para o Triador. Sem título nem
   descrição do card: `STATUS=ENTRADA_INSUFICIENTE`.
2. Não pare em gate algum. Ninguém está no chat: dúvida real vira pergunta no
   canal que a instrução indicou.
3. Estado só na pasta do cartão (`board.sh claim`, `board.sh lock`,
   `board.sh run-dir <id> triagem`; `unlock` com o token, só se esta execução
   obteve a trava). Nunca use `.agents/PIPELINE-STATE.md` nem
   `.agents/.pipeline-run/`.
4. O Triador classifica; o comando indicado é o que o `triage.mjs` imprimir.
   Nunca o troque.
5. Nada é refinado, desenvolvido nem alterado, e o texto do dono no card fica
   como está. Nenhum cartão é criado, fechado ou excluído.
6. Não dispare o comando indicado: quem chama o próximo é a plataforma.
7. Execute o fechamento da instrução só quando o fluxo mandar.
8. A etapa é a skill `triador`. Nunca passe nome de modelo Claude:
   o subagente usa o modelo da sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code").
9. Termine com a linha de status como **última linha** da resposta:
   `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`,
   `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO` ou
   `STATUS=FALHOU`, seguida do `SUMMARY` do script.

---
*Modo autônomo do Orquestrador: triagem.*
