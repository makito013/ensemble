# Time de Refinamento

Carregado sob demanda: pelo Orquestrador quando alguma etapa de
planejamento (2-6) está ativa, e pelo `/orquestrador-refinar`. Modelos:
`~/agentes-pipeline/agentes/MODELOS.md`. Quadro de tarefas: `~/agentes-pipeline/agentes/QUADRO.md`.

## O que é e por quê

O Time de Refinamento são as etapas de planejamento que rodaram (Analista,
PO, Arquiteto, BDD, Designer, TL), o **Antecipador** (pre-mortem do plano,
quando roda) **e o Refinador**, que fecha o time
consolidando tudo num documento único, com layout fixo, que o dev lê antes
de começar: **o quê, onde, por quê, como, e as dúvidas que precisam de
resposta antes**. O Dev só começa com o refinamento aprovado e sem dúvida
bloqueante aberta — a pergunta cara ("era pra vincular a conta ou pedir
senha?") acontece antes do código, não na revisão.

O documento tem duas formas, sempre na pasta do cartão no quadro
(`<quadro>/tarefas/<id>/`):

- `refinamento.json` — os dados (formato em `~/agentes-pipeline/agentes/REFINADOR.md`). É o
  que se edita.
- `refinamento.html` — gerado pelo script a partir do JSON e do template
  fixo `~/agentes-pipeline/agentes/scripts/refinement-template.html`. Nunca é escrito à mão,
  nem por LLM: o layout é sempre o mesmo, só os dados mudam.

## Sequência

0. **Antecipador** (`~/agentes-pipeline/agentes/ANTECIPADOR.md`, `model: "opus"`), depois da
   última etapa de planejamento ativa. Roda sempre no
   `/orquestrador-refinar`; no `/orquestrador`, em tier `critical` com o
   TL ativo ou quando o usuário pede ("pre-mortem", "antecipar
   problemas"). Recebe demanda,
   decisões, `01`..`06` e `CONTEXTO.md`; grava `06b-antecipador.md`. Faz o
   pre-mortem: simula a implementação contra o código real e transforma o
   que o Dev perguntaria no meio do caminho em dúvidas agora ou em
   contingências pré-autorizadas. Decisões pendentes dele seguem o
   contrato de sempre (pergunte, grave em `00-decisoes.md`, redispare).
1. Depois da última etapa de planejamento ativa (e do Antecipador, se
   rodou), dispare o **Refinador**
   (`~/agentes-pipeline/agentes/REFINADOR.md`, `model: "sonnet"`) com os caminhos de sempre
   (demanda, decisões, `01`..`06` e `06b-antecipador` que existirem,
   `CONTEXTO.md`) + o
   caminho de saída `<quadro>/tarefas/<id>/refinamento.json`.
2. Renderize (determinístico):
   `node ~/agentes-pipeline/agentes/scripts/render-refinement.mjs <dir>/refinamento.json <dir>/refinamento.html`
   - `0` → pronto para desenvolvimento;
   - `3` → renderizado, com dúvidas bloqueantes sem resposta (o script
     lista quais);
   - `1` → JSON inválido: redispare o Refinador **uma vez** com os erros
     impressos pelo script; persistindo, escale ao usuário.
   - Sem `node` no ambiente: avise, mantenha o JSON e apresente as dúvidas
     em texto — o gate vale do mesmo jeito.
3. Rode `bash ~/agentes-pipeline/agentes/scripts/board.sh related --except <id> <caminhos do "where">`.
   `CONFLITO` = outra tarefa em andamento mexe nos mesmos arquivos: entra
   no gate como aviso. Cartões `RELACIONADA` concluídos entram no handoff do
   Dev como contexto (decisões já tomadas naquela área).

## Gate de refinamento (antes do Dev, obrigatório)

Pare e mostre ao usuário, numa mensagem: o caminho do `refinamento.html`
(sugira abrir no navegador), o resumo, a contagem do "onde" (criar /
alterar / remover), os conflitos do quadro, as **contingências** (o que o
Dev vai decidir sozinho — aprovar o documento aprova essas decisões; o
usuário pode trocar ou remover qualquer uma antes) e as **dúvidas
bloqueantes**, cada uma com opções e recomendação. Com ferramenta de pergunta com opções
(no Claude Code, `AskUserQuestion`), pergunte as dúvidas por ela — até 4
por chamada, recomendação primeiro.

Com as respostas:
1. Grave-as em `00-decisoes.md` e no `refinamento.json` (`answer` +
   `answeredBy`: `<autor> <data>`) — edição direta do JSON, sem subagente.
2. Renderize de novo. Saída `0` → peça a aprovação final: *"Refinamento
   aprovado — seguir para o desenvolvimento?"*
3. Resposta que contraria o que o plano assumiu (o usuário escolheu a
   opção que o TL/Arquiteto não usou) → redispare a etapa afetada com a
   decisão e depois o Refinador. Teto: 2 voltas de refinamento; na 3ª,
   apresente o que não fecha e deixe o usuário decidir.

Exceção: tier `spike` com saída `0` pode pular a aprovação final.

## Depois de aprovado

- `bash ~/agentes-pipeline/agentes/scripts/board.sh attach <id> .agents/.pipeline-run/0[1-6]*.md`
  — o planejamento integral vai para `<dir>/planejamento/`, ao lado do
  documento, para qualquer dev (ou outra máquina) retomar dali.
- `board.sh set <id> Refinamento refinamento.html` e preencha no
  `CARTAO.md` as seções "Resumo", "Onde" e "Critérios de aceitação" a
  partir do JSON (resumo, não cópia).
- Status: `pronto` se o fluxo termina aqui (`/orquestrador-refinar`);
  `em-andamento` se o Dev vem em seguida.
- **Handoff do Dev:** além do que a matriz de handoff manda, o Dev recebe
  `refinamento.json` — as respostas das dúvidas são decisões fechadas, as
  contingências são decisões pré-autorizadas e o "where" é o escopo
  esperado de arquivos (ver "Desenvolvimento sem perguntas"). O Revisor recebe o mesmo
  arquivo (arquivo alterado fora do "where" sem justificativa do Dev é
  ressalva de escopo).

## Desenvolvimento sem perguntas

O refinamento aprovado é o contrato do desenvolvimento, por mais que ele
demore ou mude de mãos. Quando o Dev devolve uma decisão pendente numa
tarefa com `refinamento.json`, o Orquestrador **consulta o documento antes
de consultar o usuário**:

1. A dúvida já tem resposta (`questions[].answer`) ou casa com o gatilho
   de uma contingência (`contingencies[].when`) → redispare o Dev citando o
   item (`D2`, `C1`), sem perguntar ao usuário. Registre no log do cartão.
2. A contingência manda parar (`escalateIf` atingido) ou nada no documento
   cobre a dúvida → aí sim pergunte ao usuário. Grave a resposta em
   `00-decisoes.md` **e** no `refinamento.json` (como dúvida nova, já
   respondida) e renderize de novo: a próxima pessoa a pegar a tarefa não
   repete a pergunta.

Uma dúvida que chega ao usuário durante o desenvolvimento é uma lacuna do
refinamento: registre-a como regra de aprendizado candidata (persona:
`ANTECIPADOR.md`, ver `~/agentes-pipeline/agentes/APRENDIZADOS.md`) para o pre-mortem cobrir
esse tipo de problema na próxima.

## /orquestrador-refinar (só refinamento)

Mesmo assistente do `/orquestrador`, com o passo "Time" limitado às
etapas de planejamento (Analista + 2-6; o passo de revisão não aparece) e
o Antecipador sempre ativo — o objetivo do modo é deixar a tarefa pronta
para alguém desenvolver depois sem voltar a perguntar. O
pipeline termina no gate aprovado: cartão em `pronto`, `PIPELINE-STATE.md`
arquivado como em qualquer fim de pipeline. Serve para refinar várias
tarefas antes (inclusive para outro dev desenvolver) e para o time revisar
o `refinamento.html` antes de alguém pegar a tarefa.

## Pegar uma tarefa já refinada

`/orquestrador <id>` (ou "pegar a tarefa <id>"), com o cartão em `pronto`:
o assistente pula o planejamento — o passo "Time" oferece só as etapas
7-10 — e o Dev recebe `<dir>/planejamento/*.md` + `refinamento.json` no
lugar das saídas `01`..`06`. Antes, rode o renderizador: saída `3`
(alguém reabriu uma dúvida) volta ao gate. Cartão `em-andamento` com outro
responsável → avise quem está com ele e pergunte se assume mesmo assim. Ao
assumir: `board.sh set <id> Responsável <você>`, `Branch <branch atual>` e
`Status em-andamento`.

## Modo autônomo (/orquestrador-refinamento)

Refinamento sem ninguém no chat: chamado por uma plataforma com a instrução
pronta. As regras comuns (instrução, não parada, decisão pendente,
perguntas, linha de status, estado por cartão, retomada, limites) estão em
`~/agentes-pipeline/agentes/AUTONOMO.md` — leia-o antes. Aqui só o que é próprio do
refinamento. Onde esta seção contradiz o resto deste documento (gate,
aprovação final, assistente), vale esta.

1. **Entrada e retomada.** Extraia demanda, cartão, canais e fechamento.
   `board.sh claim` acha ou cria o cartão local; depois `board.sh lock` e a
   pasta `$RUN` ("Estado por cartão"). `existing` → tabela de "Retomada".
   `new` → demanda verbatim em `$RUN/00-demanda.md`.
2. **Tamanho.** Leitura rasa da demanda e do código. O tamanho define as
   etapas; grave-o com a justificativa em `$RUN/00-sessao.md` e no log do
   cartão. Tier: critério de `~/agentes-pipeline/agentes/PIPELINE.md`, "Tier da demanda".

   | Tamanho | Exemplo | Etapas |
   |---------|---------|--------|
   | Trivial | texto, config, ajuste de uma linha | Analista, Refinador |
   | Pequeno | bug localizado, ajuste em uma tela, funcionalidade nova contida em um ou dois arquivos, sem mudar dados nem contratos | Analista, TL, Antecipador, Refinador |
   | Padrão | funcionalidade nova | Analista, PO, TL, Antecipador, Refinador; Designer se há interface; Arquiteto se muda dados ou contratos |
   | Grande | várias áreas ou risco alto | Analista, PO, Arquiteto, BDD, Designer (se há interface), TL, Antecipador, Refinador |

   `.agents/TEAM.md`, se existir, só acrescenta etapas; nunca tira o
   Analista nem o Refinador. Grande demais para um cartão só: refine o que
   der e leve a divisão como pergunta — não crie cartões.
3. **Etapas.** Subagentes isolados, como sempre, com caminhos dentro de
   `$RUN/`. O gate pós-Analista não para: o entendimento dele vai para o
   documento e as pendências seguem "Decisão pendente no modo autônomo".
4. **Protótipo.** Com interface envolvida e tamanho Padrão ou Grande: um
   protótipo HTML estático, pela mecânica de protótipos de
   `~/agentes-pipeline/agentes/PLAN-FLOW.md` (um só, sem variações), gravado na pasta do
   cartão. O Time de Design só entra se a instrução pedir.
5. **Refinador e render.** `refinamento.json` na pasta do cartão e
   `render-refinement.mjs`, como na "Sequência". O Refinador recebe também
   `$RUN/00-provisorias.md`: cada provisória entra em `questions[]` com
   `blocking: true`, a recomendação e **sem** `answer`. Antes de
   renderizar, confira no JSON que nenhuma provisória ganhou `answer`; se
   ganhou, apague o `answer` você mesmo (edição direta, sem subagente).
   - `1` → redispare o Refinador uma vez com os erros; persistindo,
     `STATUS=FALHOU`.
   - `3` → rodada de perguntas (passo 6).
   - `0` → entrega (passo 8).
6. **Rodada de perguntas.** `Rodada` já é 2? Não registre uma terceira:
   `PRECISA_DE_HUMANO` ("Limites fixos"). Senão, registre todas pelo canal,
   anexe o `refinamento.html` como rascunho (e o protótipo),
   `board.sh set <id> Rodada <n>`, atualize a "Próxima ação concreta" de
   `$RUN/PIPELINE-STATE.md` para "ler as respostas", `board.sh unlock` e
   encerre com `STATUS=AGUARDANDO_RESPOSTA`.
7. **Retomada com respostas.** Grave cada resposta em `$RUN/00-decisoes.md`
   e no `refinamento.json` (`answer` + `answeredBy`) e tire-a de
   `$RUN/00-provisorias.md`. Resposta igual à provisória: nada a refazer. Resposta que contraria a provisória:
   redispare só a etapa afetada e depois o Refinador. Renderize de novo.
   Cada pergunta que precisou de segunda rodada vira candidata de
   aprendizado para `ANTECIPADOR.md` (`board.sh learn`).
8. **Entrega.** Pelo canal:
   - descrição do cartão reescrita a partir do JSON (resumo, não cópia):
     **O quê**, **Onde**, **Critérios de aceitação**, **Decisões que o
     desenvolvimento tomará sozinho** (as contingências) e os avisos
     (`CONFLITO` do `board.sh related`, suposições adotadas);
   - `refinamento.html` final e protótipo anexados.

   No cartão local: `board.sh attach <id> $RUN/0[1-6]*.md`, "Resumo", "Onde"
   e "Critérios de aceitação" preenchidos, `Refinamento refinamento.html`,
   `Status pronto`, e a descrição entregue gravada em
   `<pasta do cartão>/entrega.md`. Depois o fechamento da instrução,
   `board.sh set <id> Fechamento feito`, `board.sh unlock` e
   `STATUS=CONCLUIDO`.

Não há aprovação final: o controle do dono é o cartão refinado (as
contingências estão na descrição, antes de o cartão avançar) e, depois, o
PR. Nunca dispare Dev, QA, Revisor ou Segurança, nem crie branch, neste
modo.
