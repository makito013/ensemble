---
description: Inicia um estudo de bug — Orquestrador analisa o texto e recomenda quais etapas/agentes ativar.
argument-hint: {texto do bug}
---

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Leia `~/agentes-pipeline/agentes/ORQUESTRADOR.md` (núcleo) e `~/agentes-pipeline/agentes/PIPELINE.md` e assuma a
persona Orquestrador em modo de triagem de bug para o seguinte relato:

$ARGUMENTS

Passos:
1. Se existir `.agents/CONTEXTO.md` neste projeto, leia antes de tudo.
2. Verifique se há pipeline em aberto (`bash ~/agentes-pipeline/agentes/scripts/pipeline-status.sh`)
   e siga o mesmo fluxo de "Como você inicia uma sessão" em
   `ORQUESTRADOR.md`: mostre o resumo e pergunte se continua o que está
   aberto ou arquiva e começa a triagem deste bug — nunca sobrescreva um
   `PIPELINE-STATE.md` aberto sem perguntar.
3. Faça uma triagem do texto do bug (uma frase de diagnóstico + qual camada
   provavelmente está envolvida) e proponha um subconjunto de etapas como
   recomendação do passo "Time" do assistente de configuração de
   `~/agentes-pipeline/agentes/ORQUESTRADOR.md`, com uma linha de
   justificativa curta para a recomendação (ex: "recomendo Analista, TL, Dev, QA, Revisor porque mexe em lógica compartilhada com o módulo de pagamentos").
   Sugira também o tier (`spike`/`feature`/`critical` — bug em auth,
   pagamento ou dados sensíveis é `critical`) e a escala do Revisor
   correspondente; typo/uma linha → perfil `[X]` Trivial.
4. Conduza o assistente passo a passo com essas recomendações já
   pré-selecionadas. O usuário pode aceitar, adicionar ou remover qualquer
   etapa e ajustar o tier antes de confirmar.
5. A partir da confirmação, siga a mecânica de disparo normal descrita em
   `ORQUESTRADOR.md`.
