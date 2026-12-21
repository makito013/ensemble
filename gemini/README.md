# Pipeline de Agentes — Antigravity / Gemini CLI

Este diretório contém os **skills** do pipeline de desenvolvimento multi-agente
para o **Antigravity (Google Gemini CLI)**. É a versão paralela à pasta `agentes/`
(que é para Claude/Claude Code), mas no formato nativo do Antigravity.

> **Pré-requisito:** Antes de instalar os skills do pipeline, certifique-se de ter
> o Antigravity CLI e o plugin **Superpowers** instalados na sua máquina.
> Veja a seção [Pré-requisitos](#pré-requisitos) abaixo.

## Estrutura

Cada skill é uma pasta com um único `SKILL.md` (52 no total, contando `coding-standards`, a única sempre ativa):

```
gemini/
└── skills/
    │   # Pipeline principal
    ├── orquestrador/          → etapa 0 — ponto de entrada de toda solicitação
    ├── analista/              → etapa 1 — interpreta e estrutura o que foi pedido
    ├── po/                    → etapa 2 — refina requisitos como Product Owner
    ├── arquiteto/             → etapa 3 — planeja arquitetura do sistema
    ├── bdd/                   → etapa 4 — escreve cenários Gherkin
    ├── designer/              → etapa 5 — propõe UX/UI (só se houver interface)
    ├── tl/                    → etapa 6 — planeja implementação técnica
    ├── refinador/             → fecha o Time de Refinamento (refinamento.json → refinamento.html)
    ├── dev/                   → etapa 7 — implementa o código
    ├── qa/                    → etapa 8 — cria e executa testes
    ├── qa-navegador/          → testa no navegador cada critério de aceitação
    ├── diagnosticador/        → causa provável de erros de produção, a partir dos logs filtrados
    ├── conselheiro/           → uma das quatro vozes do conselho de ideias
    ├── mediador/              → junta as opiniões do conselho numa lista para votação
    ├── triador/               → classifica um card cru: tipo, tamanho e rigor
    ├── curador/               → propõe o destino de cada aprendizado: salvar, absorver ou descartar
    ├── documentador/          → atualiza a documentação depois de uma entrega
    ├── revisor/               → etapa 9 — revisa o que foi pedido vs. entregue
    ├── seguranca/             → etapa 10 — auditoria de segurança (OWASP)
    │
    │   # Comandos auxiliares do Orquestrador
    ├── orquestrador-fix/      → estudo de bug: recomenda quais etapas ativar
    ├── orquestrador-init/     → gera/atualiza .agents/CONTEXTO.md
    ├── orquestrador-team/     → consulta/edita .agents/TEAM.md
    ├── orquestrador-status/   → mostra o pipeline em aberto (só leitura)
    ├── orquestrador-pr/       → revisão de PR local (Revisor + Segurança)
    ├── orquestrador-plan/     → planejamento avulso de uma ideia (Grill, opções, protótipos)
    ├── orquestrador-refinar/  → só o Time de Refinamento: deixa a tarefa pronta no quadro
    ├── orquestrador-atualizar/ → atualiza a instalação global (GitHub) ou a cópia local de um agente
    ├── orquestrador-refinamento/ → refinamento autônomo: instrução pronta, perguntas no card, linha STATUS=
    ├── orquestrador-dev/      → desenvolvimento autônomo: do card ao PR aberto
    ├── orquestrador-qa/       → QA de navegador autônomo, com evidência por critério
    ├── orquestrador-ajustar-pr/ → aplica os comentários de revisão e conserta a CI de um PR
    ├── orquestrador-erros/    → diagnóstico autônomo de erros pelos logs (AWS ou arquivo)
    ├── orquestrador-ideias/   → conselho que analisa o sistema e propõe ideias
    ├── orquestrador-lapidar/  → o mesmo conselho melhorando uma ideia do dono
    ├── orquestrador-triagem/  → triagem autônoma: classifica o card e indica o comando
    ├── orquestrador-retro/    → retrospectiva: propõe mudanças nas personas, aplica só o aprovado
    ├── orquestrador-docs/     → documentação e CONTEXTO.md depois de uma entrega
    ├── orquestrador-quadro/   → quadro de tarefas (feito/em andamento/pronto) e compartilhamento
    ├── grill/                 → interrogador socrático do orquestrador-plan
    │
    │   # Time de Design (UX/UI, paralelo ao pipeline principal)
    ├── time-design/           → inicia uma sessão standalone do Time de Design
    ├── orquestrador-design/   → coordena a sessão interativa do Time de Design
    ├── avaliador/             → fiscal de qualidade do Time de Design
    ├── desafiante/            → cria a versão que tenta superar o campeão (Me Surpreenda)
    ├── ux/                    → fluxo de interação e hierarquia de informação
    ├── dev-design/            → implementador do Time de Design
    ├── copywriter/            → microcopy
    ├── acessibilidade/        → auditoria e veto de acessibilidade
    ├── brand/                 → guardião da identidade visual
    │
    │   # Continuidade de trabalho
    ├── pausar-trabalho/       → salva um checkpoint do que está em andamento
    └── continuar-trabalho/    → retoma o checkpoint salvo (e o limpa)
```

## Pré-requisitos

Antes de usar os skills deste pipeline, você precisa ter instalado:

### 1. Antigravity CLI (`agy`)

O Antigravity é o CLI oficial do Google para desenvolvimento com IA (sucessor do Gemini CLI).
Instale via npm:

```bash
npm install -g @google/antigravity
```

Verifique a instalação:

```bash
agy --version
```

> ⚠️ O Gemini CLI foi descontinuado em junho/2026. Use sempre o `agy` (Antigravity CLI).

### 2. Plugin Superpowers para Antigravity

O **Superpowers** é um plugin que adiciona capacidades avançadas ao Antigravity:
- ✅ Execução paralela de sub-agentes
- ✅ Fluxo estruturado de brainstorming → planejamento → execução
- ✅ Guardrails que impedem o agente de pular etapas
- ✅ Coordenação entre múltiplos agentes simultâneos

Instale via Git na pasta de config global do Antigravity:

```bash
git clone https://github.com/roundpilot/superpowers-antigravity \
  ~/.gemini/config/plugins/superpowers
# revisão fixada pelo install.sh/install.ps1 (SUPERPOWERS_ANTIGRAVITY_REF sobrescreve):
git -C ~/.gemini/config/plugins/superpowers checkout adc31f80fc2252f09b077604a483a4ead85ee554
```

Ou, se houver um gerenciador de plugins do `agy`:

```bash
agy plugin install superpowers
```

Após instalar, verifique se o plugin está ativo:

```bash
agy plugins list
```

> 💡 **Por que o Superpowers é importante?**  
> Os skills deste pipeline (Orquestrador, Dev, TL, etc.) se beneficiam diretamente  
> da capacidade de sub-agentes paralelos do Superpowers. Sem ele, o pipeline funciona  
> em modo sequencial — com ele, etapas independentes rodam em paralelo automaticamente.

---

## Como instalar

Rode o instalador do repositório com `antigravity` entre as IAs
(`./install.sh --ai claude,antigravity` ou `.\install.ps1 -Ai claude,antigravity`).
Ele liga cada skill desta pasta em `~/.gemini/config/skills/`, a pasta global
do Antigravity: elas passam a valer em qualquer projeto, sem copiar nada.

Uma skill de projeto em `.agents/skills/` continua tendo lugar para o que for
só daquele projeto. Cópias antigas destas skills dentro de um projeto saem com
`/init-project` (ou `bash ~/agentes-pipeline/scripts/migrate-project.sh .`).

## Como usar

Em qualquer projeto, acione o Orquestrador com qualquer tarefa:

```
Orquestrador: quero adicionar autenticação JWT ao projeto
```

ou com perfil rápido já definido:

```
Orquestrador: [F] refatorar o módulo de pagamentos
```

### Perfis rápidos

| Código | Perfil | Etapas |
|--------|--------|--------|
| `[P]` | Projeto pessoal/protótipo | 1, 7, 9 |
| `[F]` | Feature simples | 1, 2, 6, 7, 9 |
| `[U]` | Feature com UI | 1, 2, 3, 5, 6, 7, 9 |
| `[T]` | Produção com testes | 1, 2, 3, 4, 6, 7, 8, 9 |
| `[S]` | Produção completa | todas (1 ao 10) |
| `[B1]` | Bug simples | 1, 7, 9 |
| `[B2]` | Bug complexo | 1, 6, 7, 8, 9 |
| `[B3]` | Bug de segurança | 1, 6, 7, 8, 9, 10 |

## Diferença entre `gemini/` e `agentes/`

| | `agentes/` | `gemini/skills/` |
|-|------------|-----------------|
| **Para** | Claude / Claude Code | Antigravity (Gemini CLI) |
| **Formato** | `.md` planos por agente | `SKILL.md` com frontmatter YAML |
| **Ativação** | Prefixo manual (`Orquestrador: ...`) | Auto-descoberta pelo Antigravity |
| **Gatilho** | `name:` no frontmatter YAML |
| **Localização** | `~/agentes-pipeline/agentes/` | `~/.gemini/config/skills/` |

> O projeto guarda só os dados dele em `.agents/` (contexto, quadro, planos,
> ajustes por agente), os mesmos para as duas ferramentas.

## Sincronizar em outra máquina

Ordem de setup completo numa máquina nova:

```bash
# 1. Instalar o Antigravity CLI
npm install -g @google/antigravity

# 2. Instalar o plugin Superpowers
git clone https://github.com/roundpilot/superpowers-antigravity \
  ~/.gemini/config/plugins/superpowers
# revisão fixada pelo install.sh/install.ps1 (SUPERPOWERS_ANTIGRAVITY_REF sobrescreve):
git -C ~/.gemini/config/plugins/superpowers checkout adc31f80fc2252f09b077604a483a4ead85ee554

# 3. Clonar este repositório de agentes
git clone <url-deste-repo> ~/agentes-pipeline

# 4. Instalar as skills globais
bash ~/agentes-pipeline/install.sh --ai claude,antigravity
```

Pronto — abra o `agy` em qualquer projeto e acione o Orquestrador.
