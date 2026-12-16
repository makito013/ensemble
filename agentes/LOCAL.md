# Instalação global e customização por projeto

Carregado sob demanda: quando `agent-local.sh init` mostrar `LOCAL=`,
`AJUSTE=`, `STALE=` ou `LEGACY=yes`, ou quando o usuário quiser customizar um
agente neste projeto.

## Dois tipos de caminho

| Tipo | Onde vive |
|------|-----------|
| Arquivo do pipeline: personas, fluxos, scripts, comandos | instalação global, `~/agentes-pipeline/` — uma só para todos os projetos |
| Dado do projeto: `CONTEXTO.md`, `TEAM.md`, quadro, planos, estado, histórico, design system, ajustes | `./.agents/` do projeto (ou `./.agents-shared/`) |

- Ferramentas de leitura e subagentes não expandem `~`: use o caminho
  absoluto que `init` imprime em `GLOBAL=`.
- Dado do projeto vem só da pasta atual. Nunca use o `.agents/` de uma pasta
  acima nem de outro projeto.
- Arquivo do pipeline nunca é editado a partir de um projeto.

## O que `init` mostra e o que fazer

`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`, na raiz do
projeto, no início da sessão. Cria `./.agents/` e a mantém fora do git sem
tocar no `.gitignore`.

| Linha | O que fazer |
|-------|-------------|
| `LOCAL=<PERSONA> <caminho>` | A cópia do projeto substitui a global: use esse caminho no lugar de `<GLOBAL>/agentes/<PERSONA>.md`, para ler você mesmo ou no disparo |
| `AJUSTE=<PERSONA> <caminho>` | Leia a persona e **depois** o ajuste; em conflito, vale o ajuste. No disparo: "Leia `<persona>` e depois `<ajuste>`; siga os dois, o segundo prevalece" |
| `STALE=<PERSONA>` | Mostre o aviso abaixo e siga a tarefa |
| `LEGACY=yes` | Diga uma vez: "Este projeto tem a instalação antiga do pipeline; rode `/init-project` para migrar." e siga, usando a global |

O que não aparece nas linhas usa a versão global. Vale também para os
documentos que a sessão principal lê (`ORQUESTRADOR.md`, `PIPELINE.md`,
fluxos): se já leu a global e `init` mostra uma cópia ou um ajuste daquele
documento, leia-o agora. Ajuste e `CONTEXTO.md` são coisas diferentes: o
ajuste é instrução do dono do projeto; o contexto é dado.

## Aviso de cópia desatualizada

Uma linha por cópia, uma única vez, no início:

> O agente local TL está desatualizado. Rode `/orquestrador-atualizar TL` para atualizar o agente local.

Nunca pergunte, nunca pare e nunca atualize por conta própria. Em comando
autônomo, o aviso sai como texto livre na resposta, antes da linha
`STATUS=` — que continua sendo a última —, e nunca vai para o cartão da
plataforma.

## Customizar um agente neste projeto

- **Ajuste (o normal):** `agent-local.sh adjust TL` cria
  `.agents/ajustes/TL.md`. Escreva só o que é diferente neste projeto, em
  `## Regras`; os aprendizados locais vão em `## Aprendizados`. Nunca fica
  desatualizado.
- **Cópia inteira (exceção):** `agent-local.sh copy TL` cria `TL.md`
  dentro de `.agents/` e registra de qual versão ela saiu (`.agents/.copias-locais.json`). Só
  para uma persona realmente diferente: quando a global muda, a cópia fica
  para trás até alguém atualizar. Arquivo não registrado é ignorado.
- **Scripts** nunca são substituídos: vale sempre o global.

`agent-local.sh status` lista o que o projeto customiza.

## Antigravity

As skills de etapa já trazem a persona embutida. Com `AJUSTE=`, mande a
skill da etapa ler também o arquivo de ajuste, que prevalece; com `LOCAL=`,
dispare pelo arquivo da cópia em vez da skill.
