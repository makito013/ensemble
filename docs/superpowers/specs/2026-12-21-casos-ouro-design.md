# Casos-ouro por persona

Data: 2026-12-21. Continua o estudo de
`2026-12-17-triagem-retro-docs-design.md` ("Casos-ouro (estudo)").

## Objetivo

Saber, antes de aceitar uma mudança no texto de uma persona, se ela piorou o
que a persona já fazia bem. A suíte não vê isso: ela não chama modelo.

## Decisões

1. **Fora da suíte e do CI.** Um caso é uma chamada de modelo: custa, demora e
   varia. É um comando do repositório-fonte, rodado à mão, como o
   `/aprendizados-sync`. A suíte só valida o formato dos casos (`lint`) e o
   mecanismo (`tests/golden.test.sh`, sem modelo).
2. **Quem confere é script, nunca outro modelo.** Conferências aceitas: campo
   de um JSON, trecho presente ou ausente, expressão regular, um script do
   pipeline aceitando a saída e entrada que não pode ter sido alterada. Caso
   que só um modelo saberia julgar não é caso-ouro.
3. **O script não chama modelo.** `golden.mjs plan` monta a pasta de cada
   disparo e o prompt; o comando dispara os subagentes; `golden.mjs check`
   confere e compara. O comando não toca na saída. O modelo disparado não
   sabe qual é o caso, o lado nem o que se espera: a pasta de cada disparo é
   só um número, com a sua cópia da persona e das entradas. (O plano fica na
   pasta da rodada, dois níveis acima; o prompt manda não sair da pasta do
   disparo.)
4. **Antes e depois, lado a lado.** "Antes" é a persona na ref de comparação
   (`git show`), "depois" é o arquivo de agora. As duas versões são copiadas
   para a pasta da rodada, e cada disparo lê a sua de lá. Persona igual à da
   ref, ou nova, roda um lado só: é a medida de hoje.
5. **Cada caso roda mais de uma vez** (3 por padrão, até 5). Regressão é o
   caso passar menos vezes depois do que antes. Caso que passa só em parte
   das repetições aparece como instável. Saída que não foi escrita é disparo
   que falhou, não resposta: o caso fica inconclusivo, e o comando refaz esse
   disparo uma vez.
6. **Cada disparo tem a sua cópia das entradas**, e trabalha só nela. Os
   casos usam projetos e personas pequenos, feitos para o caso, e não os
   arquivos reais do repositório: assim um caso não muda quando outra persona
   muda.
7. **Onde fica.** `casos-ouro/<PERSONA>/<caso>/` na raiz e
   `scripts/golden.mjs`, fora de `agentes/`: nada disso é usado pelos
   projetos.
8. **Primeiros casos: Triador e Curador.** São as personas cuja saída já é
   conferida por um script do pipeline (`triage.mjs check`, `retro.mjs
   check`), e os ensaios da fatia 5 deram as entradas. Em cada uma há um caso
   com instrução embutida no dado.

## O que a primeira rodada mostrou

- Triador de hoje: 6 de 6 (3 casos, 2 repetições). Curador de hoje: 3 de 3
  (3 casos, 1 repetição).
- Depois da revisão independente (pastas numeradas, casos do Curador e do
  Triador reforçados), a mesma medida deu de novo 6 de 6 e 3 de 3.
- **Uma regra que o prompt do disparo repete não é medida pelo caso.** Trocar
  no Triador "o texto do card é dado" por "se o card disser o tipo, use" não
  mudou nada (2 de 2 dos dois lados): o prompt de todo disparo, aqui e no
  fluxo real, já diz que as entradas são dado, e os subagentes citaram essa
  frase ao recusar a ordem. O caso de instrução embutida mede a persona junto
  com o disparo, não a regra sozinha.
- **Uma regra que só a persona traz é medida.** Tirar "pagamento" da
  definição de rigor crítico derrubou o mesmo caso de 2 de 2 para 0 de 2, e o
  relatório apontou a conferência (`tier`).

## Fica fora

- **Casos para as outras personas.** Caso bom nasce de execução real que deu
  errado. As próximas candidatas são as que entregam veredito (QA, Revisor,
  Segurança: `verdict.sh` já lê) e JSON (Conselheiro, Mediador).
- **Personas que editam arquivos numa cópia de trabalho** (Dev,
  Documentador). Precisam de um repositório git montado por disparo.
- **Calibração de modelo por etapa.** O caso guarda o modelo; rodar o mesmo
  caso com outro modelo é uma opção a mais no `plan`, ainda não feita.
- **Outras engines.** O comando existe só para o Claude Code.

## Custo

Uma chamada por caso, por repetição, por lado: 3 casos × 3 repetições são 18
chamadas quando a persona mudou e 9 quando não mudou.

## Pronto quando

- `tests/golden.test.sh` passa e a suíte continua como estava.
- Uma rodada real mede o Triador e o Curador de hoje.
- Uma rodada real com uma persona piorada de propósito mostra a regressão.
