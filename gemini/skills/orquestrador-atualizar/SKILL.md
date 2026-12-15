---
name: orquestrador-atualizar
description: Atualiza o pipeline — sem argumento, traz do GitHub a versão nova da instalação global; com o nome de um agente, atualiza a cópia local dele neste projeto. Gatilho sempre manual: só ativa quando a mensagem do usuário começa com o prefixo explícito "orquestrador-atualizar" (com ou sem ":"). Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — modo atualização

Tarefa mecânica: não carregue a skill `orquestrador` inteira. Rode tudo na raiz do projeto.

O texto após "orquestrador-atualizar" é o que atualizar (vazio = a instalação
global).

**Vazio — instalação global.** Rode
`bash ~/agentes-pipeline/scripts/update-global.sh` e diga em português, em
poucas linhas:

- `FROM=`/`TO=`/`CHANGED=`: de qual versão para qual, e os arquivos que
  mudaram (`FILE=`). `CHANGED=0` com `FROM` igual a `TO` → já estava em dia.
  A versão nova já vale em todos os projetos.
- `REINSTALL=yes`: peça para rodar de novo o `install.sh` (ou `install.ps1`
  no Windows) que está em `~/agentes-pipeline`, uma vez por perfil do Claude:
  há comando ou skill novo.
- `SKIPPED=dirty` ou `SKIPPED=branch <nome>`: nada foi alterado, porque a
  pasta da instalação tem mudanças não commitadas ou está em outro branch.
  Nunca descarte mudanças nem troque de branch por conta própria.
- `ERROR=`: nada foi alterado; diga o motivo (`fetch` = não alcançou o
  GitHub; `diverged` = há commits locais que não estão no GitHub;
  `not-a-git-repo` = a instalação não é um clone).

Depois rode `bash ~/agentes-pipeline/agentes/scripts/agent-local.sh status` e, se
houver cópia `desatualizada` ou `base-desconhecida` neste projeto, liste-as e
lembre: `orquestrador-atualizar <AGENTE>` ou `orquestrador-atualizar --todas`.

**Com `<AGENTE>` ou `--todas` — cópias locais deste projeto.** Rode
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh refresh <AGENTE>` (sem nome
para `--todas`) e relate cada linha:

- `REFRESHED=`: a cópia recebeu as mudanças da global e manteve as suas.
- `CURRENT=`: já estava em dia.
- `CONFLICT=`: a cópia não foi tocada. Mostre o que mudou entre
  `.agents/<AGENTE>.md` e `.agents/<AGENTE>.md.new` (a global atual) e
  pergunte o que manter. Com a decisão aplicada na cópia, rode
  `agent-local.sh accept <AGENTE>`, que encerra o conflito.
- Sai com "no local copy registered": este projeto usa a versão global desse
  agente; não há o que atualizar.

---
*Modo de atualização do Orquestrador.*
