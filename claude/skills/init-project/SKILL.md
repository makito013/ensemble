---
name: init-project
description: Migrate a project from the old per-project install of the multi-agent pipeline to the global install (removes the copied templates, keeps project data and local customizations). Use when the user runs /init-project. New projects need no installation.
---

# init-project

O pipeline é global: personas, fluxos, scripts e comandos vivem em
`~/agentes-pipeline` e `/orquestrador` funciona em qualquer projeto, sem
instalar nada. Este skill só serve para **migrar** um projeto que ainda tem a
instalação antiga, com cópias dos templates dentro dele.

## O que a migração faz

`~/agentes-pipeline/scripts/migrate-project.sh` é determinístico e decide
arquivo por arquivo. Nunca faça nada disso à mão.

- Cópia igual a alguma versão do template → removida (passa a valer a global).
- Cópia em que o projeto só **acrescentou** linhas (inclusive
  `## Aprendizados`) → as linhas vão para `.agents/ajustes/<PERSONA>.md`.
- Cópia com linhas alteradas → fica como cópia local registrada, que
  substitui a global neste projeto (`~/agentes-pipeline/agentes/LOCAL.md`).
- Scripts, comandos, skills e regras do pipeline copiados no projeto →
  removidos.
- **Dado do projeto nunca é tocado:** `CONTEXTO.md`, `TEAM.md`,
  `PIPELINE-STATE.md`, `.pipeline-run/`, `.pipeline-history/`,
  `DESIGN-STATE.md`, `.design-history/`, `design-system/`, `planos/`,
  `quadro/`, `.pr-reviews/`, filas de aprendizado e `./.agents-shared/`.
- **Arquivo versionado no git do projeto nunca é alterado:** é só relatado.
- Tudo o que sai fica em `./.agents-backups/<data>/`.

## Passos

1. Rode a simulação, na raiz do projeto:
   `bash ~/agentes-pipeline/scripts/migrate-project.sh . --dry-run`
   - `NOTHING_TO_MIGRATE` → diga que não há nada a instalar nem a migrar e
     que `/orquestrador` já funciona aqui. Fim.
   - Saída 2 → há duas instalações (`./agentes` e `./.agents`) ou a
     instalação global não tem histórico git: mostre a mensagem e pare; quem
     decide é o usuário.
   - Saída 5 → o git se recusa a ler o repositório (em geral, "dubious
     ownership"). Nada foi alterado. Mostre a mensagem do git e pare: liberar
     a pasta em `safe.directory` é decisão do usuário.
   - Saída 3 → o projeto **versiona** comandos ou skills do pipeline
     (linhas `BLOCKED`). Nada foi alterado. Mostre a lista e pergunte se pode
     removê-los da pasta de trabalho (a remoção aparece no `git status` e
     quem commita é o usuário). Só com o sim, use `--remove-tracked` nos
     passos 1 e 2. Outras pessoas do time podem depender desses arquivos:
     diga isso na pergunta.
   - Aviso de comandos globais ausentes → peça para rodar o `install.sh` ou
     `install.ps1` de `~/agentes-pipeline` neste perfil e pare.
2. Mostre o resumo por tipo de decisão (não a lista inteira) e rode de
   verdade: `bash ~/agentes-pipeline/scripts/migrate-project.sh .`
   Saída 1 aqui = falhou no meio. Nenhum original sai antes de as regras
   dele estarem gravadas: mostre o erro, resolva a causa e rode de novo.
3. Relate em poucas linhas:
   - totais e o caminho do backup;
   - `TO_ADJUST`: que regras viraram ajuste;
   - `ADJUST_TRACKED`: persona versionada que ficou no lugar, com as regras
     dela copiadas para o ajuste (é o ajuste que vale);
   - `KEEP_NEWER`: havia o mesmo dado em `./agentes` e em `./.agents`; ficou o
     de `./.agents` e o outro está no backup;
   - `LEFTOVER`: não deu para apagar; pode ser apagado à mão;
   - `KEEP_LOCAL`: agentes que continuam com cópia própria e o comando
     `/orquestrador-atualizar <PERSONA>` para trazer a versão nova;
   - `KEEP_SKILL` e `REMOVE_CUSTOMIZED`: o que tinha mudança própria (no
     segundo caso, ela ficou só no backup);
   - `STALE_BLOCK AGENTS.md`: o `AGENTS.md` (versionado ou com os marcadores
     quebrados) ainda tem o bloco
     antigo do pipeline, entre os marcadores `agentes-pipeline`; pode ser
     apagado à mão, porque o bloco agora é global.

## Adapters por projeto (só se o usuário pedir `--ai`)

O global já cobre as quatro engines. A exceção é a regra de código em inglês
do Cursor, que não tem forma global em arquivo: com `--ai cursor`, copie
`~/agentes-pipeline/cursor/rules/coding-standards.mdc` para
`./.cursor/rules/`. Com `--ai codex`, para um time que quer o bloco no
repositório, rode `bash ~/agentes-pipeline/scripts/agents-md-block.sh apply
./AGENTS.md ~/agentes-pipeline/codex/AGENTS-block.md` e diga que o
`AGENTS.md` mudou.
