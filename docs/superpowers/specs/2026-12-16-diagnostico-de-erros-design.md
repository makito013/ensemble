# Fatia 3 — dos logs ao diagnóstico, sem parar

**Data:** 2026-12-16 · **Continua:** `2026-12-07-time-de-agentes-autonomos-design.md`
**Estado:** o dono mandou seguir para a próxima fatia; o controle dele é a revisão do PR.

## Objetivo

`/orquestrador-erros`: chamado por uma plataforma (em geral, todo dia), lê os
logs de produção, separa os erros distintos, diagnostica os novos e entrega um
relatório com o card sugerido para cada um. Segue o contrato de
`agentes/AUTONOMO.md`.

## Decisões

1. **Nenhum modelo lê log cru** (`log-digest.mjs`). Filtrar, mascarar, agrupar
   e contar é trabalho de script: é mais barato, dá sempre o mesmo resultado e
   evita mandar dado pessoal de usuário para um modelo.
2. **Máscara em duas camadas**: dentro de JSON, só os campos técnicos mantêm o
   texto; fora, por padrão de texto. Declarada como redução de risco e não
   como garantia (nome em frase solta passa). Por isso amostra de log nunca
   vai para o card.
3. **AWS só leitura, por um comando só** (`aws logs filter-log-events`), com
   janela de tempo e teto de eventos. O agente não roda `aws` por conta
   própria. Credencial expirada é `PRECISA_DE_HUMANO`.
4. **O comando não corrige.** A saída é diagnóstico e card sugerido; a correção
   passa pelo `/orquestrador-dev`, com o PR como controle. Juntar as duas
   coisas faria um erro mal diagnosticado virar código sem ninguém olhar.
5. **Card só é criado se a instrução mandar**, e só para diagnóstico com
   confiança média ou alta.
6. **Registro de erros conhecidos** por projeto
   (`.agents/erros/conhecidos.json`), para a execução diária não repetir o que
   já foi reportado. Erro dado como resolvido que reaparece é regressão.
7. **Diagnóstico lido no código publicado**, numa cópia só de leitura
   (`card-worktree.sh create --detached`), não na pasta do dono.
8. **Persona nova, `DIAGNOSTICADOR`**, no nível forte de modelo: é uma chamada
   por execução, e um diagnóstico errado custa um card inteiro.
9. **Confiança com critério escrito** (alta só com a linha lida e o caminho
   explicado), e o Orquestrador confere por conta própria se cada arquivo
   citado existe.

## Fica fora

- Outras origens (Datadog, Sentry, Loki): entram por `--from`, com o arquivo
  exportado. Leitura direta fica para quando houver um caso real.
- Alarmes, métricas e painéis.
- Marcar erro como resolvido ou ignorado sem o dono dizer.

## Pronto quando

- Suíte passa, com teste do script em logs de mentira.
- Ensaio real, com o dono: uma execução sobre um grupo de logs de verdade, com
  o relatório conferido por ele. O que o ensaio ensinar volta para os
  documentos antes de a plataforma chamar o comando sozinha.
