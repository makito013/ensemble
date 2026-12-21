# Fatia 5 — triagem, retrospectiva e documentação

**Data:** 2026-12-17 · **Continua:** `2026-12-07-time-de-agentes-autonomos-design.md`
**Estado:** o dono mandou seguir; o controle dele é a revisão do PR.

## Objetivo

- `/orquestrador-triagem`: classifica um card cru (tipo, tamanho, rigor) e diz
  qual comando deve pegá-lo. Não desenvolve.
- `/orquestrador-retro`: lê a fila de aprendizados e o histórico do quadro e
  propõe mudanças nas personas. Só aplica o que o dono aprovar.
- `/orquestrador-docs`: depois de uma entrega, atualiza a documentação e o
  `CONTEXTO.md`.

Os três seguem `agentes/AUTONOMO.md`. São os comandos mais baratos do time:
**uma chamada de subagente cada**, e nenhuma quando não há o que fazer.

## Decisões

1. **Os três não carregam `ORQUESTRADOR.md` nem `PIPELINE.md`.** Não usam
   assistente, gates nem matriz de handoff, e esses dois arquivos são a maior
   parte do custo fixo de um comando. Cada fluxo traz a regra de disparo em um
   parágrafo. `ORQUESTRADOR.md` não cresce.
2. **Triagem: o modelo classifica, o script indica o comando.** O Triador
   entrega tipo, tamanho, rigor e clareza; `triage.mjs` aplica a tabela de
   rotas. Assim a rota é a mesma para a mesma classificação, e mudar a rota é
   mudar uma tabela, não uma persona.
3. **Só o trivial pula o refinamento**, e só com rigor abaixo de `critical` e
   com pelo menos um arquivo citado que existe. O refinamento é o ponto de
   controle do dono antes do código; estimativa sem base não o dispensa.
4. **Card vago demais não é classificado à força.** Sai em
   `AGUARDANDO_RESPOSTA`, com até 3 perguntas no card, e não é movido. Ideia
   ainda sem forma não é "vaga": vai para `/orquestrador-lapidar`.
5. **Duplicata é conferida.** O script lista os cartões parecidos; o Triador
   só aponta duplicata entre eles, e o script recusa referência inventada.
6. **Retro em duas chamadas.** A primeira propõe e encerra em
   `AGUARDANDO_RESPOSTA`. A segunda, com a resposta do dono, aplica por script,
   sem modelo. Nada muda sem aprovação, proposta a proposta.
7. **Filtro Salvar / Absorver / Descartar.** *Salvar* cria regra nova;
   *Absorver* reescreve uma regra que já existe (o trecho citado tem de estar
   na persona, palavra por palavra); *Descartar* diz por quê. Toda candidata da
   fila entra em exatamente uma proposta: nenhuma some em silêncio. O relatório
   mostra quantas palavras cada persona ganha ou perde, e recusa aumentar
   `ORQUESTRADOR.md` além do teto.
8. **A persona global nunca é editada a partir de um projeto.** Aprovada como
   local, a regra vai para `.agents/ajustes/<PERSONA>.md`; como global, para a
   fila que o `/aprendizados-sync` já processa no repositório-fonte.
9. **O que o dono descarta não volta.** `.agents/retro/decisoes.json` guarda a
   decisão; a candidata decidida sai da fila do cartão.
10. **Docs escreve só documentação.** `docs-sync.mjs guard` reprova a entrega
    se algum arquivo que não é documentação mudou, ou se um link novo aponta
    para arquivo que não existe.
11. **Docs é o único comando autônomo que escreve no `CONTEXTO.md`**, e o faz
    por script, com trava: vários cards podem terminar ao mesmo tempo. O script
    mantém as 7 seções e acrescenta a linha no log de atualizações. Só depois
    do merge: com o PR aberto a entrega ainda pode mudar ou ser recusada, e o
    contexto passaria a descrever um código que não existe na branch principal.
12. **PR aberto recebe um commit; PR já mergeado ganha um PR de documentação.**
    Em nenhum caso há merge.
13. **O script aponta, o Documentador decide.** `scan` lista o que a entrega
    mudou e onde a documentação cita isso (arquivos, variáveis de ambiente,
    scripts do `package.json`), para ele não reler tudo. Entrega que só mexeu
    em teste ou documentação não dispara ninguém.

## Fica fora

- **Casos-ouro por persona.** Estudo abaixo; a implementação vai em outro PR.
- **Calibração de modelo por etapa com teste.** Depende dos casos-ouro.
- **Histórico além do quadro.** O `collect` lê a fila e os sinais gravados nos
  cartões (bloqueio, segunda rodada de perguntas). Voltas de retrabalho e
  reprovações do QA ainda não têm formato estável nos arquivos de estado.

## Casos-ouro (estudo)

A ideia: para cada persona, entradas fixas e o que a saída tem de conter;
rodar antes e depois de mudar a persona e comparar.

O que o estudo mostrou:

- **Não cabe na CI.** Um caso é uma chamada de modelo: custa, demora e varia.
  A suíte de hoje é toda determinística e roda em três sistemas. Casos-ouro são
  uma ferramenta do repositório-fonte, rodada à mão antes de aceitar uma
  mudança (o momento natural é o `/aprendizados-sync`).
- **O que se confere tem de ser mecânico.** Comparar texto com texto não
  funciona; "um modelo julga a saída" esconde a regressão que se quer ver. O
  que dá para conferir por script: campos de um JSON, veredito na primeira
  linha, presença ou ausência de um trecho, arquivo citado que existe. As
  personas que já entregam JSON ou veredito (Triador, Curador, Mediador,
  Conselheiro, Refinador, QA, Revisor, Segurança) são as primeiras candidatas.
- **Um caso roda mais de uma vez.** Com saída que varia, "passou uma vez" não
  diz nada. O resultado útil é "passou 3 de 3 antes, 1 de 3 depois".
- **Formato previsto:** `agentes/casos-ouro/<PERSONA>/<caso>/` com `entrada/`
  (os arquivos que a persona recebe) e `caso.json` (o pedido e as
  conferências); um `golden.mjs` que monta o disparo, confere a saída e compara
  duas rodadas; um comando só do repositório-fonte, como o `/aprendizados-sync`.
- **Custo estimado:** 3 casos × 3 repetições por persona, antes e depois, são
  18 chamadas por persona alterada. Por isso roda só para a persona que mudou.

Motivo de ficar para outro PR: são casos para perto de vinte personas, um
script novo e um comando novo, e os casos bons nascem de execuções reais que
ainda não existem para os três comandos desta fatia. Os ensaios desta fatia
ficam registrados no PR e são o ponto de partida dos primeiros casos.

## Pronto quando

- Suíte passa (Windows e WSL, fora as falhas antigas conhecidas).
- Ensaio com subagentes de verdade num projeto descartável, nos três comandos.
- Uso real: se a rota da triagem acerta e se as propostas da retro prestam,
  só o dono diz.
