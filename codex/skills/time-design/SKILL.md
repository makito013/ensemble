---
name: time-design
description: Inicia uma sessão standalone do Time de Design (UX/UI), fora de qualquer pipeline principal em andamento. Gatilho sempre manual, nunca automático.
---

# time-design

Dispatcher fino. As instruções deste comando não vivem aqui: elas estão em
`~/agentes-pipeline/commands/time-design.md`, na instalação global da máquina —
fonte única, compartilhada por todas as IAs e todos os projetos.

Invocação explícita apenas: `agents/openai.yaml` desta skill declara
`policy.allow_implicit_invocation: false`, então ela nunca é injetada no
contexto por relevância. Só roda quando chamada por `$time-design`.

## O que fazer

1. Leia integralmente `~/agentes-pipeline/commands/time-design.md`. Ignore o frontmatter YAML
   (`description`, `argument-hint`, `model`): é metadado do Claude Code.
   Pelo mesmo motivo, onde o corpo mandar passar `model: "haiku"`,
   `"sonnet"`, `"opus"`, `"fable"` ou `claude-*` a um subagente, não passe: leia
   como nível de esforço e deixe o subagente no modelo desta sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code"). Nunca troque de provedor
   por conta própria; só um modelo que o usuário pedir pelo nome muda isso
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Quem decide o modelo").
2. Siga as instruções do corpo desse arquivo, tratando cada `$ARGUMENTS`
   como o texto que o usuário passou junto com a invocação (vazio se ele não
   passou nada).
3. Onde o arquivo citar um comando do Claude Code (`/orquestrador`,
   `/init-project`, `/time-design` …), o equivalente aqui é a skill de mesmo nome
   invocada com `$` (`$orquestrador`, `$init-project`, `$time-design` …).

Se `~/agentes-pipeline/commands/time-design.md` não existir, pare e reporte: a
instalação global está ausente ou desatualizada nesta máquina (rode o
`install.sh` do repositório do pipeline).
