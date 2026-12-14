# Agentes globais — desenho

Data: 2026-12-14. Branch: `feat/agentes-globais` (parte de
`feat/agentes-autonomos-refinamento`, PR #9).

## Intenção e porquê

Hoje o pipeline só funciona num projeto depois de `/init-project`, que copia
~50 arquivos de template (personas, fluxos, scripts, comandos, skills) para
dentro dele. Há 30 instalações em `D:/projetos`; atualizar todas exigiu rodar
o procedimento uma a uma, resolver conflitos de cópia envelhecida e ainda
mexeu em arquivos versionados dos projetos (`AGENTS.md`, `.gitignore`).

O usuário quer chamar `/orquestrador` (e os demais comandos) em **qualquer
pasta, sem instalar nada antes**. As personas, fluxos, scripts e comandos
existem uma vez só na máquina. No projeto fica apenas o que é dado dele —
contexto, time, quadro, planos, estado, histórico, design system — nos mesmos
lugares de hoje.

## Objetivos

1. Qualquer comando do pipeline roda numa pasta que nunca viu o pipeline.
2. Uma atualização da instalação global vale para todos os projetos na hora.
3. Um projeto pode ter regras próprias sem voltar a ter uma cópia do template.
4. Um projeto pode, por exceção, ter uma persona inteira própria; quando ela
   fica para trás da global, o usuário é avisado sem a tarefa parar.
5. Um comando atualiza a instalação global a partir do GitHub.
6. Os 30 projetos atuais migram sem perder dado nem customização.

## Fora do escopo

- Mudar o que as personas fazem, a ordem das etapas ou o contrato autônomo.
- Novos comandos das fatias 2–5 do time autônomo.
- Empacotar como plugin do Claude Code.

## O que seria um fracasso mesmo "funcionando"

- Um dado de projeto apagado, movido ou sobrescrito pela migração.
- A tarefa parar, ou perguntar algo, por causa de uma cópia local
  desatualizada.
- `/orquestrador` normal passar a depender de rede.
- Ler o `CONTEXTO.md`, o quadro ou o estado de outro projeto.
- Um arquivo versionado do projeto ser alterado sem o usuário pedir.

## Abordagens consideradas

- **A. Global por caminho fixo (escolhida pelo usuário).** Comandos
  instalados por perfil/engine apontando para o repositório em
  `~/agentes-pipeline`; documentos leem personas e scripts desse caminho;
  dado continua relativo ao projeto. Vale para as quatro engines com o mesmo
  mecanismo. Custo: reescrever as referências de caminho e os testes.
- **B. Plugin do Claude Code.** Versão publicada e isolada, mas só resolve o
  Claude; cada mudança exige publicar e atualizar em quatro perfis.
- **C. Cópia por projeto com atualização automática a cada chamada.**
  Descartada: continua exigindo instalar em cada projeto.

Sobre customização local, o usuário escolheu ter **os dois mecanismos**:
ajuste (complementa a global) e cópia inteira (substitui a global, com aviso
de desatualização).

## Desenho

### 1. Dois tipos de caminho

Todo documento passa a distinguir:

| Tipo | Onde vive | Como é escrito nos documentos |
|------|-----------|-------------------------------|
| Arquivo do pipeline (persona, fluxo, documento sob demanda, script, template HTML) | instalação global | `~/agentes-pipeline/agentes/<ARQUIVO>` e `~/agentes-pipeline/agentes/scripts/<script>` |
| Dado do projeto | pasta do projeto | `.agents/<...>` (e `.agents-shared/`), como hoje |

Dado do projeto (lista fechada, igual à de hoje): `CONTEXTO.md`, `TEAM.md`,
`PIPELINE-STATE.md`, `.pipeline-run/`, `.pipeline-history/`, `DESIGN-STATE.md`,
`.design-history/`, `design-system/`, `planos/`, `quadro/`, `.pr-reviews/`,
`.aprendizados-candidatos.md`, `.aprendizados-globais-pendentes.md`, mais os
novos `ajustes/` e `.copias-locais.json` (seção 3).

Regra de resolução, escrita uma vez em `ORQUESTRADOR.md` e citada pelos
comandos: a sessão principal resolve o caminho absoluto da instalação global
uma única vez no início (`bash -c 'cd ~/agentes-pipeline && pwd -P'` ou
equivalente da engine) e usa caminhos **absolutos** em toda leitura e em todo
prompt de subagente — subagentes não expandem `~`.

Os scripts já operam sobre o diretório corrente (quadro, estado) e acham
seus próprios recursos pelo próprio caminho (`render-refinement.mjs`), então
passam a ser chamados como
`bash <GLOBAL>/agentes/scripts/board.sh ...` sem mudança de comportamento.
`.agents/` é criado sob demanda na primeira gravação.

### 2. Instalação global

`install.sh` / `install.ps1` (um perfil por execução, como hoje, via
`--target`) passam a criar, além do link `~/agentes-pipeline`:

- **Claude:** um link por arquivo de `commands/*.md` em
  `<perfil>/commands/` (link por arquivo, nunca da pasta, para não esconder
  comandos do usuário) e o link `<perfil>/skills/coding-standards`.
  `init-project` continua linkada.
- **Codex:** link por skill de `codex/skills/*` em `~/.codex/skills/`.
- **Cursor:** link por skill de `cursor/skills/*` em `~/.cursor/skills/`.
- **Antigravity:** link por skill de `gemini/skills/*` no diretório global de
  skills do Antigravity (o construtor confirma o caminho na documentação da
  engine; se não houver diretório global, este adapter continua por projeto
  via `/init-project --ai antigravity` e isso fica dito no README).

Skills são pastas: usam link de diretório (junction no Windows), que já
funciona hoje sem permissão especial. Comandos do Claude são arquivos: o
instalador tenta link simbólico por arquivo e, onde não for possível (Windows
sem modo desenvolvedor, perfil e repositório em discos diferentes), grava no
lugar um **comando-ponte** gerado: mesmo frontmatter do original e um corpo
fixo que manda ler `~/agentes-pipeline/commands/<nome>.md` e seguir com
`$ARGUMENTS` — a mesma técnica dos dispatchers de Codex/Cursor. A ponte não
envelhece quando o corpo do comando muda; só precisa do instalador de novo
quando um comando é criado ou tem o frontmatter alterado, e
`/orquestrador-atualizar` avisa quando isso acontece. O instalador é
idempotente e nunca sobrescreve um arquivo de comando que não seja link ou
ponte gerada por ele (marcador na primeira linha do corpo).

Os dispatchers de Codex/Cursor (`scripts/gen-command-dispatchers.sh`) passam
a ler `~/agentes-pipeline/commands/<nome>.md` em vez de
`.claude/commands/<nome>.md` do projeto.

O espelho versionado `.claude/commands/` deste repositório continua
existindo e idêntico a `commands/` (o repositório-fonte é ele mesmo um
projeto onde os comandos precisam funcionar sem instalação).

Consequência assumida (decisão minha, a confirmar na revisão): a skill
`coding-standards` global passa a valer em **todo** projeto aberto naquele
perfil, não só nos que tinham o pipeline.

O que não tem forma global em alguma engine (o bloco do Codex no `AGENTS.md`
do projeto, a regra `.cursor/rules/coding-standards.mdc`) deixa de ser
escrito automaticamente; continua disponível só sob pedido explícito
(`/init-project --ai ...`). Para o Codex, o bloco vai para o `AGENTS.md`
global (`~/.codex/AGENTS.md`) pelo mesmo `agents-md-block.sh`.

### 3. Customização por projeto

**Ajuste — `.agents/ajustes/<PERSONA>.md`** (recomendado). Contém só regras
do projeto e os aprendizados locais daquela persona. O agente lê a persona
global e depois o ajuste; em conflito, o ajuste prevalece. Nunca fica
desatualizado. Os aprendizados de escopo "projeto" (`APRENDIZADOS.md`)
passam a ser gravados aqui, em vez de editar a persona; os de escopo
"global" continuam em `.aprendizados-globais-pendentes.md` →
`/aprendizados-sync`.

**Cópia inteira — `.agents/<PERSONA>.md`** (exceção). Substitui a global
para aquele arquivo. Vale para qualquer `agentes/*.md`; **nunca** para
scripts (script é sempre o global). `.agents/.copias-locais.json` registra,
por cópia, o blob git (`git hash-object`) da versão global de que ela saiu:

```json
{ "version": 1, "copies": { "TL.md": { "base": "<blob sha ou null>" } } }
```

O que faz de um arquivo uma cópia local é **estar registrado** em
`.copias-locais.json`, não a mera presença: um `.agents/<PERSONA>.md` não
registrado é resto de instalação antiga e é ignorado pelo resolvedor.

Uma cópia está **desatualizada** quando o blob do arquivo global atual é
diferente de `base` (ou `base` é `null`). Um ajuste pode coexistir com uma
cópia inteira (lê-se a cópia e depois o ajuste).

**Resolvedor único** — novo script `agentes/scripts/agent-local.sh`, chamado
do diretório do projeto:

- `resolve <PERSONA>` → imprime `PERSONA=<caminho absoluto>`,
  `AJUSTE=<caminho absoluto ou vazio>`, `ORIGEM=global|local`,
  `DESATUALIZADA=sim|nao`. Sem rede.
- `status` → uma linha por cópia local e por ajuste, com o estado.
- `copy <PERSONA>` → cria a cópia inteira a partir da global e registra `base`.
- `adjust <PERSONA>` → cria o ajuste vazio com cabeçalho-padrão.
- `refresh <PERSONA>` → traz a cópia para a global atual por merge de três
  vias (`git merge-file` com a base recuperada por `git cat-file` no
  repositório global). Sem conflito: grava e atualiza `base`. Com conflito ou
  `base` nula/irrecuperável: não toca na cópia, grava `<PERSONA>.md.new` com
  a global atual e sai com código próprio. Sem argumento, faz todas.

O Orquestrador (e cada comando que dispara subagente) chama `resolve` antes
de cada disparo e monta o prompt com `PERSONA` e, se houver, `AJUSTE`. Os
documentos que a própria sessão principal lê (`ORQUESTRADOR.md`,
`PIPELINE.md`, fluxos) passam pelo mesmo `resolve`.

**Aviso de desatualização.** Para cada cópia com `DESATUALIZADA=sim` usada na
execução, o Orquestrador escreve uma linha, uma única vez, no início:

> O agente local TL está desatualizado. Rode `/orquestrador-atualizar TL`
> para atualizar o agente local.

e segue a tarefa. Nunca pergunta, nunca para. No modo autônomo
(`AUTONOMO.md`) a mesma linha sai como texto livre na saída, antes da linha
`STATUS=` (que continua sendo a última e não muda de valor); nunca vai para
o card.

**Antigravity.** As skills `gemini/skills/<persona>/` embutem a persona e o
orquestrador de lá dispara por nome de skill. A skill `orquestrador` do
Gemini ganha a mesma chamada a `agent-local.sh resolve`: havendo ajuste, o
disparo manda a skill da etapa ler também o arquivo de ajuste; havendo
cópia inteira registrada, o disparo é feito pelo arquivo da cópia em vez da
skill. As 35 skills não são reescritas.

**Projeto com instalação antiga não migrada.** Continua funcionando como
antes, porque os comandos locais em `.claude/commands/` dele têm precedência
e leem os arquivos locais. Quando um comando global roda num projeto assim
(existe `.agents/.init-manifest.json` ou `.agents/PIPELINE.md` sem
`.copias-locais.json`), escreve uma linha — "este projeto tem a instalação
antiga; rode `/init-project` para migrar" — e segue usando a global.

### 4. Comando `/orquestrador-atualizar`

Novo comando (com espelho nas quatro engines):

- **Sem argumento:** atualiza a instalação global. No repositório em
  `~/agentes-pipeline`: se a árvore está limpa e o branch é o padrão,
  `git fetch` + `git pull --ff-only`; relata versão anterior → nova e os
  arquivos de `agentes/`/`commands/` que mudaram. Se a árvore tem mudanças
  ou o branch não é o padrão (caso do próprio autor desenvolvendo), **não
  altera nada** e explica o motivo. Depois, se o diretório corrente tem
  cópias locais, lista as que ficaram desatualizadas.
- **Com `<PERSONA>` (ou `--todas`):** roda `agent-local.sh refresh` no
  projeto corrente e relata: atualizada, já em dia, ou conflito (com o
  caminho do `.new` e o que comparar).

É o único ponto do pipeline que usa rede.

### 5. `/init-project` deixa de ser obrigatório

- Nenhum comando exige instalação prévia. Onde hoje um comando manda rodar
  `/init-project` porque `.agents/` não existe, passa a seguir normalmente.
- `/init-project` fica com um único papel: **migrar** um projeto que tem a
  instalação antiga (seção 6) e, sob pedido explícito, materializar adapters
  por projeto. Num projeto sem instalação antiga, ele só informa que não há
  nada a fazer e que `/orquestrador` já funciona.
- `AUTONOMO.md`: "projeto sem `.agents/`" deixa de ser motivo de
  `STATUS=ENTRADA_INSUFICIENTE`; o resto do contrato não muda.
- **Git ignore sem tocar arquivo versionado:** ao criar `.agents/` (ou
  `.agents-backups/`) pela primeira vez num repositório git, se o caminho
  não estiver ignorado (`git check-ignore`), a entrada é acrescentada em
  `.git/info/exclude`, nunca em `.gitignore`. O quadro compartilhado
  (`.agents-shared/`) segue sua regra atual.

### 6. Migração dos projetos existentes

Novo script `scripts/migrate-project.sh <dir> [--dry-run]`, usado por
`/init-project` e executável em lote. Para um projeto com
`.agents/PIPELINE.md` (ou o legado `agentes/PIPELINE.md`, pela regra de
migração que já existe):

1. Backup completo por cópia em `./.agents-backups/<timestamp>/` (inclui os
   arquivos de `.claude/`, `.codex/`, `.cursor/` que serão removidos).
2. Para cada arquivo de template em `.agents/*.md`:
   - igual (ignorando fim de linha) à global atual ou a qualquer versão
     histórica do arquivo no repositório global → **remove**;
   - a única diferença para a base identificada são linhas acrescentadas
     (nenhuma linha da base removida ou alterada) → as linhas acrescentadas
     vão para `.agents/ajustes/<PERSONA>.md` e a cópia é **removida**;
   - qualquer outro caso → **fica como cópia inteira**, registrada em
     `.copias-locais.json` com a `base` identificada (versão histórica mais
     próxima cujo conteúdo o manifesto antigo ou a comparação apontar) ou
     `null`. O conteúdo da cópia mantida tem os caminhos de arquivos do
     pipeline reescritos (`.agents/DEV.md` → global, `.agents/scripts/` →
     global) pelo mesmo mapeamento determinístico usado para reescrever o
     repositório, para ela não apontar para arquivos que o passo 3 remove.
     A `base` continua sendo o blob histórico: como a global sofreu a mesma
     reescrita, o merge de três vias do `refresh` trata essas linhas como
     mudança idêntica dos dois lados.
   - Skills do Antigravity em `.agents/skills/<persona>/SKILL.md`: linhas
     locais de `## Aprendizados` vão para `.agents/ajustes/<PERSONA>.md`
     antes da remoção.
3. Remove o que virou global: `.agents/scripts/` (só os arquivos de
   template), `.agents/skills/<skills do pipeline>`, os
   `.claude/commands/<comandos do pipeline>.md`,
   `.claude/skills/coding-standards/`, `.codex/skills/<skills do pipeline>`,
   `.cursor/skills/<skills do pipeline>`, `.cursor/rules/coding-standards.mdc`,
   `.agents/.init-manifest.json` e arquivos `*.new` de template pendentes
   (estes ficam no backup). Um arquivo desses que esteja **versionado** no
   git do projeto não é removido: é listado no relatório para o usuário
   decidir.
   Se a engine não tiver diretório global de skills (ver seção 2,
   Antigravity), as skills por projeto dela **não** são removidas.
4. O bloco do pipeline no `AGENTS.md` do projeto e as entradas que o
   instalador antigo pôs no `.gitignore` **não** são mexidos (arquivos
   versionados); o relatório diz que podem ser removidos à mão.
5. Nunca toca em dado de projeto. Imprime um resumo por contagem
   (`REMOVED=`, `TO_ADJUST=`, `KEPT_LOCAL=`, `SKIPPED_TRACKED=`, `BACKUP=`).

Remover os comandos locais é obrigatório para o resultado: uma cópia antiga
em `.claude/commands/` do projeto concorre com a global.

A migração das 30 instalações da máquina do autor é uma etapa de execução
depois do código pronto, com `--dry-run` revisado antes.

### 7. Documentação e testes

- `README.md`, `AGENTS.md`, `codex/AGENTS-block.md`, `gemini/README.md`,
  `claude/skills/init-project/SKILL.md`: novo modelo (global, sem
  instalação por projeto, ajuste × cópia, atualização, migração).
- Novo documento sob demanda `agentes/LOCAL.md` com as regras da seção 3;
  `ORQUESTRADOR.md` ganha só a regra de resolução e o aviso (o orçamento de
  palavras de `tests/custo.test.sh` está em 2999 de 3000: a regra completa
  vive em `LOCAL.md` e `ORQUESTRADOR.md` leva só o ponteiro; se ainda assim
  não couber, o teto sobe por um valor explícito no plano, com o motivo, em
  vez de estourar em silêncio).
- Testes novos: `agent-local.sh` (resolve/copy/adjust/refresh/status,
  conflito, base nula, CRLF), `migrate-project.sh` (cada um dos três
  destinos, arquivo versionado preservado, dado de projeto intacto,
  `--dry-run` não altera nada), instalador (links por arquivo, idempotência,
  comando do usuário preexistente preservado), e um teste estrutural: nenhum
  documento de `agentes/`, `commands/`, `gemini/`, `codex/`, `cursor/`
  referencia um arquivo do pipeline pelo prefixo `.agents/` (lista fechada
  de nomes de dado permitidos).
- Testes existentes que afirmam o modelo antigo são atualizados; os 9 que já
  falhavam no Windows antes deste trabalho não são critério.

## Decisões minhas (o usuário não se pronunciou)

- `coding-standards` global vale para todo projeto do perfil.
- Entrada de ignore em `.git/info/exclude` em vez de `.gitignore`.
- A migração só converte em ajuste quando a diferença é puramente aditiva;
  o resto fica como cópia inteira.
- A cópia inteira não pode substituir scripts.
- `/orquestrador-atualizar` não altera um repositório global sujo ou fora do
  branch padrão.
- Comando do Claude por link de arquivo e, onde não der, comando-ponte.
- Cópia local é o que está registrado; resto de instalação antiga é
  ignorado com um aviso de uma linha.
- No Antigravity, ajuste e cópia inteira funcionam pelo orquestrador, sem
  reescrever as skills.
- Aviso de cópia desatualizada no modo autônomo: texto livre antes do
  `STATUS=`.
- Nomes: `/orquestrador-atualizar`, `agent-local.sh`, `migrate-project.sh`,
  `.agents/ajustes/`, `.agents/.copias-locais.json`, `agentes/LOCAL.md`.

## Deixado ao construtor

- Caminho do diretório global de skills do Antigravity (ou a conclusão de
  que não existe).
- Como reconhecer a base de uma cópia na migração (hash sha256 do manifesto
  antigo × versões históricas).
- Texto exato das mensagens, formato do relatório da migração, organização
  interna dos scripts.
- Ordem das tarefas e fatiamento dos commits.
