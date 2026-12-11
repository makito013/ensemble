# Time de agentes autônomos — desenho geral e fatia 1 (base comum + refinamento)

Data: 2026-12-07

## Intenção e porquê

Hoje o dono do repositório usa o `/orquestrador` para tudo e é interrompido o
tempo todo: o fluxo tem 17 pontos de parada no chat e nenhum modo sem
supervisão. Ele quer deixar de ser o operador do pipeline.

A plataforma dele (TaskNexus / Escritório) vai cuidar da automação: crons
verificam as colunas do board, escolhem o card, montam a instrução completa
(incluindo o que fazer com o card no fim) e chamam um comando. **Este
repositório entrega o time de agentes que esses comandos acionam.** Cada
agente recebe a instrução pronta, faz o trabalho inteiro sem ninguém no chat
e devolve um resultado que a plataforma consegue ler.

Há um segundo objetivo, de mesmo peso: **melhorar a qualidade das personas**.
O estudo que antecedeu este documento (repositório `affaan-m/ecc`, cinco
vídeos do canal Maestros da IA e uma auditoria das personas atuais) convergiu
num ponto: a qualidade de um agente vem da etapa de verificação, não do
prompt. Autonomia sobre verificação fraca só produz resultado ruim mais
rápido. Por isso as melhorias de qualidade entram junto com cada fatia, onde
são necessárias, e não num projeto separado.

## Objetivos

- Cada responsabilidade tem um comando próprio, chamável pela plataforma.
- Nenhum agente para no chat. Dúvida real vira pergunta registrada no card.
- O resultado de cada execução termina numa linha de status legível por
  máquina.
- Chamado de novo no mesmo card, o agente retoma de onde parou.
- As personas ficam mais verificáveis e mais enxutas a cada fatia.

## Fora do escopo

- Agendamento, cron, leitura de colunas, escolha de card, montagem da
  instrução: tudo isso é da plataforma.
- Merge, deploy e fechamento de card como "feito". O limite de autonomia é o
  PR aberto.
- Copiar o catálogo do ECC, o sistema de "instincts" dele ou a
  infraestrutura de hooks dele.

## O que tornaria isto um fracasso mesmo funcionando

- O agente assumir algo em silêncio para não ter de perguntar.
- O agente perguntar no chat, onde ninguém está olhando, e ficar parado.
- Perguntas no card que só fazem sentido para quem leu a conversa.
- As personas incharem: cada regra nova de autonomia colada em dez arquivos.
- Os templates passarem a depender dos nomes das ferramentas do Escritório.
  O repositório é fonte de templates para outras máquinas e engines.
- O fluxo interativo atual quebrar para quem ainda o usa.

## Restrições

- O repositório é só fonte de templates (`agentes/`, `commands/`,
  `gemini/`, `codex/`, `cursor/`). Nada "roda" aqui.
- Código, identificadores e nomes de arquivo de script em inglês; documentos
  de persona em português, como os atuais.
- Commits, PRs e branches sem qualquer menção a IA como autora.
- Paridade entre engines: comandos novos em `commands/` precisam dos
  dispatchers gerados por `scripts/gen-command-dispatchers.sh` e do espelho
  em `gemini/skills/`; `tests/run-all.sh` precisa continuar passando.
- Fora do Claude Code, nunca passar nome de modelo Claude (`MODELOS.md`).
- Windows é a máquina principal: scripts em bash (Git Bash) ou Node, como
  os atuais.

## Abordagens consideradas

- **A. Fundação primeiro.** Arrumar verificação e contratos de todas as
  personas e só depois ligar a autonomia. Mais sólido, mas semanas sem
  alívio para a dor principal.
- **B. Autonomia primeiro.** Ligar o modo sem parada sobre as personas
  atuais. Alívio imediato, mas PRs chegando com QA que não testa o sistema
  rodando e veredito que nenhum script consegue ler.
- **C. Uma responsabilidade por vez, já no padrão novo. (Escolhida.)**
  Cada fatia entrega um agente utilizável e leva junto as melhorias de
  qualidade de que ele depende. Começa pelo refinamento, que não escreve
  código do produto e tem o menor risco.

O dono escolheu C. Também decidiu: limite de autonomia até o PR aberto; a
fase de mapear a solução continua fazendo perguntas, só que no card; a
automação é da plataforma, não dos agentes.

## O time (visão geral)

| Fatia | Comando | Responsabilidade | Situação |
|---|---|---|---|
| 1 | `/orquestrador-refinamento` | Refinar um card: plano, critérios, protótipo, perguntas | Existe como fluxo interativo; ganha modo autônomo |
| 2 | `/orquestrador-dev` | Levar um card refinado até o PR aberto | Existe dentro do `/orquestrador`; vira comando próprio |
| 2 | `/orquestrador-qa` | Testar no navegador cada critério de aceitação, com evidência | Novo |
| 2 | `/orquestrador-ajustar-pr` | Aplicar os comentários de revisão de um PR | Novo |
| 2 | `/orquestrador-pr`, `/orquestrador-fix` | Revisar PR; investigar e corrigir bug | Existem; ganham o contrato comum |
| 3 | `/orquestrador-erros` | Diagnosticar erros a partir de logs (AWS) | Novo |
| 4 | `/orquestrador-ideias` | Analisar o sistema e propor ideias, com conselho de agentes | Novo |
| 4 | `/orquestrador-lapidar` | Melhorar uma ideia do dono, com o mesmo conselho | Novo |
| 4 | `/orquestrador-plan` | Amadurecer ideia grande em opções e protótipos | Existe; a entrevista vira perguntas no card |
| 5 | `/orquestrador-triagem` | Classificar um card cru: tipo, tamanho, agente indicado | Novo |
| 5 | `/orquestrador-retro` | Ler o histórico e propor mudanças nas personas | Novo |
| 5 | `/orquestrador-docs` | Atualizar documentação e contexto depois da entrega | Novo |

**Este documento detalha só a fatia 1.** Cada fatia seguinte ganha o próprio
documento de desenho quando chegar a vez, porque as decisões de uma fatia
mudam com o que a anterior ensinar. Em especial, os agentes novos devem
nascer de uma execução real acompanhada (fazer o trabalho num card de
verdade até o resultado ficar bom) e só então virar persona.

Melhorias de qualidade já mapeadas para as fatias seguintes, para não se
perderem:

- Fatia 2: veredito de QA/Revisor/Segurança na primeira linha, legível por
  script; `verify.sh` que roda os comandos de verificação e reprova por
  código de saída; Revisor sem o relatório do Dev; subagentes nativos em
  `.claude/agents/` com ferramentas restritas; snapshot-base por fase;
  contrato da Segurança no nível do Revisor; orquestrador fino, com a
  mecânica de disparo em script; paradas por platô.
- Fatia 3: filtro de logs por script antes de qualquer leitura por modelo.
- Fatia 4: conselho com posições escritas às cegas e a maior discordância
  exposta; opção de vozes em outro modelo (Codex, Gemini).
- Fatia 5: casos-ouro por persona rodados antes e depois de cada mudança;
  filtro Salvar / Absorver / Descartar para aprendizados; calibração de
  modelo e esforço por etapa com teste.

## Fatia 1, parte A — contrato comum do modo autônomo

Um documento novo, `agentes/AUTONOMO.md`, lido por todo comando autônomo.
Ele é a única fonte dessas regras; as personas não as repetem.

### A instrução que chega

A plataforma manda o comando seguido de texto livre. O contrato reconhece
quatro informações nesse texto, em qualquer ordem e redação:

1. **A demanda**: título e descrição do card, ou o pedido em si.
2. **A referência do card** (por exemplo "card 345"), quando houver.
3. **Os canais**: como registrar perguntas, anexar arquivos, atualizar a
   descrição e ler respostas (por exemplo, quais ferramentas usar).
4. **O fechamento**: o que fazer ao concluir (por exemplo "mova o card 345
   para refinado").

`AUTONOMO.md` traz um modelo de instrução recomendado, para o dono
configurar na plataforma, mas o agente não exige esse formato.

Sem referência de card, o comando roda do mesmo jeito em modo autônomo: as
perguntas saem todas juntas na mensagem final e as entregas ficam no quadro
em arquivos (`.agents/quadro/`). Isso serve ao uso manual.

### Regras de não parada

- Nunca usar ferramenta de pergunta ao usuário nem encerrar esperando
  resposta no chat.
- As escolhas que o assistente de configuração fazia viram padrões:
  - time e rigor saem do tamanho estimado da demanda (tabela na parte B),
    respeitando `.agents/TEAM.md` quando existir;
  - número de revisores e modelos seguem os padrões de `PIPELINE.md` e
    `MODELOS.md`;
  - Time de Design só quando a instrução pedir;
  - quadro: o que já existir; se não existir, local.
- Pipeline em aberto de outra tarefa: arquivar (nunca apagar) e seguir.
  Pipeline em aberto da mesma tarefa: retomar.
- Decisão pendente de um subagente não interrompe o fluxo. O orquestrador
  a classifica:
  - **assumível** (barata de reverter, sem impacto em escopo, dados ou
    segurança): adota a recomendação e registra como suposição visível no
    documento;
  - **bloqueante**: adota a recomendação como *provisória*, segue adiante e
    acumula a pergunta. Assim uma rodada reúne as perguntas de todas as
    etapas e o dono responde uma vez só.
- Regras de aprendizado candidatas nunca são perguntadas: são gravadas na
  hora em arquivo (ver parte C).

### Padrão de escrita das perguntas

Quem responde lê o card fora do contexto do chat. Cada pergunta:

- se explica sozinha, em frases curtas e sem jargão interno do pipeline;
- traz as opções, a recomendada primeiro, e o que muda em cada uma;
- diz o que foi assumido provisoriamente enquanto a resposta não vem.

Meta: até 7 perguntas por rodada. Mais que isso é sinal de que o card
precisa ser dividido, e o agente diz isso.

### Linha de status

A última linha da mensagem final é sempre uma destas, seguida na mesma
linha de um resumo de até 200 caracteres:

| Status | Significado | Fechamento da instrução |
|---|---|---|
| `STATUS=CONCLUIDO` | Trabalho entregue | Executado |
| `STATUS=AGUARDANDO_RESPOSTA` | Há perguntas abertas no canal | Não executado |
| `STATUS=ENTRADA_INSUFICIENTE` | Falta algo que nem perguntas resolvem (card não encontrado, projeto sem `.agents/`) | Não executado |
| `STATUS=PRECISA_DE_HUMANO` | Teto de rodadas atingido ou conflito que o agente não deve decidir | Não executado |
| `STATUS=FALHOU` | Erro de execução; o resumo diz qual | Não executado |

O fechamento (mover o card, por exemplo) só acontece em `CONCLUIDO`. Em
qualquer outro status o card fica onde está.

### Retomada

O estado de trabalho continua em arquivos: a pasta do cartão no quadro
(`<quadro>/tarefas/<id>/`) e `.agents/.pipeline-run/`. O cartão local
ganha o campo `Externo`, com a referência do card da plataforma. Ao ser
chamado, o comando procura um cartão local com aquela referência:

- não existe: execução nova;
- existe com perguntas abertas: lê as respostas pelo canal da instrução.
  - Alguma bloqueante ainda sem resposta: encerra de novo em
    `AGUARDANDO_RESPOSTA`, sem refazer trabalho e **sem contar rodada**.
    A plataforma pode chamar quantas vezes quiser antes de o dono
    responder.
  - Todas as bloqueantes respondidas: grava as respostas e continua.
    Pergunta não bloqueante sem resposta não impede a conclusão; a
    suposição provisória fica registrada como suposição.
- existe e já concluído: o card voltou para refinar. O cartão local guarda
  a descrição que o agente entregou; o comando compara com o card atual.
  - Nada mudou e o fechamento não chegou a ser registrado (a execução
    anterior entregou e caiu antes de mover): só executa o fechamento.
  - Nada mudou e o fechamento já foi feito: `CONCLUIDO`, sem refazer.
  - O dono alterou a descrição ou acrescentou algo: trata a mudança como
    correção, redispara as etapas afetadas e o Refinador, e entrega de
    novo. Conta como rodada.

`board.sh` ganha a busca por esse campo.

### Estado por cartão e execuções em paralelo

A plataforma pode rodar vários cards ao mesmo tempo no mesmo projeto, em
qualquer responsabilidade (decisão do dono). Hoje o estado de execução é
único por projeto (`.agents/PIPELINE-STATE.md` e `.agents/.pipeline-run/`),
o que não permite isso. No modo autônomo:

- **Cada execução tem a própria pasta de trabalho, dentro da pasta do
  cartão** (`<quadro>/tarefas/<id>/run/`), com o estado do pipeline e as
  saídas das etapas. Nada de estado global é lido nem escrito.
- O orquestrador passa essa pasta em todo disparo. As personas já recebem
  as saídas anteriores por caminho, então mudam os caminhos, não as
  personas. Os scripts que hoje assumem o caminho fixo
  (`pipeline-status.sh` e os que mais dependerem dele) passam a aceitar a
  pasta como parâmetro; sem parâmetro, mantêm o caminho atual.
- O fluxo interativo continua usando `.agents/PIPELINE-STATE.md` e
  `.agents/.pipeline-run/`, sem mudança.
- Como o estado mora no cartão, "aguardar resposta" não bloqueia nada e a
  retomada não precisa restaurar coisa alguma.
- **Trava por cartão:** duas chamadas simultâneas para o mesmo card não
  podem acontecer. A segunda encerra com `FALHOU` e o resumo "este card já
  está em execução". A trava guarda quando foi criada; trava mais velha
  que o tempo máximo de uma execução é considerada abandonada e assumida.
- **Nenhum arquivo compartilhado é escrito por execuções autônomas.**
  `CONTEXTO.md` não é alterado; candidatas de aprendizado ficam num
  arquivo dentro da pasta do cartão (a fila é a soma desses arquivos); o
  histórico arquivado também fica por cartão.
- **Cards que tocam os mesmos arquivos:** `board.sh related` já detecta
  outra tarefa em andamento na mesma área. No modo autônomo o conflito
  não para o fluxo: entra como aviso na descrição do card.

O refinamento só lê o código do projeto, então execuções paralelas podem
compartilhar a mesma pasta de projeto. O desenvolvimento (fatia 2) vai
precisar de uma cópia de trabalho do código separada por card; a pasta de
trabalho por cartão definida aqui já é a base para isso.

### Uso manual, sem card da plataforma

Sem referência de card, as perguntas saem na mensagem final junto com o id
do cartão local. Para responder, o dono continua na mesma conversa ou
chama `/orquestrador-refinamento <id local>` seguido das respostas em
texto livre. O id local como primeiro argumento é entrada suportada.

### Limites fixos

- Nunca fazer merge, deploy nem push para a branch principal.
- Nunca mover o card para um destino que a instrução não nomeou.
- No máximo 2 rodadas de perguntas por card; a necessidade de uma terceira
  vira `PRECISA_DE_HUMANO`, com o que não fecha descrito no card.

## Fatia 1, parte B — `/orquestrador-refinamento`

Comando novo em `commands/orquestrador-refinamento.md`. Lê `AUTONOMO.md`,
o núcleo do Orquestrador e `REFINAMENTO-FLOW.md`, que ganha a seção "Modo
autônomo" descrita aqui.

O `/orquestrador-refinar` atual (interativo, com assistente e gates)
permanece como está nesta fatia. Decidir se ele some ou vira atalho fica
para depois de o modo autônomo ser usado de verdade.

### Fluxo

```
instrução ─► retomada? ─► tamanho ─► etapas de planejamento ─► Antecipador
                                                                    │
                          ┌─────────────────────────────────────────┘
                          ▼
                      Refinador ─► render ──► 0: entrega e fechamento ─► CONCLUIDO
                                         └──► 3: perguntas no canal  ─► AGUARDANDO_RESPOSTA
```

1. **Entrada.** Extrai demanda, card, canais e fechamento. Grava a demanda
   original em `00-demanda.md` e cria o cartão local com `Externo`.
2. **Tamanho.** Leitura rasa da demanda e do código define o tamanho e,
   com ele, as etapas. A justificativa vai para o log do cartão.

   | Tamanho | Exemplo | Etapas |
   |---|---|---|
   | Trivial | texto, config, ajuste de uma linha | Analista, Refinador |
   | Pequeno | bug localizado, ajuste em uma tela | Analista, TL, Antecipador, Refinador |
   | Padrão | funcionalidade nova | Analista, PO, TL, Antecipador, Refinador; Designer se há interface; Arquiteto se muda dados ou contratos |
   | Grande | várias áreas ou risco alto | todas as de planejamento, Antecipador, Refinador |

   Grande demais para um card só: o agente refina o que der e propõe a
   divisão como pergunta, em vez de criar cards por conta própria.
3. **Etapas.** Rodam como hoje, como subagentes isolados. O gate
   pós-Analista deixa de ser parada: o entendimento do Analista vai para o
   documento e as pendências seguem a regra de decisão pendente da parte A.
4. **Protótipo.** Com interface envolvida e tamanho Padrão ou Grande, o
   fluxo produz um protótipo HTML estático, reaproveitando a mecânica de
   protótipos de `PLAN-FLOW.md`. Um protótipo, não variações.
5. **Refinador e render.** Como hoje: `refinamento.json` e
   `render-refinement.mjs`.
   - Saída `1` (JSON inválido): um redisparo do Refinador com os erros;
     persistindo, `FALHOU`.
   - Saída `3` (há bloqueante sem resposta): rodada de perguntas.
   - Saída `0`: entrega.
6. **Rodada de perguntas.** Registra todas as perguntas pelo canal, anexa o
   `refinamento.html` como rascunho (e o protótipo, se houver) e encerra
   com `AGUARDANDO_RESPOSTA`.
7. **Retomada com respostas.** Grava cada resposta em `00-decisoes.md` e no
   `refinamento.json`. Resposta igual à suposição provisória: nada a
   refazer. Resposta que contraria a suposição: redispara só a etapa
   afetada e depois o Refinador (regra que `REFINAMENTO-FLOW.md` já tem).
   Renderiza de novo.
8. **Entrega.** Pelo canal:
   - descrição do card reescrita a partir do JSON: o quê, onde, critérios
     de aceitação e a seção "Decisões que o desenvolvimento tomará
     sozinho", com as contingências pré-autorizadas;
   - `refinamento.html` final e protótipo anexados;
   - planejamento integral anexado à pasta local do cartão, como hoje.
   Depois executa o fechamento da instrução e encerra com `CONCLUIDO`.

A aprovação final "Refinamento aprovado — seguir para o desenvolvimento?"
não existe no modo autônomo. O ponto de controle do dono passa a ser o
card refinado (ele vê as contingências na descrição antes de o card
avançar) e, no fim, o PR.

Nunca dispara Dev, QA, Revisor ou Segurança, nem cria branch.

## Fatia 1, parte C — melhorias de qualidade que entram junto

São as que o refinamento autônomo precisa para funcionar bem; as demais
ficam nas fatias listadas acima.

1. **Contexto de sessão em arquivo.** Hoje o tier só chega à Segurança,
   mas Analista, Arquiteto, BDD e Dev dependem dele. Passa a existir
   `.agents/.pipeline-run/00-sessao.md` (tamanho, tier, perfil, etapas
   ativas, modo autônomo ou interativo), incluído em todo disparo. Vale
   para os dois modos.
2. **TL com critério de pronto.** O TL passa a ter autoverificação antes de
   entregar, como PO e Analista já têm, e precisa mostrar que cada "comando
   de verificação" que lista existe no projeto (script do `package.json`,
   alvo do Makefile etc.). A fatia 2 depende disso para rodar esses
   comandos por script.
3. **Aprendizado gravado na hora.** As regras candidatas hoje ficam em
   memória até o resumo final e somem com `/clear`. Passam a ser gravadas
   em arquivo no momento em que surgem, nos dois modos. O arquivo é só
   uma fila de candidatas: no fluxo interativo o Orquestrador continua
   perguntando regra a regra no resumo final, agora lendo da fila, e nada
   entra numa persona sem confirmação. No modo autônomo as candidatas
   nunca viram pergunta; ficam na fila até o `/orquestrador-retro` da
   fatia 5 (ou até a próxima sessão interativa).
4. **Lacuna de refinamento como aprendizado.** Toda pergunta que precisou
   de segunda rodada é registrada como candidata para o Antecipador, do
   mesmo jeito que já acontece com dúvida que escapa para o
   desenvolvimento.

## Como saber que a fatia 1 está pronta

- `tests/run-all.sh` passa, com testes novos para: existência e seções de
  `AUTONOMO.md`; a busca por `Externo` no `board.sh`; `00-sessao.md` na
  matriz de handoff; a pasta de trabalho por cartão e a trava; paridade
  dos espelhos do comando novo.
- O fluxo interativo (`/orquestrador`, `/orquestrador-refinar`) continua
  com os testes atuais passando.
- Ensaio real, num projeto com `.agents/` atualizado e em cards escolhidos
  pelo dono:
  1. um card pequeno e claro vai até `CONCLUIDO` numa execução, sem
     nenhuma parada no chat;
  2. um card com ambiguidade real termina em `AGUARDANDO_RESPOSTA`, com
     perguntas que o dono entende sem contexto; depois de respondidas, a
     segunda execução retoma e conclui;
  3. em nenhum dos dois o card é movido antes do `CONCLUIDO`;
  4. dois cards refinados ao mesmo tempo no mesmo projeto terminam sem
     um interferir no outro;
  5. com um card aguardando resposta, outros são refinados e o primeiro
     retoma depois sem perder nada;
  6. uma segunda chamada para um card que já está em execução encerra
     com `FALHOU` sem tocar no trabalho da primeira.
- O que o ensaio ensinar volta para `AUTONOMO.md` antes de a fatia 2
  começar.

## O que fica a cargo de quem implementa

- Redação de `AUTONOMO.md` e da seção nova de `REFINAMENTO-FLOW.md`.
- Nome e formato do arquivo de candidatas de aprendizado e do comando de
  busca no `board.sh`.
- Critérios exatos de classificação de tamanho, partindo dos perfis
  rápidos e do "Tier da demanda" que `PIPELINE.md` já define.
- Como o espelho do Gemini e os dispatchers de Codex e Cursor recebem o
  comando novo.
- Texto do modelo de instrução recomendado para a plataforma.
