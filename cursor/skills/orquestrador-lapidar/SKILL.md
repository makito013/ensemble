---
name: orquestrador-lapidar
description: Lapidação autônoma de uma ideia sua — quatro vozes a criticam sem se ver, um mediador escreve versões melhores e o conselho vota às cegas, com a versão original na disputa. Mostra a maior discordância e leva as perguntas para o card. Não desenvolve nada; encerra com uma linha STATUS=. Gatilho sempre manual, nunca automático.
disable-model-invocation: true
---

# orquestrador-lapidar

Dispatcher fino. As instruções deste comando não vivem aqui: elas estão em
`~/agentes-pipeline/commands/orquestrador-lapidar.md`, na instalação global da máquina —
fonte única, compartilhada por todas as IAs e todos os projetos.

`disable-model-invocation: true` no frontmatter é intencional: esta skill nunca
dispara sozinha por relevância de contexto. Ela aparece na lista de `/` e só
roda quando o usuário a chama pelo nome (`/orquestrador-lapidar`).

## O que fazer

1. Leia integralmente `~/agentes-pipeline/commands/orquestrador-lapidar.md`. Ignore o frontmatter YAML
   (`description`, `argument-hint`, `model`): é metadado do Claude Code.
   Pelo mesmo motivo, onde o corpo mandar passar `model: "haiku"`,
   `"sonnet"`, `"opus"`, `"fable"` ou `claude-*` a um subagente, não passe: leia
   como nível de esforço e deixe o subagente no modelo desta sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code"). Nunca troque de provedor
   por conta própria; só um modelo que o usuário pedir pelo nome muda isso
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Quem decide o modelo").
2. Siga as instruções do corpo desse arquivo, tratando cada `$ARGUMENTS`
   como o texto que o usuário passou junto com o comando (vazio se ele não
   passou nada).
3. Onde o arquivo citar outro comando (`/orquestrador`, `/init-project` …),
   o equivalente aqui é a skill de mesmo nome na lista de `/`.

Se `~/agentes-pipeline/commands/orquestrador-lapidar.md` não existir, pare e reporte: a
instalação global está ausente ou desatualizada nesta máquina (rode o
`install.sh` do repositório do pipeline).
