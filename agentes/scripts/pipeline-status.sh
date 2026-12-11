#!/usr/bin/env bash
# pipeline-status.sh — resumo determinístico (só leitura) de .agents/PIPELINE-STATE.md.
# Uso: pipeline-status.sh [raiz-do-projeto]   (default: diretório atual)
#      pipeline-status.sh --run-dir <pasta>   (execução autônoma: estado e saídas
#                                              na pasta do cartão, ver AUTONOMO.md)
# Saída 0: resumo impresso, ou "nenhum pipeline em aberto" se não houver estado.
# Saída 2: PIPELINE-STATE.md malformado (sem cabeçalho ou sem "Próxima ação concreta").
set -euo pipefail

if [[ "${1:-}" == "--run-dir" ]]; then
  [[ -n "${2:-}" ]] || { echo "uso: pipeline-status.sh --run-dir <pasta>" >&2; exit 2; }
  RUN_DIR="${2%/}"
  STATE="$RUN_DIR/PIPELINE-STATE.md"
  RUN_LABEL="$RUN_DIR"
else
  ROOT="${1:-.}"
  STATE="$ROOT/.agents/PIPELINE-STATE.md"
  RUN_DIR="$ROOT/.agents/.pipeline-run"
  RUN_LABEL=".agents/.pipeline-run"
fi

if [[ ! -f "$STATE" ]]; then
  echo "nenhum pipeline em aberto"
  exit 0
fi

if ! grep -q '^# Estado do Pipeline' "$STATE"; then
  echo "PIPELINE-STATE.md malformado: cabeçalho '# Estado do Pipeline' ausente" >&2
  exit 2
fi
if ! grep -q '^## Próxima ação concreta' "$STATE"; then
  echo "PIPELINE-STATE.md malformado: seção '## Próxima ação concreta' ausente" >&2
  exit 2
fi

trim() { sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'; }

# Valor de um campo "Chave: valor" do cabeçalho (primeira ocorrência).
field() {
  grep -m1 -E "^$1:" "$STATE" | sed -E "s/^$1:[[:space:]]*//" | trim || true
}

demanda="$(grep -m1 '^# Estado do Pipeline' "$STATE" | sed -E 's/^# Estado do Pipeline[[:space:]]*(—|-)?[[:space:]]*//')"
perfil="$(field 'Perfil ativo')"
tier="$(field 'Tier')"
revisor="$(field 'Revisor')"
modelos="$(field 'Modelos')"
base="$(field 'Base \(git\)')"
tarefa="$(field 'Tarefa do quadro')"
fase_atual="$(grep -m1 -E 'EM ANDAMENTO' "$STATE" | sed -E 's/^[[:space:]]*- \[.\][[:space:]]*//' || true)"
proxima="$(awk '/^## Próxima ação concreta/{f=1; next} /^## /{f=0} f && NF' "$STATE" | trim)"

echo "Pipeline em aberto: ${demanda:-?}"
echo "Perfil: ${perfil:-?}"
echo "Tier: ${tier:-?}"
[[ -n "$revisor" ]] && echo "Revisor: $revisor"
[[ -n "$modelos" ]] && echo "Modelos: $modelos"
[[ -n "$tarefa" ]] && echo "Tarefa do quadro: $tarefa"
[[ -n "$base" ]] && echo "Base (git): $base"
echo "Fase atual: ${fase_atual:-—}"

echo
echo "Concluídas:"
grep -E '^[[:space:]]*- \[x\]' "$STATE" | sed -E 's/^[[:space:]]*- \[x\][[:space:]]*/  - /' || echo "  (nenhuma)"

echo "Pendentes:"
grep -E '^[[:space:]]*- \[ \]' "$STATE" | sed -E 's/^[[:space:]]*- \[ \][[:space:]]*/  - /' || echo "  (nenhuma)"

echo "Voltas de retrabalho:"
grep -E 'Voltas:' "$STATE" | trim | sed -E 's/^/  - /' || echo "  (nenhuma registrada)"

echo
echo "Próxima ação concreta: ${proxima:-?}"

echo
echo "Saídas em $RUN_LABEL/:"
outputs=""
if [[ -d "$RUN_DIR" ]]; then
  outputs="$(cd "$RUN_DIR" && find . -mindepth 1 -maxdepth 2 | sed -E 's#^\./##' | { grep -vx 'PIPELINE-STATE.md' || true; } | LC_ALL=C sort)"
fi
if [[ -n "$outputs" ]]; then
  while IFS= read -r entry; do
    echo "  - $RUN_LABEL/$entry"
  done <<<"$outputs"
else
  echo "  (nenhuma)"
fi
