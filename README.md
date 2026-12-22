# Ensemble

> Nome interno do projeto / pasta local esperada pelos scripts de instalação:
> `agentes-pipeline` (não precisa bater com o nome do repositório no GitHub —
> veja o passo de clone abaixo).

Fonte-da-verdade portátil do pipeline de desenvolvimento multi-agente com **13 agentes**:
Orquestrador, Analista, PO, Arquiteto, BDD, Designer, TL, Antecipador, Refinador, Dev, QA, Revisor e Segurança.

Este repositório é a **única cópia canônica** do pipeline — disponível em dois formatos,
um para cada ferramenta de IA:

| Pasta | Para | Formato |
|-------|------|---------|
| `agentes/` | Claude / Claude Code | `.md` planos por agente |
| `gemini/skills/` | **Antigravity (Gemini CLI)** | `SKILL.md` com frontmatter YAML |

> ⚠️ **Antes de usar:** cada ferramenta precisa do seu plugin **Superpowers** instalado.
> Veja a seção [Pré-requisitos por ferramenta](#pré-requisitos-por-ferramenta) abaixo.

## Setup — usuário novo (Claude Code)

Se você acabou de receber este repositório e usa Claude Code, estes são os
**únicos passos** necessários para sair do zero funcionando. Rode nesta
ordem:

```bash
# 1. Clone o repositório (qualquer pasta — não precisa mais ser um path fixo)
git clone <url-deste-repo> ~/agentes-pipeline
cd ~/agentes-pipeline

# 2. Rode o instalador da sua plataforma. Ele pergunta quais IAs você usa
#    nesta máquina, linka o repo em ~/agentes-pipeline (se você clonou em
#    outro lugar), instala os comandos e skills globais de cada IA e deixa
#    pronto o plugin Superpowers-Antigravity (só se você selecionar
#    Antigravity).
./install.sh          # Mac/Linux
.\install.ps1          # Windows (PowerShell)

# 3. Instale o plugin Superpowers do Claude Code (dentro do Claude Code —
#    não dá pra automatizar isso via shell)
/plugin install superpowers@claude-plugins-official

# 4. Abra qualquer projeto e use. Não há nada a instalar nele.
cd /caminho/do/seu/projeto
/orquestrador quero adicionar autenticação JWT ao projeto
```

> Se `.\install.ps1` falhar com erro de política de execução, rode
> `powershell -ExecutionPolicy Bypass -File .\install.ps1` em vez disso.

Pronto. As personas, os fluxos, os scripts e os comandos existem **uma vez só
na máquina** e valem em qualquer pasta. No projeto fica apenas o que é dele,
em `./.agents/`, criada na primeira vez que for preciso e mantida fora do git
por `.git/info/exclude` — nenhum arquivo versionado do projeto é alterado.
Veja [O que é global e o que fica no projeto](#o-que-é-global-e-o-que-fica-no-projeto).

Tem projetos com a instalação antiga (cópias dentro de cada um)? Rode
`/init-project` neles uma vez: [Migrando a instalação
antiga](#migrando-a-instalação-antiga).

Já rodou o instalador antes e só quer confirmar que os links continuam
corretos? Rode `./install.sh` ou `.\install.ps1` de novo — é seguro, não
duplica nada, só reporta o que já está certo. Se você mover a pasta do
repo depois de instalado, o link antigo fica quebrado — apague
`~/agentes-pipeline` (e o link do skill, se também tiver mudado de perfil)
antes de rodar o instalador de novo.

Usa mais de um perfil de configuração do Claude Code na mesma máquina (ex.:
`~/.claude-work`, além do `~/.claude` padrão — veja
[`claude/continuidade/`](claude/continuidade/README.md))? Rode o instalador
de novo passando `--target`/`-Target` pra cada perfil adicional:

```bash
./install.sh --target ~/.claude-work          # Mac/Linux
.\install.ps1 -Target ~/.claude-work           # Windows (PowerShell)
```

Usa Antigravity/Gemini CLI em vez de Claude Code? Veja também
[Pré-requisitos por ferramenta](#pré-requisitos-por-ferramenta) abaixo.

### Quais IAs você usa (`--ai`)

Na primeira execução o instalador mostra um menu perguntando quais IAs você
usa nesta máquina:

```
Quais IAs você usa nesta máquina?
  [x] 1) Claude Code               (sempre instalado)
  [ ] 2) Antigravity / Gemini CLI
  [ ] 3) Codex CLI (OpenAI)
  [ ] 4) Cursor
```

Claude Code está sempre incluído e não pode ser desmarcado. A resposta fica
gravada em `~/.config/agentes-pipeline/ai-targets.json` e é reusada nas
execuções seguintes, então rodar o instalador de novo não repete a pergunta se
você só apertar Enter.

Para responder sem menu (scripts, CI, Dockerfile), use a flag ou a variável de
ambiente. As duas aceitam a lista separada por vírgula, em qualquer ordem, e
sempre substituem a seleção anterior por inteiro:

```bash
./install.sh --ai antigravity,cursor          # Mac/Linux
.\install.ps1 -Ai antigravity,cursor           # Windows (PowerShell)

AGENTES_PIPELINE_AI_TARGETS=claude,codex ./install.sh
```

A precedência é `--ai`/`-Ai` > `AGENTES_PIPELINE_AI_TARGETS` > menu interativo >
config já gravada. Um id desconhecido em `--ai` ou na variável de ambiente é
erro de uso (exit code 2) e nada é gravado.

**Quando não há terminal** (stdin redirecionado, pipe, CI), o instalador não
trava esperando resposta: ele usa a config gravada, ou `claude` se não houver
nenhuma, e avisa:

```
AVISO: stdin não é um terminal — usando seleção de IAs: claude (mude com --ai ou AGENTES_PIPELINE_AI_TARGETS)
```

Essa seleção decide o que o instalador faz por conta própria (o plugin
Superpowers-Antigravity só é clonado se `antigravity` estiver selecionado) e em
quais IAs os comandos e skills globais são instalados. Os do Claude entram
sempre. Detalhes de
cada adapter na seção [IAs suportadas](#ias-suportadas) abaixo.

## IAs suportadas

O instalador oferece 4 IAs para seleção (ver [Quais IAs você usa
(`--ai`)](#quais-ias-você-usa---ai) acima). `claude` está sempre incluído;
`antigravity`, `codex` e `cursor` são opcionais. Quando uma IA está
selecionada, o instalador deixa os comandos e skills dela na pasta **global** da
engine:

| IA | O que é instalado | Onde (na máquina) |
|----|-------------------|-------------------|
| Claude | Um comando por arquivo de `commands/` + skills `init-project` e `coding-standards` | `<perfil>/commands/`, `<perfil>/skills/` |
| Antigravity / Gemini CLI | Uma skill por pasta de `gemini/skills/` | `~/.gemini/config/skills/` |
| Codex CLI (OpenAI) | Uma skill por pasta de `codex/skills/` + bloco delimitado de `codex/AGENTS-block.md` (via `scripts/agents-md-block.sh`) | `~/.codex/skills/`, `~/.codex/AGENTS.md` |
| Cursor | Uma skill por pasta de `cursor/skills/` | `~/.cursor/skills/` |

Skills são links para este repositório. Comandos do Claude são links de
arquivo; onde o Windows não permite criá-los (sem modo desenvolvedor), o
instalador grava uma **ponte**: um arquivo pequeno que manda ler o comando
real. A ponte não envelhece; só é preciso rodar o instalador de novo quando
nasce um comando ou skill — `/orquestrador-atualizar` avisa. Um comando ou
skill **seu** com o mesmo nome nunca é sobrescrito.

**`coding-standards` em toda engine:** a regra de código sempre em inglês é
a única coisa sempre ativa (não depende de gatilho, diferente do pipeline).
Ela vale em **todo projeto** aberto nesta máquina: Claude e Antigravity a
recebem como skill global; Codex, como seção do bloco no `AGENTS.md` global.
O Cursor não tem regra global em arquivo: rode `/init-project --ai cursor`
no projeto em que quiser `.cursor/rules/coding-standards.mdc`. `tests/engine-parity.test.sh` garante que o texto da
regra é o mesmo nas quatro.

> ⚠️ **Codex e `~/.codex/config.toml`:** o próprio Codex CLI grava
> automaticamente `trust_level` (por path de projeto) em
> `~/.codex/config.toml` do usuário, na primeira execução em cada projeto
> novo. Isso é comportamento nativo do Codex, não deste instalador nem do
> `/init-project` — mas vale saber que a primeira execução em projeto novo
> toca esse arquivo.

**Cobertura de comandos:** Codex e Cursor têm uma skill para cada comando do
lado Claude — `orquestrador`, `init-project`, `orquestrador-ajustar-pr`,
`orquestrador-atualizar`, `orquestrador-dev`, `orquestrador-docs`, `orquestrador-erros`, `orquestrador-fix`,
`orquestrador-ideias`, `orquestrador-init`, `orquestrador-lapidar`, `orquestrador-plan`, `orquestrador-pr`,
`orquestrador-qa`, `orquestrador-quadro`, `orquestrador-refinamento`, `orquestrador-refinar`, `orquestrador-retro`, `orquestrador-status`,
`orquestrador-team`, `orquestrador-triagem` e `time-design` —, todas só por
invocação explícita (`$<nome>` no Codex, `/<nome>` no Cursor). Exceto
`orquestrador` e `init-project` (escritas à mão), elas são dispatchers finos
gerados por `scripts/gen-command-dispatchers.sh` a partir de `commands/*.md`:
leem `~/agentes-pipeline/commands/<nome>.md` e seguem. Depois de
criar ou renomear um comando, rode
`bash scripts/gen-command-dispatchers.sh generate` (o teste
`scripts/gen-command-dispatchers.test.sh` falha se esquecer).
`aprendizados-sync` e `casos-ouro` ficam de fora de propósito: só rodam no
repo-fonte.

## Estrutura

```
agentes-pipeline/
├── README.md               ← este arquivo
├── AGENTS.md               ← contexto para IA sem histórico de conversa
├── install.sh              ← instalador de máquina (Mac/Linux)
├── install.ps1             ← instalador de máquina (Windows)
├── install.test.sh         ← teste automatizado de install.sh
│
├── agentes/                ← personas e fluxos, lidos daqui por todos os projetos
│   ├── ANALISTA.md
│   ├── ANTECIPADOR.md      ← pre-mortem do plano (Time de Refinamento)
│   ├── ARQUITETO.md
│   ├── BDD.md
│   ├── CONSELHEIRO.md, MEDIADOR.md   ← conselho de ideias
│   ├── TRIADOR.md, CURADOR.md, DOCUMENTADOR.md   ← triagem, retrospectiva e documentação
│   ├── DESIGNER.md
│   ├── DIAGNOSTICADOR.md
│   ├── DEV.md
│   ├── ORQUESTRADOR.md     ← núcleo, carregado a cada /orquestrador
│   ├── PIPELINE.md         ← núcleo
│   ├── REFINADOR.md        ← fecha o Time de Refinamento
│   ├── MODELOS.md, TIME-DESIGN-FLOW.md, PLAN-FLOW.md,
│   │   REFINAMENTO-FLOW.md, QUADRO.md, AUTONOMO.md,
│   │   DESENVOLVIMENTO-FLOW.md, ERROS-FLOW.md, CONSELHO-FLOW.md,
│   │   TRIAGEM-FLOW.md, RETRO-FLOW.md, DOCS-FLOW.md,
│   │   APRENDIZADOS.md, TEMPLATES.md, LOCAL.md   ← documentos lidos só sob demanda
│   ├── scripts/            ← agent-local.sh (o que o projeto customiza),
│   │                         detect-projects.sh, pipeline-status.sh,
│   │                         review-input.sh, design-snapshot.mjs,
│   │                         card-worktree.sh, verify.sh, verdict.sh,
│   │                         pr-feedback.mjs (do cartão ao PR),
│   │                         log-digest.mjs (erros dos logs), council.mjs (votação),
│   │                         json-registry.mjs (registros compartilhados),
│   │                         triage.mjs (rota do card), retro.mjs (aprendizados),
│   │                         docs-sync.mjs (documentação e CONTEXTO.md),
│   │                         board.sh (quadro), render-refinement.mjs +
│   │                         refinement-template.html (documento fixo)
│   ├── PO.md
│   ├── QA.md
│   ├── QA-NAVEGADOR.md
│   ├── REVISOR.md
│   ├── SEGURANCA.md
│   └── TL.md
│
├── commands/               ← comandos do Claude Code (globais)
├── claude/                 ← skill pessoal do Claude Code
│   └── skills/
│       └── init-project/SKILL.md   ← migra projetos com a instalação antiga
│
├── skills/                 ← skill global do Claude Code
│   └── coding-standards/SKILL.md
│
├── codex/                  ← adapter Codex: AGENTS-block.md + skills/ (dispatchers)
├── cursor/                 ← adapter Cursor: skills/ (dispatchers) + rules/coding-standards.mdc
├── scripts/                ← read-ai-targets.sh, agents-md-block.sh,
│                             gen-command-dispatchers.sh, gen-claude-bridges.sh,
│                             update-global.sh, migrate-project.sh,
│                             rewrite-pipeline-paths.sh
│
├── casos-ouro/             ← entradas fixas por persona, para /casos-ouro (só no repo-fonte)
├── tests/                  ← suítes *.test.sh + run-all.sh (roda todas)
├── .github/workflows/      ← CI: tests/run-all.sh (Linux/macOS) e install.test.ps1 (Windows)
│
└── gemini/                 ← formato Antigravity / Gemini CLI
    ├── README.md           ← instruções específicas do Antigravity (árvore completa)
    └── skills/             ← 52 skills: pipeline, comandos auxiliares,
                              Time de Design e continuidade
```

### Testes

```bash
bash tests/run-all.sh      # roda todos os *.test.sh do repo; -v mostra a saída de cada um
```

## Pré-requisitos por ferramenta

### Para Claude / Claude Code

O **Superpowers** para Claude Code impõe um fluxo estruturado ao agente:
brainstorming → planejamento → execução paralela de sub-agentes → review.

```bash
# Instalar o plugin Superpowers no Claude Code
/plugin install superpowers@claude-plugins-official
```

> 💡 Sem o Superpowers, o pipeline funciona, mas as etapas rodam de forma
> sequencial e sem guardrails de planejamento.

### Para Antigravity (Gemini CLI)

Antes de tudo, certifique-se de que o **Antigravity CLI** está instalado:

```bash
npm install -g @google/antigravity
agy --version
```

> ⚠️ O Gemini CLI foi descontinuado em junho/2026 — use o `agy` (Antigravity CLI).

O plugin **Superpowers para Antigravity** é clonado automaticamente pelo
`./install.sh` / `.\install.ps1` (veja [Setup — usuário novo](#setup--usuário-novo-claude-code)),
em `~/.gemini/config/plugins/superpowers`. Se preferir instalar manualmente:

```bash
git clone https://github.com/roundpilot/superpowers-antigravity \
  ~/.gemini/config/plugins/superpowers
# revisão fixada pelo install.sh/install.ps1 (SUPERPOWERS_ANTIGRAVITY_REF sobrescreve):
git -C ~/.gemini/config/plugins/superpowers checkout adc31f80fc2252f09b077604a483a4ead85ee554

# Ou via gerenciador de plugins (se disponível):
agy plugin install superpowers
```

O Superpowers habilita:
- ✅ Execução paralela de sub-agentes (múltiplas etapas ao mesmo tempo)
- ✅ Fluxo brainstorming → plano aprovado → execução
- ✅ Guardrails que impedem o agente de pular etapas críticas
- ✅ Coordenação de múltiplos agentes simultâneos

---

## O que é global e o que fica no projeto

| | Onde vive | Exemplos |
|-|-----------|----------|
| Pipeline | `~/agentes-pipeline/` (uma vez na máquina) | personas, fluxos, scripts, comandos |
| Dados do projeto | `./.agents/` (ou `./.agents-shared/`, se você compartilhar o quadro) | `CONTEXTO.md`, `TEAM.md`, quadro, planos, estado, histórico, design system |

Como as personas ficam fora da pasta do projeto, o Claude Code pode pedir
permissão para lê-las, conforme o seu modo de permissão. Para não ser
perguntado, inclua a pasta em `permissions.additionalDirectories` no
`settings.json` do perfil.

### Customizar um agente num projeto só

- **Ajuste (o normal):** `.agents/ajustes/TL.md`. Você escreve só as regras
  daquele projeto; o agente lê a persona global e depois o ajuste, que
  prevalece. Os aprendizados locais também ficam aqui. Nunca fica
  desatualizado.
- **Cópia inteira (exceção):** `.agents/TL.md`, registrada, no lugar da
  global. Para uma persona realmente diferente. Quando a global muda, o
  Orquestrador avisa numa linha — "O agente local TL está desatualizado. Rode
  `/orquestrador-atualizar TL`…" — e segue a tarefa sem parar.

```bash
A=~/agentes-pipeline/agentes/scripts/agent-local.sh   # rode na raiz do projeto
bash $A adjust TL     # cria o ajuste
bash $A copy TL       # cria a cópia inteira
bash $A status        # lista o que o projeto customiza
```

### Migrando a instalação antiga

Projetos que receberam cópias dos templates continuam funcionando como
estavam. Para passar um deles para a instalação global, rode `/init-project`
nele (ou `bash ~/agentes-pipeline/scripts/migrate-project.sh . --dry-run`
para só ver o que seria feito). Cópia igual ao template sai; linhas que o
projeto acrescentou viram ajuste; cópia alterada fica como cópia inteira. O
que sai vai para `./.agents-backups/`, dados do projeto não são tocados e
arquivo versionado no git nunca é alterado sem você autorizar.

## Como usar (ambas as ferramentas)

Em qualquer projeto, acione o Orquestrador com qualquer tarefa de desenvolvimento.

No Claude Code, via comando:

```
/orquestrador quero adicionar autenticação JWT ao projeto
```

No Antigravity/Gemini CLI, continua por prefixo de texto (skill discovery):

```
orquestrador: quero adicionar autenticação JWT ao projeto
```

Ou com perfil rápido:

```
/orquestrador [F] criar endpoint de cadastro de gateway
```

```
orquestrador: [F] criar endpoint de cadastro de gateway
```

### Como uma sessão é configurada (passo a passo)

O `/orquestrador` não despeja mais um menu de checkboxes: ele pergunta uma
coisa por vez, e passo que não se aplica nem aparece. No Claude Code cada
passo vem como pergunta de opções clicáveis (`AskUserQuestion`):

1. **Time** — perfil recomendado, duas alternativas ou "Personalizar"
   (Refinamento: PO, Arquiteto, BDD, TL · Interface e qualidade: Designer,
   QA, Revisor, Segurança).
2. **Rigor** — tier `spike` / `feature` / `critical`.
3. **Revisão** (só se o Revisor estiver no time) — quantos revisores
   independentes: 1, 3, 5 ou 7. Cada revisor é um subagente **novo e
   limpo**: não vê a conversa nem o que os outros revisores acharam, só o
   pedido, os critérios e o diff. Um verificador, também novo, junta os
   achados e tenta derrubar cada um; só o que sobrevive com evidência
   reprova.
4. **Time de Design** (só se a demanda falar de tela).
5. **Quadro** (só na primeira vez no projeto) — local ou compartilhado.
6. **Resumo** — confirmar ou voltar a um passo.

**Modelo de cada etapa: quem decide é o Orquestrador.** Não há passo para
escolher modelo. Ele segue a tabela de `agentes/MODELOS.md` e sobe um degrau
(até `opus`) quando tem motivo: etapa que não convergiu, demanda grande,
tier `critical`. Ele avisa em uma linha quando sobe.

O único degrau que depende de você é o `fable`, que custa mais. Se o seu
plano dá acesso a ele e o Orquestrador achar que vale (tier `critical` ou
decisão de arquitetura difícil de desfazer, em etapas que já rodam em
`opus`), ele pergunta uma vez: *"Posso rodar Arquiteto e Antecipador em
`fable`?"*. Sem acesso, ou no modo autônomo, ele não pergunta e não sobe.

Você ainda pode pedir um modelo pelo nome na demanda ("use opus no TL").
Fora do Claude Code, cada etapa roda no modelo da sessão.

Escolhas já escritas na demanda (`/orquestrador [F] revisão 3 ...`) pulam
o passo correspondente.

### Time de Refinamento e documento de refinamento

Quando alguma etapa de planejamento (PO, Arquiteto, BDD, Designer, TL)
roda, o **Refinador** fecha o Time de Refinamento: consolida tudo em
`refinamento.json` e o script `render-refinement.mjs` preenche um
**template HTML fixo** (`refinement-template.html`) — mesmo layout em toda
tarefa:

1. Dúvidas que precisam de resposta antes do desenvolvimento
2. O que será feito · 3. Por quê · 4. Onde (arquivo, criar/alterar/remover, motivo)
5. Como (tarefas em ordem, por fase) · 6. Critérios de aceitação
7. Fora de escopo · 8. Riscos · 9. Se acontecer — decisões já autorizadas
10. Suposições · 11. Verificação · 12. Fontes

O Dev só começa depois do **gate de refinamento**: o documento renderizado,
as dúvidas bloqueantes respondidas por você (o script sai com código 3
enquanto houver alguma aberta) e sua aprovação. As respostas viram
decisões fechadas para o Dev e o "onde" vira o escopo que o Revisor
confere.

Antes do Refinador, o **Antecipador** faz o *pre-mortem* do plano: simula
a implementação tarefa a tarefa contra o código real e pergunta onde o Dev
vai travar. O que só você decide vira dúvida no gate; o que tem resposta
padrão razoável vira **contingência** ("se o endpoint devolver 404, faça
X; pare e reporte se Y"), que você aprova junto com o documento. Roda
sempre no `/orquestrador-refinar` e, no `/orquestrador`, em tier
`critical` com o TL ou quando você pede.

Com o refinamento aprovado, o desenvolvimento **segue o documento sem
perguntar**, por mais que demore ou mude de mãos: dúvida que o Dev levanta
é conferida primeiro contra as respostas e contingências, e só chega a você
o que o documento não cobre — e essa resposta é gravada no documento para
ninguém perguntar de novo.

`/orquestrador-refinar <demanda>` roda **só** o refinamento e deixa a
tarefa `pronto` no quadro; depois, você ou outro dev desenvolve com
`/orquestrador <id-da-tarefa>`, que pula o planejamento e entrega ao Dev o
refinamento e o planejamento integral anexados ao cartão.

### Modo autônomo (chamado por uma plataforma)

`/orquestrador-refinamento <instrução>` faz o mesmo refinamento **sem
ninguém no chat**. Quem chama é uma plataforma (um cron que olha as colunas
de um board, por exemplo): ela escolhe o cartão e manda a instrução pronta,
dizendo qual é a demanda, como registrar perguntas e anexos no cartão e o
que fazer ao concluir. O agente:

- não roda o assistente nem para em gate — as etapas saem do tamanho da
  demanda (trivial, pequeno, padrão, grande);
- transforma dúvida real em pergunta **no cartão**, curta, com opções e
  recomendação, e segue trabalhando com a opção recomendada como
  provisória para juntar todas as perguntas numa rodada (teto: 2 rodadas);
- guarda o estado na pasta do próprio cartão, com trava por cartão — vários
  cartões podem ser refinados ao mesmo tempo no mesmo projeto;
- chamado de novo no mesmo cartão, lê as respostas e retoma de onde parou;
- nunca faz merge, deploy nem move o cartão para onde a instrução não
  mandou;
- termina com uma última linha legível por máquina: `STATUS=CONCLUIDO`,
  `STATUS=AGUARDANDO_RESPOSTA`, `STATUS=ENTRADA_INSUFICIENTE`,
  `STATUS=PRECISA_DE_HUMANO` ou `STATUS=FALHOU`. Só em `CONCLUIDO` o
  fechamento pedido na instrução é executado.

O contrato completo e um modelo de instrução para configurar na plataforma
estão em `agentes/AUTONOMO.md`. O `/orquestrador-refinar` interativo
continua existindo, sem mudança. O desenho geral da série está em
`docs/superpowers/specs/2026-12-07-time-de-agentes-autonomos-design.md`.

### Do card ao PR, sem parar

Três comandos seguem o mesmo contrato (perguntas no card, última linha
`STATUS=`, vários ao mesmo tempo). Fluxo em `agentes/DESENVOLVIMENTO-FLOW.md`.

| Comando | O que faz | Termina em |
|---------|-----------|------------|
| `/orquestrador-dev` | Desenvolve um card: código, testes, revisão independente e retrabalho (até 2 voltas por fase). Card sem refinamento é refinado antes | PR aberto |
| `/orquestrador-qa` | Testa no navegador cada critério de aceitação, com evidência; não corrige nada | `STATUS=CONCLUIDO` ou `STATUS=REPROVADO` |
| `/orquestrador-ajustar-pr` | Aplica os comentários de revisão pendentes e conserta a CI, no mesmo PR, e responde cada comentário | Correções enviadas |

- **A sua pasta não é tocada.** Cada card tem uma cópia de trabalho em
  `.agents/.worktrees/<id>`, com branch própria. Se o projeto precisa do
  `.env` para rodar, liste-o num arquivo `.worktreeinclude` na raiz. Ele
  também precisa estar no `.gitignore` já commitado, senão é recusado.
- **Nunca** há merge, deploy, push na branch principal nem `--force`.
- **No PR, só vale pedido de quem é do repositório.** Comentário de bot é
  avaliado; de terceiros é só listado.
- Precisa do `gh` autenticado com permissão de escrita no repositório.

### Erros de produção, direto dos logs

`/orquestrador-erros` lê os logs, separa os erros distintos e diagnostica os
novos. Fluxo em `agentes/ERROS-FLOW.md`.

- **Entrada:** um grupo de logs do CloudWatch (com perfil, região e período)
  ou um arquivo. Pode ficar numa seção "Logs" do `.agents/CONTEXTO.md`.
- **Saída:** relatório com causa provável, confiança, gravidade e o card
  sugerido para cada erro. Ele **não corrige nada**; o card segue para
  `/orquestrador-dev` se você quiser.
- **Nenhum modelo lê o log cru.** Um script filtra, agrupa e mascara e-mail,
  documento, telefone, token e senha antes. Dentro de JSON, todo texto é
  escondido, menos os campos técnicos. Fora dele a máscara é por padrão de
  texto e **não reconhece nome de pessoa em frase solta**: reduz o risco, não
  garante log limpo.
- **Na AWS, só leitura** (`aws logs filter-log-events`), com o perfil que você
  indicar. Credencial expirada encerra com `STATUS=PRECISA_DE_HUMANO`.
- **Não repete:** o que já foi reportado fica em
  `.agents/erros/conhecidos.json`, e a execução seguinte só traz o que é novo
  ou o que voltou depois de resolvido.

### Conselho de ideias

Quatro vozes (quem usa, negócio, engenharia e um cético) opinam sem se ver e
votam sem saber de quem é cada ideia. Um script soma os votos e mostra a maior
discordância. Fluxo em `agentes/CONSELHO-FLOW.md`.

| Comando | O que faz |
|---------|-----------|
| `/orquestrador-ideias [foco]` | Analisa o sistema e propõe ideias novas. O que já foi proposto não volta |
| `/orquestrador-lapidar <ideia>` | Melhora uma ideia sua. A versão original entra na disputa e pode ganhar |

- O resultado é um HTML com as ideias em ordem, as notas e a objeção mais forte
  de cada voz. Evidência citada é conferida no código; ideia sem nenhuma
  aparece como opinião.
- **Nada é desenvolvido**, e card só é criado se a instrução mandar.
- As notas são de modelos, não de usuários reais: servem para escolher o que
  investigar, não provam demanda.
- Custo: 9 chamadas de subagente por sessão.

### Triagem, retrospectiva e documentação

Três comandos de manutenção, os mais baratos do time: **uma chamada de
subagente cada**, e nenhuma quando não há o que fazer. Não carregam o núcleo
do Orquestrador.

| Comando | O que faz | Fluxo |
|---------|-----------|-------|
| `/orquestrador-triagem <card>` | Classifica um card cru (tipo, tamanho, rigor) e indica qual comando deve pegá-lo. Não desenvolve | `agentes/TRIAGEM-FLOW.md` |
| `/orquestrador-retro` | Lê a fila de aprendizados e o quadro e propõe mudanças nas personas: salvar, absorver ou descartar. Só aplica o que você aprovar | `agentes/RETRO-FLOW.md` |
| `/orquestrador-docs <card ou PR>` | Depois de uma entrega, corrige a documentação que ficou errada, documenta o que é novo e atualiza o `CONTEXTO.md` | `agentes/DOCS-FLOW.md` |

- **Triagem:** o modelo classifica e um script indica o comando, por uma
  tabela fixa. A linha de status traz o resultado para a plataforma ler:
  `STATUS=CONCLUIDO tipo=bug tamanho=pequeno rigor=feature
  comando=/orquestrador-refinamento`. Só o trivial vai direto para
  `/orquestrador-dev`. Card vago sai em `AGUARDANDO_RESPOSTA`, com até 3
  perguntas. A triagem não chama o comando seguinte.
- **Retro:** a primeira chamada só propõe e termina em `AGUARDANDO_RESPOSTA`.
  Você responde ("aprovo P1 e P3, recuso P2") e a segunda aplica, por script.
  Regra local vai para `.agents/ajustes/`; regra global vai para a fila que o
  `/aprendizados-sync` revisa neste repositório. A persona global nunca é
  editada a partir de um projeto, e o que você descartou não volta.
- **Docs:** só escreve documentação; um script reprova a entrega se outro tipo
  de arquivo mudar ou se um link novo estiver quebrado. PR aberto recebe um
  commit; PR já mergeado ganha um PR de documentação. O `CONTEXTO.md` só é
  atualizado depois do merge, por script e com trava.

### Quadro de tarefas (contexto descentralizado)

Cada tarefa é uma pasta com um `CARTAO.md` (status, responsável, branch,
onde mexe, critérios, decisões, log), o `refinamento.html` e o
planejamento integral. Não existe arquivo central: o quadro é calculado a
partir dos cartões, então dois devs em tarefas diferentes nunca brigam no
merge. Status: `refinando`, `pronto`, `em-andamento`, `em-revisao`,
`bloqueada`, `concluida`, `cancelada`.

- **Local (padrão):** `.agents/quadro/`, fora do git — só você vê.
- **Compartilhado (só se você quiser):** `/orquestrador-quadro compartilhar`
  move o quadro para `.agents-shared/`, uma pasta versionável. O pipeline
  nunca faz commit dela; commitar é decisão sua. Quem der pull vê o que já
  foi feito, o que está pronto para pegar e o que está em andamento.
- `/orquestrador-quadro` mostra o quadro, inclusive cartões que outros devs
  já subiram em branches ainda não mergeadas (`board.sh list --remote`).
- Ao refinar, o Orquestrador cruza o "onde" com os outros cartões
  (`board.sh related`) e avisa quando alguém já está mexendo nos mesmos
  arquivos.

### Perfis rápidos

| Código | Perfil | Etapas |
|--------|--------|--------|
| `[X]` | Trivial (typo, uma linha, config) | 7, 9 (Revisor rápido), só uma confirmação |
| `[P]` | Projeto pessoal/protótipo | 1, 7, 9 |
| `[F]` | Feature simples | 1, 2, 6, 7, 9 |
| `[U]` | Feature com UI | 1, 2, 3, 5, 6, 7, 9 |
| `[T]` | Produção com testes | 1, 2, 3, 4, 6, 7, 8, 9 |
| `[S]` | Produção completa | todas (1 ao 10) |
| `[B1]` | Bug simples | 1, 7, 9 |
| `[B2]` | Bug complexo | 1, 6, 7, 8, 9 |
| `[B3]` | Bug de segurança | 1, 6, 7, 8, 9, 10 |

Para ver o pipeline em aberto (só leitura, sem gastar o contexto do
Orquestrador): `/orquestrador-status` (Antigravity: `orquestrador-status`).
Para ver o quadro de tarefas: `/orquestrador-quadro` (Antigravity:
`orquestrador-quadro`).
Cada etapa grava a saída integral em `.agents/.pipeline-run/`, e as etapas
seguintes a recebem por caminho — é daí que a retomada após `/clear` lê.

## Sincronizar em outra máquina

Setup completo numa máquina nova:

```bash
# 1. Clonar este repositório (qualquer pasta)
git clone <url-deste-repo> ~/agentes-pipeline
cd ~/agentes-pipeline

# 2. Rodar o instalador — linka o repo, instala os comandos e skills globais
#    das IAs selecionadas e deixa pronto o plugin Superpowers-Antigravity (útil se você também
#    usar Antigravity/Gemini CLI).
#    Usa mais de um perfil do Claude Code? Rode de novo com
#    --target/-Target <pasta-do-perfil> pra cada perfil adicional.
./install.sh          # Mac/Linux
.\install.ps1          # Windows (PowerShell)

# ── CLAUDE / CLAUDE CODE ──────────────────────────────────
# 3. Instalar o plugin Superpowers no Claude Code
/plugin install superpowers@claude-plugins-official

# ── ANTIGRAVITY (GEMINI CLI) ──────────────────────────────
# 3. Instalar o Antigravity CLI (se ainda não tiver)
npm install -g @google/antigravity
```

## Atualizando o pipeline

```bash
/orquestrador-atualizar           # traz do GitHub a versão nova da instalação global
/orquestrador-atualizar TL        # atualiza a cópia local do TL neste projeto
/orquestrador-atualizar --todas   # atualiza todas as cópias locais deste projeto
```

A versão nova vale em todos os projetos na hora. O comando não toca na
instalação se a pasta tiver mudanças não commitadas ou estiver fora do branch
padrão — é o caso de quem desenvolve o pipeline na própria pasta instalada,
onde o que vale é o que estiver no branch aberto. Cópia local é atualizada por
merge; havendo conflito, ela não é tocada e a versão nova fica ao lado, em
`.agents/<PERSONA>.md.new`.

Para mudar o pipeline, edite `agentes/`, `commands/`, `skills/` ou
`gemini/skills/` e commite.

## Aprendizado por feedback

Durante uma sessão de `/orquestrador`, se o usuário corrigir o comportamento
de um agente ("sempre faça X", "nunca faça Y"), o Orquestrador identifica
isso como candidata a regra de aprendizado e, no resumo final, pergunta se
deve gravar como regra **local** (só este projeto, seção `## Aprendizados`
em `.agents/ajustes/<PERSONA>.md`) ou **global** (fica pendente em
`.agents/.aprendizados-globais-pendentes.md` até ser sincronizada com o
repo-fonte). Esse mecanismo de detecção/decisão funciona igual nas duas
ferramentas — Claude Code e Antigravity —, mas o comando `/aprendizados-sync`
descrito abaixo (o que de fato aplica as pendências globais nas
personas-fonte) só existe no lado Claude Code, rodando aqui neste repo.

As regras **locais** vivem fora da persona, então nenhuma atualização as
toca.

Também vale notar: os loops de retrabalho (QA/Revisor reprova → volta pro
Dev) têm um teto de 2 voltas por fase — se a 2ª tentativa também falhar, o
Orquestrador não dispara uma 3ª automaticamente, escala a decisão ao usuário
(e escala imediatamente, sem esperar a 2ª volta, se a reprovação repetir o
mesmo motivo da 1ª).

Para aplicar as pendências globais de um projeto às personas-fonte deste
repo, rode (aqui no repo-fonte):

```bash
/aprendizados-sync /caminho/do/projeto
```

Ele apresenta cada regra pendente para aprovação antes de gravar em
`agentes/<PERSONA>.md` e `gemini/skills/<persona>/SKILL.md`.

### Casos-ouro: medir uma persona antes e depois de mudá-la

Mudar o texto de uma persona pode piorar o que ela já fazia bem, e nenhum
teste da suíte vê isso, porque a suíte não chama modelo. Os casos-ouro cobrem
esse buraco: cada caso é uma entrada fixa (um card, um projeto pequeno, uma
fila de aprendizados) e uma lista do que a saída tem de conter, conferida por
script.

```bash
/casos-ouro TRIADOR          # compara com a main, 3 repetições por caso
/casos-ouro CURADOR HEAD~1 2 # outra ref, 2 repetições
```

O comando roda cada caso com a persona de antes e com a de agora, várias
vezes (a saída de um modelo varia), e mostra o placar: "passou 3 de 3 antes,
1 de 3 depois". Ele só mede: não edita persona nem commita.

- **Custo:** uma chamada de modelo por caso, por repetição, por lado. Três
  casos com três repetições são 18 chamadas quando a persona mudou e 9 quando
  não mudou. Por isso fica fora da suíte e do CI.
- **Quem confere é script**, nunca outro modelo: campo de um JSON, trecho
  presente ou ausente, expressão regular, o próprio script do pipeline
  (`triage.mjs check`, `retro.mjs check`) aceitando a saída, e entrada que
  não pode ter sido alterada.
- **Onde ficam:** `casos-ouro/<PERSONA>/<caso>/`, com `entrada/` e
  `caso.json`. O formato está no cabeçalho de `scripts/golden.mjs`;
  `node scripts/golden.mjs lint` valida todos, e a suíte roda esse `lint`.
- **Hoje têm casos:** Triador e Curador. Caso novo nasce de uma execução
  real que deu errado: guarde a entrada e escreva a conferência que teria
  pego o erro.
