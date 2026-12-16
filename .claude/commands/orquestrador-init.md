---
description: Varre o(s) projeto(s) e gera/atualiza .agents/CONTEXTO.md com o máximo de contexto útil.
argument-hint: [pasta opcional]
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Modo de coleta de contexto do Orquestrador. Tarefa mecânica: não carregue
`~/agentes-pipeline/agentes/ORQUESTRADOR.md` nem `~/agentes-pipeline/agentes/PIPELINE.md` — tudo o que você
precisa está aqui.

Pasta informada (vazio = detectar todos os projetos a partir do cwd):

$ARGUMENTS

Passos:
1. Rode `bash ~/agentes-pipeline/agentes/scripts/detect-projects.sh $ARGUMENTS` (sem argumento, o
   script usa o diretório atual como raiz de busca) para obter a lista de
   projetos, um caminho absoluto por linha.
2. Para cada projeto da lista, dispare um subagente isolado
   (`subagent_type: general-purpose`, `model: "haiku"`; projetos
   independentes podem ir em paralelo, várias chamadas numa única mensagem)
   que roda `agent-local.sh init` na raiz daquele projeto, varre só
   aquela subárvore e escreve/funde `.agents/CONTEXTO.md`
   naquele projeto com exatamente estas 7 seções, nesta ordem:
   1. Visão geral do projeto — propósito, domínio, stack
   2. Arquitetura — camadas, padrões, decisões estruturais
   3. Convenções de código — estilo, nomenclatura, padrões observados
   4. Decisões importantes e histórico
   5. Integrações externas / dependências entre projetos (ex: endpoints de
      outro serviço que este consome, e onde está o contrato)
   6. Áreas sensíveis / gotchas conhecidos
   7. Log de atualizações — data, o que mudou, origem (`init` ou `pipeline`)

   Se `CONTEXTO.md` já existir naquele projeto, o subagente funde:
   preserva o que ainda é válido, atualiza o que mudou, e sempre registra uma linha
   nova na seção "Log de atualizações" (origem `init`) — nunca sobrescreve
   cegamente. (Template de referência: `~/agentes-pipeline/agentes/TEMPLATES.md`.)
3. Nunca deixe um subagente ler ou escrever o `CONTEXTO.md` de outro projeto.
4. Ao final, resuma ao usuário: projetos processados, quais eram novos vs.
   atualizados, e qualquer aviso (ex: nenhum projeto encontrado até a
   profundidade máxima).
