---
name: orquestrador
description: Aciona o pipeline multi-agente completo do Orquestrador para uma solicitação de desenvolvimento. Gatilho sempre manual, nunca automático.
disable-model-invocation: true
---

# orquestrador

Dispatcher fino. As instruções da persona não vivem aqui: elas estão em
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` e `~/agentes-pipeline/agentes/PIPELINE.md` (instalação global da máquina) —
fonte única, compartilhada por todas as IAs.

`disable-model-invocation: true` no frontmatter é intencional: esta skill nunca
dispara sozinha por relevância de contexto. Ela aparece na lista de `/` e só
roda quando o usuário a chama pelo nome.

## O que fazer

1. Leia integralmente `~/agentes-pipeline/agentes/ORQUESTRADOR.md` e `~/agentes-pipeline/agentes/PIPELINE.md`.
2. Assuma a persona Orquestrador para a solicitação que o usuário passou junto
   com o comando.
3. Antes de apresentar o menu de etapas:
   - se existir `.agents/CONTEXTO.md`, leia e use como pano de fundo (nunca
     leia o `CONTEXTO.md` de outro projeto);
   - se existir `.agents/TEAM.md`, use como pré-seleção padrão do menu em vez
     do padrão fixo descrito em `ORQUESTRADOR.md`.
4. Siga a mecânica de disparo de subagentes descrita em `ORQUESTRADOR.md`
   (persona e artefatos por caminho, realimentação de contexto e a escolha
   de modelo em `~/agentes-pipeline/agentes/MODELOS.md`). Os demais documentos sob demanda só
   quando `ORQUESTRADOR.md` mandar.
5. **Modelo:** você não está no Claude Code. Onde qualquer arquivo mandar
   passar `model: "haiku"`, `"sonnet"`, `"opus"` ou `claude-*`, não passe:
   leia como nível de esforço e deixe o subagente no modelo desta sessão
   (`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code"). Nunca troque de provedor
   por conta própria. Exceção: a escolha do usuário no passo "Modelos"
   ("superior" = o mais forte da mesma família do modelo da sessão; um
   modelo pedido pelo nome é tentado mesmo sendo de outro provedor) —
   `~/agentes-pipeline/agentes/MODELOS.md`, "Escolha do usuário (passo Modelos)".

Se `~/agentes-pipeline/agentes/ORQUESTRADOR.md` não existir, pare e reporte: o pipeline
ainda não foi instalado nesta máquina (rode o `install.sh` do repositório).
