---
name: orquestrador-ajustar-pr
description: Ajuste autônomo de PR — lê os comentários de revisão pendentes e a CI que falhou, aplica as correções na branch do PR, responde cada comentário e encerra com uma linha STATUS=. Só obedece a quem é do repositório; nunca faz merge. Gatilho sempre manual, nunca automático.
---

# orquestrador-ajustar-pr

Dispatcher fino. As instruções deste comando não vivem aqui: elas estão em
`~/agentes-pipeline/commands/orquestrador-ajustar-pr.md`, na instalação global da máquina —
fonte única, compartilhada por todas as IAs e todos os projetos.

Invocação explícita apenas: `agents/openai.yaml` desta skill declara
`policy.allow_implicit_invocation: false`, então ela nunca é injetada no
contexto por relevância. Só roda quando chamada por `$orquestrador-ajustar-pr`.

## O que fazer

1. Leia integralmente `~/agentes-pipeline/commands/orquestrador-ajustar-pr.md`. Ignore o frontmatter YAML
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
   `/init-project`, `/orquestrador-ajustar-pr` …), o equivalente aqui é a skill de mesmo nome
   invocada com `$` (`$orquestrador`, `$init-project`, `$orquestrador-ajustar-pr` …).

Se `~/agentes-pipeline/commands/orquestrador-ajustar-pr.md` não existir, pare e reporte: a
instalação global está ausente ou desatualizada nesta máquina (rode o
`install.sh` do repositório do pipeline).
