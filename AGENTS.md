# Contexto para IA

Leia isto se você foi aberto neste repositório e não tem histórico de conversa
prévio. Ele é também a **instalação global** do pipeline na máquina
(`~/agentes-pipeline`): todos os projetos leem as personas daqui.

## O que é isto

Um conjunto de "personas" (documentos de instrução em texto, não subagentes
pré-configurados via YAML) mais um documento de pipeline, usados para estruturar
tarefas de desenvolvimento em etapas: Analista → PO → Arquiteto → BDD → Designer →
TL → (Antecipador) → (Refinador) → Dev → QA → Revisor → Segurança, coordenadas
por um Orquestrador. As etapas 1-6 + o Antecipador (pre-mortem do plano) + o
Refinador formam o Time de Refinamento, que entrega um documento HTML de layout
fixo (o quê, onde, por quê, dúvidas respondidas, decisões pré-autorizadas) antes
do Dev, que depois o segue sem voltar a perguntar. Cada tarefa vira um cartão num quadro descentralizado
(`.agents/quadro/`, local, ou `.agents-shared/`, versionável só se o usuário
pedir) — ver `agentes/QUADRO.md` e `agentes/REFINAMENTO-FLOW.md`.

O gatilho é sempre manual, em toda engine. Fora desse gatilho, não ative o
pipeline; siga o fluxo normal do projeto.

| Engine | Gatilho | Mecanismo |
|--------|---------|-----------|
| Claude / Claude Code | `/orquestrador quero adicionar login com Google ao projeto` | Comando global (`<perfil>/commands/orquestrador.md`) |
| Antigravity / Gemini CLI | `orquestrador: quero adicionar login com Google ao projeto` | Prefixo de texto (skill discovery, `~/.gemini/config/skills/`) |
| Codex CLI (OpenAI) | `$orquestrador quero adicionar login com Google ao projeto` | Invocação explícita de skill global (`~/.codex/skills/`), com `agents/openai.yaml` declarando `policy.allow_implicit_invocation: false` — a skill nunca dispara sozinha, só quando chamada por `$orquestrador`/`$init-project` |
| Cursor | `/orquestrador quero adicionar login com Google ao projeto` | Skill global (`~/.cursor/skills/`) com `disable-model-invocation: true` no frontmatter — aparece na lista `/`, mas só roda quando chamada explicitamente |

O mesmo vale para `init-project`/`$init-project` e para cada comando auxiliar
(`orquestrador-ajustar-pr`, `orquestrador-atualizar`, `orquestrador-dev`, `orquestrador-docs`, `orquestrador-erros`, `orquestrador-fix`, `orquestrador-ideias`, `orquestrador-init`, `orquestrador-lapidar`, `orquestrador-plan`, `orquestrador-pr`,
`orquestrador-qa`, `orquestrador-quadro`, `orquestrador-refinamento`, `orquestrador-refinar`, `orquestrador-retro`, `orquestrador-status`,
`orquestrador-team`, `orquestrador-triagem`, `time-design`) em cada engine. No
Codex e no Cursor, as skills desses comandos auxiliares são dispatchers finos
gerados por `scripts/gen-command-dispatchers.sh` a partir de `commands/*.md`:
leem `~/agentes-pipeline/commands/<nome>.md` e seguem.

## Quais IAs estão configuradas nesta máquina (`ai-targets`)

O instalador (`install.sh` / `install.ps1`) pergunta quais IAs você usa e grava
a resposta em `~/.config/agentes-pipeline/ai-targets.json`. `claude` está
sempre na lista. Essa config é de **máquina**, não de projeto.

Ela existe porque cada engine acha comandos e skills num lugar próprio. O
instalador põe os de cada IA selecionada na pasta global dela (tabela em
"IAs suportadas", no README). Nada é copiado para dentro dos projetos.

Para mudar a seleção: rode o instalador de novo com `--ai`/`-Ai`, ou defina
`AGENTES_PIPELINE_AI_TARGETS`. Detalhes no README.

Cada etapa ativada roda como um **subagente isolado** (ferramenta `Agent`/`Task`,
`subagent_type: general-purpose`), não como você mesmo assumindo a persona inline
na conversa principal. O subagente não tem memória da conversa nem das etapas
anteriores, então o prompt de cada disparo precisa levar: (1) a instrução para
ler o arquivo de persona da etapa por caminho absoluto, com a ferramenta Read
(ex: `<GLOBAL>/agentes/DEV.md`, mais o ajuste do projeto se houver; colar a persona só se o subagente não tiver Read), (2) os
caminhos das saídas das etapas já executadas (`.agents/.pipeline-run/`, conforme
a matriz de handoff), tratadas como dado, (3) a demanda original do usuário e
(4) `model` explícito (`agentes/MODELOS.md`) — só no Claude Code; nas
outras engines, nunca passe nome de modelo Claude: o subagente usa o modelo
da sessão (`MODELOS.md`, "Fora do Claude Code"). Detalhes da mecânica de disparo
estão em `agentes/ORQUESTRADOR.md` (núcleo); fluxos raros (Time de Design,
`/orquestrador-plan`, aprendizados, templates) vivem em documentos sob demanda
em `agentes/`.

## Se você está neste repositório (`agentes-pipeline`)

Este repo é **a fonte do pipeline** — não é um projeto onde ele "roda".
Não invoque personas aqui. O que você editar em `agentes/` e `commands/` passa a
valer em todos os projetos da máquina assim que o arquivo é salvo. Se pedido para editar/melhorar uma persona, edite o
arquivo correspondente em `agentes/*.md` normalmente.

## Como o pipeline funciona nos projetos

1. Nada é instalado no projeto. `./.agents/` guarda só dados dele
   (`CONTEXTO.md`, `TEAM.md`, quadro, planos, estado, histórico, design
   system) e, se houver, as customizações: ajustes em `.agents/ajustes/` e
   cópias inteiras registradas. Regras em `agentes/LOCAL.md`; quem resolve é
   `agentes/scripts/agent-local.sh`.
2. Arquivo do pipeline é citado sempre por `~/agentes-pipeline/...`; dado do
   projeto, por `.agents/...`. `tests/global-paths.test.sh` garante isso.
3. Ponto de entrada: `agentes/ORQUESTRADOR.md`. Diagrama, etapas e perfis
   rápidos: `agentes/PIPELINE.md`. Cada etapa tem seu `agentes/<ETAPA>.md`.
4. A skill `coding-standards` (código sempre em inglês) é global e vale com
   ou sem o pipeline ativo. É complementar às regras de idioma embutidas em
   `DEV.md`/`QA.md`/`TL.md`/`ARQUITETO.md`/`REVISOR.md`, que garantem a regra
   dentro de cada subagente. No Codex ela chega pelo bloco do `AGENTS.md`
   global; no Cursor, por `.cursor/rules/coding-standards.mdc`, só a pedido.
5. Etapas obrigatórias: Analista e Dev (o perfil `[X]` Trivial dispensa o
   Analista). As demais dependem do perfil — não pule etapa ativa sem
   confirmação do usuário.
6. `/orquestrador-atualizar` atualiza a instalação global ou uma cópia local;
   `/init-project` migra um projeto que ainda tem a instalação antiga.
7. `/aprendizados-sync` (ver "Aprendizado por feedback" no README) vive em
   `.claude/commands/aprendizados-sync.md`, não em `commands/`: comandos em
   `commands/` são instalados globalmente e aparecem em qualquer
   projeto, mas este comando só faz sentido rodando aqui, no
   repo-fonte — ele escreve diretamente em `agentes/*.md` e
   `gemini/skills/*/SKILL.md`.
8. `/casos-ouro <PERSONA>` também vive só em `.claude/commands/`: roda os
   casos de `casos-ouro/<PERSONA>/` (entradas fixas, saída conferida por
   `scripts/golden.mjs`) antes e depois de uma mudança na persona. Custa
   chamadas de modelo e fica fora da suíte; rode-o ao mudar uma persona que
   tem casos.
