## Pipeline multi-agente

Esta máquina tem o pipeline multi-agente instalado em `~/agentes-pipeline/` (Analista →
PO → Arquiteto → BDD → Designer → TL → Dev → QA → Revisor → Segurança,
coordenados por um Orquestrador). Ele vale em qualquer projeto, sem instalar
nada; em cada projeto, `./.agents/` guarda só os dados dele (contexto, time,
quadro, planos, estado).

**O gatilho é sempre manual.** Sem ele, ignore o pipeline e siga o fluxo normal
do projeto — mesmo quando o pedido for de feature, bug fix ou refatoração.

No Codex, acione por invocação explícita da skill:

> `$orquestrador quero adicionar login com Google ao projeto`

As skills ficam em `~/.codex/skills/` — `orquestrador`,
`init-project` e uma por comando auxiliar (`orquestrador-ajustar-pr`,
`orquestrador-atualizar`, `orquestrador-dev`, `orquestrador-docs`, `orquestrador-erros`, `orquestrador-fix`,
`orquestrador-ideias`, `orquestrador-init`, `orquestrador-lapidar`, `orquestrador-plan`, `orquestrador-pr`,
`orquestrador-qa`, `orquestrador-quadro`, `orquestrador-refinamento`, `orquestrador-refinar`, `orquestrador-retro`, `orquestrador-status`,
`orquestrador-team`, `orquestrador-triagem`, `time-design`) — e todas declaram
`policy.allow_implicit_invocation: false` em `agents/openai.yaml`: nunca entram
no contexto sozinhas, só quando chamadas por `$<nome>` (ex.: `$orquestrador`,
`$orquestrador-status`). Se essas skills não existirem, leia
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` direto e assuma a persona a partir dele.

**Modelo dos subagentes:** os arquivos do pipeline citam `haiku`, `sonnet`,
`opus` e `claude-*` porque também servem ao Claude Code. Aqui, nunca passe
esses nomes a um subagente nem troque de provedor por conta própria: o
subagente usa o modelo desta sessão
(`~/agentes-pipeline/agentes/MODELOS.md`, "Fora do Claude Code"). Só a escolha do usuário muda isso — "superior" é o mais forte da
mesma família do modelo da sessão; um modelo pedido pelo nome é tentado
mesmo sendo de outro provedor (`MODELOS.md`, "Escolha do usuário").

Documentos de referência (leia sob demanda, não de antemão):

- `~/agentes-pipeline/agentes/ORQUESTRADOR.md` — ponto de entrada, menu de etapas e mecânica de
  disparo de subagentes
- `~/agentes-pipeline/agentes/PIPELINE.md` — diagrama, tabela de etapas e perfis rápidos
- `~/agentes-pipeline/agentes/<PERSONA>.md` — instruções de cada etapa individual

## Padrão de código (sempre ativo, com ou sem o pipeline)

Diferente do pipeline acima, esta regra não depende de gatilho: vale para
qualquer código escrito, em qualquer projeto. Mesma regra da skill
`coding-standards` instalada para o Claude Code.

All code artifacts are always written in English, regardless of the
conversation language:

- Variable, function, class, method, file, and folder names
- Code comments
- Database tables, columns, indexes, and schema names
- Config keys, API routes/endpoints, event names
- Commit messages and branch names
- Test names (`describe`/`it`/`test`, fixtures, mocks)

**Stays in the user's language:** communication with the user (chat replies,
PR/report summaries) and end-user-facing strings (UI copy, displayed error
messages) when the product targets a non-English-speaking audience — that's a
product/i18n decision, not a coding convention.

**Legacy code already in Portuguese:** keep local consistency and flag the
inconsistency to the user instead of mass-migrating it on your own
initiative — that's a refactor outside the scope of most tasks unless asked
for explicitly.
