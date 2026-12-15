# Aprendizado por feedback — decisão e escrita

Carregado sob demanda: o Orquestrador só lê este arquivo no resumo final de
uma sessão em que registrou pelo menos uma regra candidata (detecção em
`ORQUESTRADOR.md`, "Aprendizado por feedback"), ou quando
`/aprendizados-sync` roda no repo-fonte.

## Fila de candidatas (gravada na hora)

Uma candidata é gravada em arquivo no momento em que é detectada — nunca
fica só na memória da conversa, que some com `/clear` ou compactação. A
fila é rascunho: nada entra numa persona sem a decisão abaixo.

- **Fluxo interativo:** `.agents/.aprendizados-candidatos.md` (dado de
  projeto, nunca tocado pelo instalador), um bullet por candidata:
  `- <data> (persona: <PERSONA.md>): <regra em forma imperativa> — gatilho: <o que a motivou>`.
  No resumo final, leia a fila, decida regra a regra como abaixo e remova
  da fila o que foi decidido (gravado ou ignorado).
- **Comando autônomo** (`~/agentes-pipeline/agentes/AUTONOMO.md`): `bash
  ~/agentes-pipeline/agentes/scripts/board.sh learn <id> <PERSONA.md> <regra>` grava na pasta
  do cartão — execuções paralelas não dividem arquivo. Nunca vira pergunta
  no canal. `board.sh learnings` lista todas; na próxima sessão interativa
  em que houver decisão de aprendizado, inclua essas candidatas na lista.
- Fontes além da fala do usuário: escalada por anti-oscilação; dúvida que
  chegou ao usuário durante o desenvolvimento de tarefa refinada e pergunta
  que precisou de segunda rodada no refinamento autônomo (ambas para
  `ANTECIPADOR.md`).

## Decisão (no resumo final)

Se houver pelo menos uma regra candidata, liste todas juntas antes de
encerrar:

> "Identifiquei estas regras que você decidiu seguir nesta sessão:
> 1. {regra} (persona: {ARQUIVO.md})
> 2. {regra} (persona: {ARQUIVO.md})
> Para cada uma: gravar como regra local deste projeto, gravar como
> pendência global (revisão no repo-fonte antes de valer pra outros
> projetos), ou ignorar?"

Se nenhuma regra foi identificada, este bloco não aparece. Falsos positivos
são esperados — o detector erra para o lado de "propor demais". Nada é
gravado sem confirmação explícita, regra a regra.

## Convenção: seção `## Aprendizados` nas personas

Quando o usuário decide gravar a regra, ela vira um bullet datado numa seção
fixa:

```markdown
## Aprendizados
- <data>: <regra em forma imperativa>
```

- **Local** (só este projeto): a seção vive em `.agents/<PERSONA>.md`
  (instalado) e, se existir, `.agents/skills/<persona>/SKILL.md`.
- **Global** (repo-fonte, vale pra todo projeto futuro): a regra é
  adicionada à mesma seção em `agentes/<PERSONA>.md` (fonte) e em
  `gemini/skills/<persona>/SKILL.md`, via `/aprendizados-sync`, depois de
  aprovada.
- **Posicionamento** (lado Claude, instalado ou fonte): sempre imediatamente
  antes do bloco final (`---` + nota de ativação + linha de rodapé de
  modelo `` Modelo: definido pelo Orquestrador (ver `~/agentes-pipeline/agentes/MODELOS.md`). ``)
  — nunca depois desse bloco. Se a seção ainda não existir no arquivo, é
  criada nesse ponto; se já existir, a regra nova é só mais um bullet. No
  lado Gemini (`SKILL.md`), que não tem a linha de rodapé de modelo, a
  seção fica imediatamente antes do bloco final (`---` + nota de ativação).
- **Fila de pendências globais** (`.agents/.aprendizados-globais-pendentes.md`,
  só existe quando pelo menos uma regra "global" foi decidida numa sessão
  fora do repo-fonte): dado de projeto, nunca tocado pelo instalador —
  agrupado por persona-alvo, processado por `/aprendizados-sync
  <caminho-do-projeto>` rodado no repo-fonte. Formato:

  ```markdown
  ## <PERSONA>.md
  - <data> (projeto: <nome-do-projeto>): <regra em forma imperativa>
  ```
- **Sob `/init-project --update`**: os aprendizados locais passam para a
  versão nova do template. Se a única mudança local de uma persona é a
  seção `## Aprendizados`, o `init-manifest-diff.sh` aplica o template novo
  e reinsere as regras locais (mesma regra de posicionamento acima),
  reportando `LEARNINGS_CARRIED: .agents/<PERSONA>.md`. Se a persona tiver
  outras customizações, ela continua `CONFLICT`, mas o `.new` gerado já traz
  as regras locais. Na reinstalação completa (sem `--update`) as regras são
  devolvidas a partir do backup (`restore-learnings`), e no adapter
  Antigravity a cópia de `gemini/skills/` preserva as regras locais de
  `.agents/skills/<persona>/SKILL.md` (`copy-skills`).
