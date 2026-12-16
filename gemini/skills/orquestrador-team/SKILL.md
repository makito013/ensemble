---
name: orquestrador-team
description: Consulta ou edita .agents/TEAM.md — quais das 10 etapas do pipeline ficam ativas por padrão neste projeto. Gatilho sempre manual: só ativa quando a mensagem do usuário começa com o prefixo explícito "orquestrador-team:" (sozinho, para listar, ou seguido da ação). Nunca ativa sozinho por inferência de contexto, mesmo que o pedido pareça se encaixar.
---

# Agente: Orquestrador — modo time padrão

**Preparação:** antes de tudo, rode na raiz do projeto
`bash ~/agentes-pipeline/agentes/scripts/agent-local.sh init`. O valor de `GLOBAL=` é
o caminho absoluto da instalação: use-o no lugar de `~/agentes-pipeline`
para ler arquivos e nos prompts de subagentes. Se sair `LOCAL=`, `AJUSTE=`,
`STALE=` ou `LEGACY=yes`, leia `~/agentes-pipeline/agentes/LOCAL.md` antes
de qualquer persona.

Assuma a persona Orquestrador (ver `orquestrador/SKILL.md`) em modo de gestão
de time. O texto após "orquestrador-team" é a ação (vazio = listar).

Passos:
1. Se `.agents/TEAM.md` não existir, crie a partir do padrão recomendado
   (etapas 1, 6, 7, 9 marcadas).
2. Sem ação: mostre o checklist atual.
3. Com `ativar N` / `desativar N`: edite a etapa N (a etapa 7 —
   Desenvolvimento — não pode ser desativada) e confirme.
4. Deixe claro que isto só muda a pré-seleção do passo "Time" do assistente — o usuário ainda pode
   ajustar por sessão.
