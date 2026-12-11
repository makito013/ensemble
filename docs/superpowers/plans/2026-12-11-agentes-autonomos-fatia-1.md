# Agentes autônomos — fatia 1 (contrato comum + refinamento) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Entregar o modo autônomo do refinamento (`/orquestrador-refinamento`): chamado por uma plataforma externa com a instrução pronta, roda sem parar no chat, registra perguntas no card, suporta vários cards em paralelo e termina numa linha de status legível por máquina.

**Architecture:** Um documento novo (`agentes/AUTONOMO.md`) concentra o contrato comum de todos os comandos autônomos; `REFINAMENTO-FLOW.md` ganha a seção "Modo autônomo"; o estado de execução passa a morar na pasta do cartão (`<quadro>/tarefas/<id>/run/`), com suporte determinístico em `board.sh` (busca por referência externa, pasta de trabalho, trava, fila de aprendizados) e em `pipeline-status.sh` (`--run-dir`). O fluxo interativo não muda de comportamento.

**Tech Stack:** Markdown (personas e comandos), Bash (Git Bash no Windows), testes `*.test.sh` rodados por `tests/run-all.sh`.

**Spec:** `docs/superpowers/specs/2026-12-07-time-de-agentes-autonomos-design.md`

## Global Constraints

- Este repositório é só fonte de templates; nada "roda" aqui.
- Código, identificadores, nomes de comando de script e comentários de script em inglês; documentos de persona em português.
- Commits, PR e branch sem qualquer menção a IA como autora.
- Comando novo em `commands/` exige: espelho idêntico em `.claude/commands/`, skill em `gemini/skills/<nome>/SKILL.md` com `prefixo explícito "<nome>` na description, e dispatchers de Codex/Cursor gerados por `bash scripts/gen-command-dispatchers.sh generate`.
- Documento novo em `agentes/` que não é persona entra em `DOC_ONLY` de `tests/engine-parity.test.sh`.
- Fora do Claude Code, nunca passar nome de modelo Claude.
- O fluxo interativo (`/orquestrador`, `/orquestrador-refinar`) mantém o comportamento e os testes atuais.
- Linha de base dos testes (Windows, antes das mudanças): 33 suítes passam, 9 falham por ambiente (`claude/continuidade/**` x5, `install.test.sh`, `scripts/gen-command-dispatchers.test.sh`, `scripts/init-manifest-diff.test.sh`, `tests/board.test.sh`). Nenhuma suíte que passa hoje pode passar a falhar. Testes novos de `board.sh` vão em arquivo próprio, para não herdar a falha de ambiente de `tests/board.test.sh`.
- Status finais, exatamente: `STATUS=CONCLUIDO`, `STATUS=AGUARDANDO_RESPOSTA`, `STATUS=ENTRADA_INSUFICIENTE`, `STATUS=PRECISA_DE_HUMANO`, `STATUS=FALHOU`.
- Teto: 2 rodadas de perguntas por card; meta de até 7 perguntas por rodada.

## Review Focus

- Chamada repetida antes de o dono responder: deve encerrar em `AGUARDANDO_RESPOSTA` sem contar rodada (regra em `AUTONOMO.md`, "Retomada"; coberto por asserção de texto na Task 3).
- Duas chamadas simultâneas para o mesmo card: a segunda falha na trava sem tocar no trabalho da primeira (Task 1, teste de `lock`).
- Trava abandonada por execução que caiu: é assumida depois do tempo máximo (Task 1, teste com trava antiga).
- Referência externa com espaços, `#` ou barra (ex.: `Pessoal/TaskNexus 345`): a busca casa pelo valor inteiro, não por prefixo (Task 1, teste `find-external` com `345` vs `3456`).
- Quadro compartilhado (`.agents-shared/`): pasta de trabalho, trava e fila de aprendizados não podem ser commitadas por engano (Task 1: `run/`, `.lock/` e `aprendizados-candidatos.md` ignorados por `.gitignore` gerado no `share`).

---

### Task 1: Suporte determinístico em `board.sh`

**Files:**
- Modify: `agentes/scripts/board.sh`
- Test: `tests/board-autonomous.test.sh` (novo)

**Interfaces:**
- Produces (comandos novos, todos aceitam `--root DIR` como os atuais):
  - `board.sh set <id> Externo <ref...>` e `board.sh set <id> Fechamento <valor...>` — `Externo` e `Fechamento` entram em `FIELDS`.
  - `board.sh find-external <ref...>` — imprime o id do cartão cujo campo `Externo` é exatamente `<ref>` (comparação do valor inteiro, sem espaços nas pontas); exit 1 e nada em stdout se não houver. Mais de um: imprime o atualizado mais recentemente.
  - `board.sh run-dir <id>` — cria se preciso e imprime `<board_dir>/tarefas/<id>/run`.
  - `board.sh lock <id> [max-age-minutes]` — trava atômica via `mkdir <card>/.lock`; grava `<card>/.lock/created` com epoch. Exit 0 ao adquirir; exit 1 com mensagem `cartão em execução: <id>` se já travado e mais novo que `max-age-minutes` (padrão 180); trava mais velha é assumida (exit 0, loga `trava abandonada assumida` no cartão).
  - `board.sh unlock <id> <token>` — remove a trava só se `<token>` (impresso pelo `lock`) ainda é o dono; idempotente.
  - `board.sh claim <ref> <slug> <title...>` — acha ou cria o cartão da referência externa de forma atômica; imprime `existing <id>` ou `new <id>`.
  - `Rodada` entra em `FIELDS` (contador de rodadas de perguntas).
  - `board.sh learn <id> <PERSONA.md> <rule...>` — acrescenta `- <data> (persona: <PERSONA.md>): <rule>` em `<card>/aprendizados-candidatos.md`.
  - `board.sh learnings` — imprime todas as candidatas de todos os cartões, prefixadas pelo id; "nenhuma candidata" se vazio.
  - `share` passa a gravar `<SHARED_DIR>/.gitignore` com `tarefas/*/run/`, `tarefas/*/.lock/` e `tarefas/*/aprendizados-candidatos.md`.

- [ ] **Step 1:** Escrever `tests/board-autonomous.test.sh` no estilo de `tests/board.test.sh` (repo temporário, `pass`/`bad`), com: `set Externo` grava o campo; `find-external 345` acha o id e `find-external 34` sai 1; ref com espaço e barra; `run-dir` cria e imprime o caminho dentro do cartão; dois cartões têm `run-dir` diferentes; `lock` duas vezes → segunda sai 1; `unlock` libera; trava com `created` de 4h atrás é assumida; `learn` + `learnings` listam a candidata com o id; `share` gera o `.gitignore` e `git status --porcelain` não mostra `run/`.
- [ ] **Step 2:** Rodar `bash tests/board-autonomous.test.sh` — esperado: FAIL (comandos inexistentes).
- [ ] **Step 3:** Implementar os comandos em `board.sh` e atualizar o cabeçalho de uso.
- [ ] **Step 4:** Rodar o teste novo (PASS) e `bash tests/board.test.sh` (mesmas falhas da linha de base, nenhuma nova).
- [ ] **Step 5:** Commit `feat(board): external ref lookup, per-card run dir, lock and learning queue`.

### Task 2: `pipeline-status.sh --run-dir`

**Files:**
- Modify: `agentes/scripts/pipeline-status.sh`
- Test: `tests/board-autonomous.test.sh` (mesmo arquivo, bloco próprio)

**Interfaces:**
- Produces: `pipeline-status.sh --run-dir <dir>` lê `<dir>/PIPELINE-STATE.md` e lista as saídas de `<dir>/` (exceto o próprio estado), imprimindo os caminhos reais. Sem `--run-dir`, comportamento idêntico ao atual (`[raiz]` posicional).

- [ ] **Step 1:** Teste: sem estado em `--run-dir` → "nenhum pipeline em aberto"; com estado válido e `01-analista.md` → resumo cita o arquivo com o caminho do run dir; estado global em `.agents/` de outro pipeline não aparece.
- [ ] **Step 2:** Rodar — FAIL. **Step 3:** Implementar. **Step 4:** Rodar o teste novo e `bash tests/pipeline-state.test.sh` — PASS.
- [ ] **Step 5:** Commit `feat(pipeline-status): read state from a per-card run dir`.

### Task 3: `agentes/AUTONOMO.md` (contrato comum)

**Files:**
- Create: `agentes/AUTONOMO.md`
- Modify: `agentes/ORQUESTRADOR.md` (tabela de documentos sob demanda), `agentes/PIPELINE.md` (lista de documentos sob demanda), `tests/engine-parity.test.sh` (`DOC_ONLY`), contagens de arquivos em `README.md` / `claude/skills/init-project/SKILL.md` e testes que as conferem
- Test: `tests/autonomo.test.sh` (novo)

**Interfaces:**
- Produces: títulos de seção que as próximas tarefas citam — "A instrução que chega", "Regras de não parada", "Decisão pendente no modo autônomo", "Perguntas no canal", "Linha de status", "Retomada", "Estado por cartão", "Limites fixos", "Modelo de instrução para a plataforma".

Conteúdo: as regras da parte A do spec, na íntegra, usando os comandos da Task 1 (`find-external`, `run-dir`, `lock`/`unlock`, `learn`). O arquivo não cita nomes de ferramentas de nenhuma plataforma: os canais vêm da instrução.

- [ ] **Step 1:** `tests/autonomo.test.sh` com `check` de: os 5 status literais; "sem contar rodada"; "2 rodadas"; `board.sh find-external`, `board.sh lock`, `board.sh run-dir`, `board.sh learn`; "Nunca fazer merge"; `ORQUESTRADOR.md` e `PIPELINE.md` apontando `.agents/AUTONOMO.md`; ausência de `mcp__` e de `perguntar_card` em `agentes/`.
- [ ] **Step 2:** Rodar — FAIL. **Step 3:** Escrever o documento e as referências. **Step 4:** Rodar `tests/autonomo.test.sh`, `tests/engine-parity.test.sh` e as suítes que conferem contagens — PASS.
- [ ] **Step 5:** Commit `feat(autonomo): common contract for autonomous commands`.

### Task 4: Refinamento autônomo

**Files:**
- Modify: `agentes/REFINAMENTO-FLOW.md` (seção nova "Modo autônomo (/orquestrador-refinamento)")
- Create: `commands/orquestrador-refinamento.md`, `.claude/commands/orquestrador-refinamento.md` (idêntico), `gemini/skills/orquestrador-refinamento/SKILL.md`
- Generate: `codex/skills/orquestrador-refinamento/**`, `cursor/skills/orquestrador-refinamento/SKILL.md`
- Modify: listas de comandos em `AGENTS.md`, `README.md`, `codex/AGENTS-block.md`, `gemini/README.md`, `claude/skills/init-project/SKILL.md` ("10 comandos" → "11 comandos") e `tests/time-design.test.sh:86`
- Test: `tests/autonomo.test.sh`

**Interfaces:**
- Consumes: seções de `AUTONOMO.md` (Task 3); comandos de `board.sh` (Task 1); `pipeline-status.sh --run-dir` (Task 2).
- Produces: comando `/orquestrador-refinamento <instrução>`; tabela de tamanho → etapas (Trivial, Pequeno, Padrão, Grande) na seção nova.

Fluxo da seção: os 8 passos da parte B do spec. A seção existente "/orquestrador-refinar (só refinamento)" e o gate interativo ficam intactos.

- [ ] **Step 1:** Acrescentar a `tests/autonomo.test.sh`: comando existe e manda ler `AUTONOMO.md` e `REFINAMENTO-FLOW.md`; seção "Modo autônomo" tem a tabela com os 4 tamanhos, "AGUARDANDO_RESPOSTA", "Decisões que o desenvolvimento tomará sozinho"; comando proíbe Dev/QA/Revisor/Segurança; skill gemini com o prefixo explícito; `commands/orquestrador-refinar.md` continua com "assistente de configuração".
- [ ] **Step 2:** Rodar — FAIL. **Step 3:** Escrever seção, comando, espelho e skill gemini; rodar `bash scripts/gen-command-dispatchers.sh generate`; atualizar as listas.
- [ ] **Step 4:** Rodar `tests/autonomo.test.sh`, `tests/engine-parity.test.sh`, `tests/mirror-parity.test.sh`, `tests/refinement.test.sh`, `tests/time-design.test.sh`, `tests/codex-cursor-skills.test.sh`, `tests/gemini-skills.test.sh` — PASS.
- [ ] **Step 5:** Commit `feat(refinamento): autonomous refinement command`.

### Task 5: Melhorias de qualidade (parte C do spec)

**Files:**
- Modify: `agentes/ORQUESTRADOR.md` (item 3 do disparo; "Aprendizado por feedback"), `agentes/PIPELINE.md` ("Saídas das etapas"), `agentes/TL.md`, `agentes/APRENDIZADOS.md`, espelhos em `gemini/skills/orquestrador/SKILL.md` e `gemini/skills/tl/SKILL.md`, `tests/engine-parity.test.sh` (`ESSENTIALS` do TL)
- Test: `tests/autonomo.test.sh`

**Interfaces:**
- Produces:
  - `00-sessao.md` na pasta de saídas (campos: `Modo`, `Tamanho`, `Tier`, `Perfil`, `Etapas ativas`), incluído em todo disparo, nos dois modos.
  - Seção `### Auto-verificação antes de entregar` no TL, exigindo que cada comando de verificação cite onde foi encontrado e que comando inexistente vire "nenhum disponível — {motivo}".
  - Fila de candidatas: interativo grava em `.agents/.aprendizados-candidatos.md` no momento da detecção e continua perguntando regra a regra no resumo final; autônomo grava via `board.sh learn` e nunca pergunta. Pergunta que precisou de segunda rodada vira candidata para `ANTECIPADOR.md`.

- [ ] **Step 1:** Asserções em `tests/autonomo.test.sh` para os três itens, nos lados Claude e Gemini. **Step 2:** FAIL. **Step 3:** Editar. **Step 4:** Rodar `tests/autonomo.test.sh`, `tests/aprendizado-feedback.test.sh`, `tests/handoffs.test.sh`, `tests/engine-parity.test.sh` — PASS.
- [ ] **Step 5:** Commit `feat(pipeline): session context file, TL self-check and persisted learning candidates`.

### Task 6: Documentação e verificação final

**Files:**
- Modify: `README.md` (seção curta "Modo autônomo")
- Commit dos documentos de spec e deste plano

- [ ] **Step 1:** Escrever a seção do README (o que é, modelo de instrução, status, link para `AUTONOMO.md`).
- [ ] **Step 2:** Rodar `bash tests/run-all.sh` e comparar com a linha de base: as mesmas 9 suítes de ambiente podem falhar; nenhuma outra.
- [ ] **Step 3:** Commit `docs: autonomous mode design, plan and README`.
- [ ] **Step 4:** Push e abertura do PR.

O ensaio real descrito no spec (cards de verdade num projeto com `.agents/` atualizado) depende de o dono atualizar o projeto-alvo e escolher os cards; fica registrado no PR como validação pendente.

## Ajustes depois da revisão do branch

A revisão independente do diff levou a mudanças em relação às interfaces
acima: a trava passou a ter dono (token) e a respeitar trava recém-criada;
`claim` substituiu o par `find-external` + `new` no fluxo; decisões
provisórias ficam em `$RUN/00-provisorias.md` (o Refinador copia
`00-decisoes.md` para `answer`); a rodada de perguntas é gravada no campo
`Rodada`; a retomada decide por estado gravado, incluindo execução
interrompida e `PRECISA_DE_HUMANO` (`Status bloqueada`); o Antecipador
grava no caminho indicado pelo Orquestrador.
