---
name: orquestrador
description: Aciona o pipeline multi-agente completo do Orquestrador para uma solicitação de desenvolvimento. Gatilho sempre manual, nunca automático.
---

# orquestrador

Dispatcher fino. As instruções da persona não vivem aqui: elas estão em
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` e `~/agentes-pipeline/agentes/PIPELINE.md` (instalação global da máquina) —
fonte única, compartilhada por todas as IAs.

Invocação explícita apenas: `agents/openai.yaml` desta skill declara
`policy.allow_implicit_invocation: false`, então ela nunca é injetada no
contexto por relevância. Só roda quando chamada por `$orquestrador`.

## O que fazer

1. Leia integralmente `~/agentes-pipeline/agentes/ORQUESTRADOR.md` e `~/agentes-pipeline/agentes/PIPELINE.md`.
2. Assuma a persona Orquestrador para a solicitação que o usuário passou junto
   com a invocação.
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
