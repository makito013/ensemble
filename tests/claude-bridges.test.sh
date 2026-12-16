#!/usr/bin/env bash
# claude-bridges.test.sh — global Claude commands: file link when possible, a
# generated bridge otherwise, and never a user's own command overwritten.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GEN="$ROOT/scripts/gen-claude-bridges.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
[[ -f "$GEN" ]] || { bad "gen-claude-bridges.sh não existe"; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
MARK='<!-- agentes-pipeline:bridge -->'

SRC="$TMP/repo/commands"; mkdir -p "$SRC"
printf -- '---\ndescription: Faz um — acentuado.\nargument-hint: [x]\n---\n\ncorpo um\n' >"$SRC/um.md"
printf -- '---\ndescription: Faz dois.\n---\n\ncorpo dois\n' >"$SRC/dois.md"
echo 'echo' >"$SRC/commands.test.sh"

# --- bridges ---
D="$TMP/perfil com espaço/commands"; mkdir -p "$D"
echo "comando do usuário" >"$D/dois.md"; echo meu >"$D/meu.md"
o="$(bash "$GEN" --force-bridge "$SRC" "$D")"
grep -qxF 'LINKED=0 BRIDGED=1 SKIPPED=1 PRUNED=0' <<<"$o" && pass "conta pontes e pulados" || bad "totais: $o"
grep -qxF 'SKIPPED=dois' <<<"$o" && [[ "$(cat "$D/dois.md")" == "comando do usuário" ]] && pass "comando do usuário fica intacto" || bad "comando do usuário alterado"
grep -qxF 'description: Faz um — acentuado.' "$D/um.md" && grep -qxF 'argument-hint: [x]' "$D/um.md" && pass "ponte copia o frontmatter" || bad "frontmatter da ponte"
grep -qxF "$MARK" "$D/um.md" && grep -qF '~/agentes-pipeline/commands/um.md' "$D/um.md" && grep -qxF '$ARGUMENTS' "$D/um.md" && pass "ponte manda ler o comando global" || bad "corpo da ponte"
grep -q 'corpo um' "$D/um.md" && bad "ponte copiou o corpo" || pass "ponte não copia o corpo"
cp "$D/um.md" "$TMP/um.before"
bash "$GEN" --force-bridge "$SRC" "$D" >/dev/null
cmp -s "$D/um.md" "$TMP/um.before" && pass "segunda execução não muda nada" || bad "ponte mudou na segunda execução"
[[ ! -e "$D/commands.test.sh" ]] && pass "só .md vira comando" || bad "copiou arquivo de teste"

# --- links, when this system can create them ---
o="$(bash "$GEN" "$SRC" "$D")"
if [[ -L "$D/um.md" ]]; then
  pass "ponte vira link quando dá"
  echo "corpo novo" >>"$SRC/um.md"
  grep -q 'corpo novo' "$D/um.md" && pass "link acompanha a fonte" || bad "link não acompanha"
  o2="$(bash "$GEN" "$SRC" "$D")"; [[ "$o" == "$o2" ]] && pass "links são idempotentes" || bad "idempotência: $o2"
else
  grep -qxF "$MARK" "$D/um.md" && pass "sem link, continua ponte" || bad "nem link nem ponte"
fi
# --- a command removed upstream disappears; user files stay ---
rm "$SRC/um.md"
o="$(bash "$GEN" "$SRC" "$D")"
[[ ! -e "$D/um.md" && ! -L "$D/um.md" ]] && grep -q 'PRUNED=1' <<<"$o" && pass "comando removido na fonte some" || bad "sobrou comando removido: $o"
[[ -f "$D/meu.md" ]] && pass "comando próprio do usuário fica" || bad "apagou comando do usuário"

if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
