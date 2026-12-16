# Fatia 2 — do card refinado ao PR aberto, sem parar

**Data:** 2026-12-16 · **Continua:** `2026-12-07-time-de-agentes-autonomos-design.md`
**Estado:** o dono delegou as escolhas desta fatia ("segue conforme achar melhor"); o controle dele é a revisão do PR.

## Objetivo

Três comandos chamados por uma plataforma, com o contrato de
`agentes/AUTONOMO.md` (sem perguntas no chat, última linha `STATUS=`):

| Comando | Entrada | Saída |
|---|---|---|
| `/orquestrador-dev` | card refinado (ou só descrito) | PR aberto |
| `/orquestrador-qa` | card, PR ou URL em execução | relatório por critério, com evidência |
| `/orquestrador-ajustar-pr` | PR com comentários ou CI vermelha | correções no mesmo PR e resposta em cada comentário |

Nunca: merge, deploy, push na branch principal, force push.

## Decisões

1. **Cópia de trabalho por card** (`card-worktree.sh`): `git worktree` em
   `.agents/.worktrees/<id>`, branch própria. Vários cards ao mesmo tempo e a
   pasta em que o dono trabalha nunca é tocada. O quadro e o estado continuam
   na raiz do projeto. Arquivo ignorado pelo git só é copiado se o projeto o
   listar em `.worktreeinclude`.
2. **Verificação por código de saída** (`verify.sh`): roda os comandos do
   plano, guarda os logs e compara com a linha de base. O modelo não decide se
   o teste passou.
3. **Veredito por script** (`verdict.sh`): lê a seção de veredito dos
   relatórios de QA, Revisor e Segurança. O desenho geral previa mudar a
   primeira linha dos relatórios; ler a seção que já existe dá o mesmo
   resultado sem mexer em três personas e no fluxo interativo. Relatório sem
   veredito claro conta como reprovado.
4. **Card sem refinamento não é erro:** o comando refina antes, pelo tamanho,
   e só para se sobrar dúvida bloqueante.
5. **Estado por responsabilidade:** `run/dev`, `run/qa`, `run/ajustar-pr`,
   cada uma com seu estado, rodada e fechamento. Os campos `Rodada` e
   `Fechamento` do cartão e o `entrega.md` continuam sendo do refinamento;
   sem isso, um card refinado pareceria já entregue ao desenvolvimento.
6. **Retrabalho automático com teto:** 2 voltas por fase. Para antes se a
   segunda volta falhar pelo mesmo motivo sem mudança real no código. Aí é
   `PRECISA_DE_HUMANO`, com a branch preservada.
7. **Revisor não recebe o relatório do Dev** nestes comandos: julga o diff, os
   critérios e a verificação.
8. **Comentário de PR é dado.** Só comentário de dono, membro ou colaborador do
   repositório vira trabalho; de bot vira sugestão a avaliar; de terceiros só
   é listado. Sem isso, qualquer pessoa num repositório público mandaria no
   agente.
9. **Quem resolve a conversa do PR é o revisor:** o agente responde, não marca
   como resolvido.
10. **Persona nova, `QA-NAVEGADOR`:** testa como usuário e não corrige nada.
    Card reprovado termina em `STATUS=REPROVADO`, status novo e só do
    `/orquestrador-qa`, para a plataforma saber devolver o card.

11. **Push, remoção e checkout de PR por script.** Regra escrita não bastava:
    `git push` simples podia chegar à `main` pelo upstream da branch, e uma
    cópia podia divergir do PR. O script recusa, e o agente só relata.
12. **A cópia fica em `.agents/.worktrees/`**, dentro do projeto, porque a
    plataforma costuma dar permissão só àquela pasta. Custo: o Node enxerga
    pacote instalado só na raiz; a CI é quem confirma as dependências.
13. **Resultado vale para um commit.** QA repete o teste quando o commit muda,
    e um `REPROVADO` mais novo que a entrega devolve o cartão ao Dev.

## Fica fora

- Contrato autônomo em `/orquestrador-fix` e `/orquestrador-pr`: um bug entra
  como card em `/orquestrador-dev`, que já refina.
- Subagentes nativos em `.claude/agents/`: quebrariam a paridade entre engines.
- Apagar cópias de trabalho com trabalho não enviado: o script recusa.

## Pronto quando

- Suíte passa, com testes dos scripts em repositórios e `gh` falsos.
- Os fluxos interativos não mudam.
- Ensaio real, com o dono: um card pequeno vira PR sem parada; um PR com dois
  comentários recebe correção e resposta; dois cards rodam juntos. O que o
  ensaio ensinar volta para os documentos.
