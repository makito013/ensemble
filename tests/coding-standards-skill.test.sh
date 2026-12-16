#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0

check() {
  local file="$1" pattern="$2" label="$3"
  if grep -q -- "$pattern" "$file"; then
    echo "PASS: $label"
  else
    echo "FAIL: $file não contém '$pattern' ($label)"
    fail=1
  fi
}

check "$ROOT/skills/coding-standards/SKILL.md" '^name: coding-standards' "SKILL.md tem frontmatter name correto"
check "$ROOT/skills/coding-standards/SKILL.md" 'always written in English' "SKILL.md exige código sempre em inglês"

check "$ROOT/README.md" 'coding-standards/SKILL.md' "README documenta a pasta skills/ na estrutura do repo"

check "$ROOT/install.sh" 'skills/coding-standards' "install.sh instala a skill no perfil"
check "$ROOT/install.ps1" 'coding-standards' "install.ps1 instala a skill no perfil"

exit $fail
