# Modelos e subagentes

Carregado sob demanda: o Orquestrador consulta esta tabela ao montar cada
disparo; uma persona só precisa abrir este arquivo se for disparar
subagentes próprios.

## Regra

**Só no Claude Code.** `haiku`, `sonnet` e `opus` (e qualquer `claude-*`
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

Por etapa, nesta ordem:

1. **Modelo pedido pelo usuário** pelo nome, na demanda ou no meio do
   pipeline ("use opus no TL", "fable no Arquiteto") → passe esse modelo, em
   qualquer engine: é o único caso em que fora do Claude Code um modelo
   Claude pode ser pedido. Se a ferramenta de subagente não aceitar escolher
   modelo ou não tiver esse, avise em 1 linha e rode no padrão;
   nunca troque em silêncio por outro.
2. **Padrão** → a tabela abaixo no Claude Code; o modelo da sessão nas
   outras engines.
3. **Um degrau acima do padrão** (`haiku` → `sonnet` → `opus`), só no
   Claude Code e só com motivo que você consegue escrever em uma linha:
   - a etapa não convergiu na 2ª volta por limitação de raciocínio;
   - a demanda é `grande` ou atravessa mais de um projeto, nas etapas que
     decidem o desenho (TL, Refinador);
   - o tier é `critical`, nas etapas que a tabela já não põe em `opus`
     (Dev, QA).

   Avise em 1 linha ao subir e registre em `Modelos:`. Não pergunte: até
   `opus`, a decisão é sua. Nunca desça abaixo da tabela para economizar.

## Subir para `fable`

`fable` fica acima de `opus` e custa mais: é o único degrau que depende do
usuário. Só no Claude Code.

**Há acesso** quando esta sessão já roda em `fable`, ou quando a ferramenta
de subagente aceita `fable` como valor de `model` (ele aparece na lista de
modelos que ela descreve). Sem nenhum dos dois, o plano não tem `fable`: não
pergunte e não tente.

**Vale subir** quando errar custa caro e a etapa já roda em `opus`:

- tier `critical`: Arquiteto, Antecipador, verificador do Revisor, Segurança;
- demanda `grande` com decisão de arquitetura difícil de desfazer: Arquiteto;
- etapa em `opus` que não convergiu na 2ª volta.

Fora disso, `fable` não entra, mesmo havendo acesso.

**Pergunte antes**, uma vez por pipeline, com a ferramenta de pergunta: no
passo "Resumo" do assistente, ou na hora do retrabalho que não convergiu.
*"Posso rodar <etapas> em `fable`? <motivo em uma frase>. Custa mais que
`opus`."* Opções: **Não, manter `opus`** (padrão) · **Sim, nessas etapas**.

- Sim → passe `model: "fable"` nessas etapas e grave em `Modelos:`.
- Não, ou sem resposta → `opus`, e não pergunte de novo neste pipeline.
- O disparo em `fable` falhou por modelo indisponível → refaça em `opus`,
  avise em 1 linha, grave `Fable: sem acesso` em `Modelos:` e não tente nem
  pergunte de novo.
- **Modo autônomo** (`~/agentes-pipeline/agentes/AUTONOMO.md`): ninguém responde, então o
  Orquestrador nunca sobe para `fable` sozinho. Só se a instrução pedir pelo
  nome.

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
paralelizar partes independentes do seu trabalho, seguindo a mesma tabela
(na dúvida, `sonnet`) e passando `model` explicitamente.
