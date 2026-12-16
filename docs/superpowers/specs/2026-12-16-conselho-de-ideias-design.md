# Fatia 4 — conselho de ideias

**Data:** 2026-12-16 · **Continua:** `2026-12-07-time-de-agentes-autonomos-design.md`
**Estado:** o dono mandou seguir para a próxima fatia; o controle dele é a revisão do PR.

## Objetivo

- `/orquestrador-ideias`: analisa o sistema e propõe ideias novas.
- `/orquestrador-lapidar`: melhora uma ideia do dono.

Os dois seguem o contrato de `agentes/AUTONOMO.md` e não desenvolvem nada.

## Decisões

1. **Opinião e voto às cegas.** Num debate em grupo, a primeira opinião puxa
   as outras. Aqui cada voz é um subagente novo, e a cédula não diz de quem é
   a ideia, tem rótulos próprios e muda de ordem entre as cadeiras. O voto
   leva o número da cédula: voto velho nunca conta numa cédula nova.
2. **Quatro cadeiras:** quem usa, negócio, engenharia e cético. O cético tem
   de considerar "não fazer" e "tirar em vez de pôr".
3. **Quem soma é um script** (`council.mjs`). O mediador só junta e escreve;
   nenhum modelo escolhe a vencedora. Metade das vozes contra rejeita.
4. **A maior discordância aparece sempre**, com a objeção de quem mais discordou.
5. **Evidência conferida:** caminho que não existe no código e trecho que não
   está nos dados do projeto caem; ideia sem evidência nenhuma é marcada e não vira card.
6. **Em lapidar, a ideia original disputa** com as versões melhoradas. Sem
   isso, o conselho sempre "melhoraria", mesmo quando a original é melhor.
7. **Registro do que já foi proposto** (`.agents/ideias/conhecidas.json`). A
   decisão do dono (aceita, descartada) nunca é sobrescrita.
8. **9 chamadas por sessão.** Conselheiros no nível padrão, mediador no forte.

## Fica fora

- **Vozes em outro modelo** (Codex, Gemini): depende de ferramenta externa
  instalada e de autorização para mandar código a outro provedor.
- **Modo autônomo do `/orquestrador-plan`:** lapidar seguido de
  `/orquestrador-refinamento` cobre o caso. Rever depois do uso real.

## Pronto quando

- Suíte passa.
- Ensaio com subagentes de verdade num projeto de teste.
- Uso real, com o dono dizendo se as ideias prestam: isso nenhum teste mede.
