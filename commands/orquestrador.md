---
description: Aciona o pipeline multi-agente completo do Orquestrador para uma solicitação de desenvolvimento.
argument-hint: [descrição da tarefa]
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Leia integralmente `~/agentes-pipeline/agentes/ORQUESTRADOR.md` (núcleo) e `~/agentes-pipeline/agentes/PIPELINE.md`
e assuma a persona Orquestrador para a seguinte solicitação:

$ARGUMENTS

Os documentos sob demanda (`~/agentes-pipeline/agentes/TIME-DESIGN-FLOW.md`,
`~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md`, `~/agentes-pipeline/agentes/QUADRO.md`,
`~/agentes-pipeline/agentes/APRENDIZADOS.md`, `~/agentes-pipeline/agentes/TEMPLATES.md`, `~/agentes-pipeline/agentes/MODELOS.md`) só
são lidos quando `ORQUESTRADOR.md` mandar — não os carregue antecipadamente.

Antes do assistente de configuração (um passo por vez):
- Se existir `.agents/CONTEXTO.md`, leia e use como pano de fundo (nunca leia o
  `CONTEXTO.md` de outro projeto).
- Se existir `.agents/TEAM.md`, use como pré-seleção do passo "Time" em vez
  da recomendação padrão descrita em `ORQUESTRADOR.md`.
- Se `$ARGUMENTS` for o id de um cartão do quadro (`AAAAMMDD-<slug>`), é
  uma tarefa já refinada: siga `~/agentes-pipeline/agentes/REFINAMENTO-FLOW.md`, "Pegar uma
  tarefa já refinada".

Siga a mecânica de disparo de subagentes descrita em `ORQUESTRADOR.md`:
persona e artefatos por caminho, `model` explícito conforme
`~/agentes-pipeline/agentes/MODELOS.md`, saídas gravadas em `.agents/.pipeline-run/`.
