# Modelos e subagentes

Carregado sob demanda: o Orquestrador consulta esta tabela ao montar cada
disparo; uma persona só precisa abrir este arquivo se for disparar
subagentes próprios.

## Regra

**Só no Claude Code.** `haiku`, `sonnet`, `opus` e `fable` (e qualquer `claude-*`
num frontmatter `model:`) são nomes de modelos Claude. Fora do Claude Code
eles não valem — ver "Fora do Claude Code" abaixo.

**Sempre passe `model` explicitamente** em todo disparo de subagente no
Claude Code (`"haiku"`, `"sonnet"`, `"opus"` ou `"fable"`) — nunca dependa
do default da ferramenta, que herda o modelo da sessão principal e não é
garantido.

**Quem escolhe é o Orquestrador**, não o usuário: ver "Quem decide o
modelo" abaixo. Não existe passo de escolha de modelo no assistente.

## Fora do Claude Code (Codex, Cursor, Gemini/Antigravity)

**Nunca passe nome de modelo Claude** (`haiku`, `sonnet`, `opus`, `fable`,
`claude-*`) nem troque de provedor por conta própria: numa engine que também acessa modelos
Claude (Cursor, ou Codex com outro provedor configurado), isso faz a etapa
rodar em Claude sem o usuário ter escolhido. Omita o parâmetro de modelo:
o subagente usa o modelo desta sessão, que é o que o usuário escolheu.

Leia a tabela abaixo só como **nível de esforço**: `haiku` = leve,
`sonnet` = padrão, `opus` = forte. Se a ferramenta de subagente da engine
tiver um ajuste de esforço/raciocínio (não de modelo), use-o conforme o
nível. Trocar o modelo, mesmo dentro do mesmo provedor, só se o usuário
pedir um modelo pelo nome (abaixo).

## Quem decide o modelo

O Orquestrador decide o modelo de cada disparo, sem perguntar. Grave o que
decidiu no `PIPELINE-STATE.md` (linha `Modelos:`: `padrão`, ou só o que saiu
do padrão, com o motivo) e aplique em todo disparo, inclusive retrabalho e
retomada depois de um `/clear`.

Por etapa: o item 1 vence os outros; sem ele, vale o padrão (2), que o
item 3 pode subir.

1. **Modelo pedido pelo usuário** pelo nome, na demanda ou no meio do
   pipeline ("use opus no TL", "fable no Arquiteto") → passe esse modelo, em
   qualquer engine: é o único caso em que fora do Claude Code um modelo
   Claude pode ser pedido. Se a ferramenta de subagente não aceitar escolher
   modelo ou não tiver esse, avise em 1 linha e rode no padrão;
   nunca troque em silêncio por outro.
2. **Padrão** → a tabela do fim deste arquivo no Claude Code; o modelo da
   sessão nas outras engines.
3. **Um degrau acima do padrão** (`haiku` → `sonnet` → `opus`), só no
   Claude Code. Suba nestes casos, e só neles:
   - a demanda é **grande** (várias áreas, risco alto, ou mais de um
     projeto: é a leitura rasa do início que diz): TL e Refinador;
   - o tier é `critical`: Dev e QA;
   - o retrabalho não convergiu na 2ª volta e o usuário mandou tentar de
     novo: a etapa que refaz o trabalho (normalmente o Dev), na nova
     tentativa.

   Avise em 1 linha ao subir e registre em `Modelos:`. Não pergunte: até
   `opus`, a decisão é sua. Nunca desça abaixo da tabela para economizar.
   Se o tier mudar no meio do pipeline, refaça esta conta para as etapas
   que ainda não rodaram.

Um fluxo que escreve o modelo de uma etapa (`model: "sonnet"` no Refinador,
por exemplo) está repetindo o padrão da tabela: os itens 1 e 3 e a regra do
`fable` valem por cima dele.

## Subir para `fable`

`fable` fica acima de `opus` e custa mais: é o único degrau que depende do
usuário. Só no Claude Code.

**Há acesso** quando esta sessão já roda em `fable`, ou quando a ferramenta
de subagente aceita `fable` como valor de `model` (ele aparece na lista de
modelos que ela descreve). Sem nenhum dos dois, o plano não tem `fable`: não
pergunte e não tente. É o melhor sinal que existe, não uma garantia: a lista
vem da versão da ferramenta, e o plano pode não cobrir. Por isso a falha do
disparo também conta (abaixo).

**Vale subir** quando errar custa caro e a etapa já roda em `opus`:

- tier `critical`: Arquiteto, Antecipador, verificador do Revisor, Segurança;
- demanda grande com decisão de arquitetura difícil de desfazer: Arquiteto;
- retrabalho que não convergiu na 2ª volta com a etapa já em `opus`.

Fora disso, `fable` não entra, mesmo havendo acesso.

**Pergunte antes**, com a ferramenta de pergunta, **uma vez por pipeline**:
no passo "Resumo" do assistente, depois de o usuário confirmar o resumo; ou,
se ali não havia motivo, na primeira vez em que um motivo aparecer (tier que
virou `critical`). Comando sem assistente (`/orquestrador-pr`,
`/orquestrador-plan`, `/orquestrador-refinar`, perfil trivial, tarefa já
refinada): a mesma pergunta, uma vez, antes do primeiro disparo que se
encaixa em "Vale subir"; sem `PIPELINE-STATE.md`, a resposta vale até o
comando terminar. *"Posso rodar <etapas> em
`fable`? <motivo em uma frase>. Custa mais que `opus`."* Opções: **Não,
manter `opus`** (padrão) · **Sim, nessas etapas**.

- Sim → passe `model: "fable"` nessas etapas e grave em `Modelos:`.
- Não, ou sem resposta → `opus`. Grave `Fable: recusado` em `Modelos:` e
  não pergunte de novo neste pipeline, nem depois de um `/clear`.
- O disparo em `fable` falhou por modelo indisponível, ou voltou dizendo
  que rodou em outro modelo → refaça em `opus`, avise em 1 linha, grave
  `Fable: sem acesso` em `Modelos:` e não tente nem pergunte de novo.
- **Retrabalho que não convergiu.** Ali o Orquestrador já para e leva a
  decisão ao usuário (`ORQUESTRADOR.md`, teto de convergência). Havendo
  acesso, "tentar de novo em `fable`" entra como uma das opções dessa
  pergunta, mesmo com `Fable: recusado`: quem decide é ele, e não é uma
  pergunta a mais.
- **Modo autônomo** (`~/agentes-pipeline/agentes/AUTONOMO.md`): ninguém responde, então o
  Orquestrador nunca sobe para `fable` sozinho. Só se a instrução pedir pelo
  nome. A subida até `opus` (item 3) vale igual, e o aviso de 1 linha vai
  para o resumo da entrega.

## Tabela

| Modelo | Quem roda nele |
|--------|----------------|
| `haiku` | Triagem mecânica, `/orquestrador-team`, `/orquestrador-status`, `/orquestrador-quadro`, varredura por projeto do `/orquestrador-init` |
| `sonnet` | Analista, PO, BDD, Designer, TL, Refinador, Dev, QA, QA-Navegador, Conselheiro, Triador, Documentador, Revisor rápido (completo), lentes do Revisor, verificador do Revisor fora de `critical`, Segurança fora de `critical`, turnos do Grill e do Orquestrador-Design, especialistas de design (UX, Brand, Copywriter, Acessibilidade, Dev-Design), Avaliador no modo padrão, protótipos do `/orquestrador-plan` |
| `opus` | Arquiteto (inclusive OPÇÕES do `/orquestrador-plan`), Antecipador (pre-mortem: uma chamada que poupa voltas do Dev), Mediador do conselho, Curador da retrospectiva (uma chamada, e a regra que ela propõe passa a valer em toda execução), Diagnosticador (causa de erro de produção: uma chamada, e um diagnóstico errado custa um card inteiro), verificador do Revisor em tier `critical`, Segurança em tier `critical`, `DESAFIANTE` e `AVALIADOR` em modo duelo (modo "Me Surpreenda") |

- **Ressalva de fork:** o override de modelo não funciona ao disparar um
  *fork* — um fork sempre roda no modelo de quem o disparou. Etapas do
  pipeline são sempre subagentes novos (`subagent_type: general-purpose`),
  nunca fork.
- No modo "Me Surpreenda" do Time de Design, `DESAFIANTE` e `AVALIADOR` em
  modo duelo sempre rodam em Opus — passe `model` explicitamente no disparo.

## Subagentes próprios

Qualquer agente deste pipeline pode disparar subagentes próprios para
paralelizar partes independentes do seu trabalho, seguindo a tabela acima
(na dúvida, `sonnet`) e passando `model` explicitamente. Subagente próprio
nunca usa `fable` nem sobe degrau: isso é decisão do Orquestrador.
