---
name: orquestrador-refinamento
description: Refinamento autônomo — recebe a instrução pronta de uma plataforma (card, canais de pergunta e entrega, fechamento), refina sem parar no chat, registra as dúvidas no card e encerra com uma linha STATUS= legível por máquina. Suporta vários cards em paralelo. Gatilho sempre manual, nunca automático.
---

# orquestrador-refinamento

Dispatcher fino. As instruções deste comando não vivem aqui: elas estão em
`.claude/commands/orquestrador-refinamento.md`, na raiz deste projeto — instalado pelo
`init-project` para qualquer IA e fonte única, compartilhada por todas.

Invocação explícita apenas: `agents/openai.yaml` desta skill declara
`policy.allow_implicit_invocation: false`, então ela nunca é injetada no
contexto por relevância. Só roda quando chamada por `$orquestrador-refinamento`.

## O que fazer

1. Leia integralmente `.claude/commands/orquestrador-refinamento.md`. Ignore o frontmatter YAML
   (`description`, `argument-hint`, `model`): é metadado do Claude Code.
   Pelo mesmo motivo, onde o corpo mandar passar `model: "haiku"`,
   `"sonnet"`, `"opus"` ou `claude-*` a um subagente, não passe: leia
   como nível de esforço e deixe o subagente no modelo desta sessão
   (`.agents/MODELOS.md`, "Fora do Claude Code"). Nunca troque de provedor
   por conta própria; só a escolha do usuário muda o modelo
   (`.agents/MODELOS.md`, "Escolha do usuário (passo Modelos)").
2. Siga as instruções do corpo desse arquivo, tratando cada `$ARGUMENTS`
   como o texto que o usuário passou junto com a invocação (vazio se ele não
   passou nada).
3. Onde o arquivo citar um comando do Claude Code (`/orquestrador`,
   `/init-project`, `/orquestrador-refinamento` …), o equivalente aqui é a skill de mesmo nome
   invocada com `$` (`$orquestrador`, `$init-project`, `$orquestrador-refinamento` …).

Se `.claude/commands/orquestrador-refinamento.md` não existir, pare e reporte: o pipeline ainda
não foi instalado (ou está desatualizado) neste projeto (rode `$init-project`
antes).
