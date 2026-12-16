#!/usr/bin/env bash
# update-global.test.sh — fast-forwards the global install and refuses to touch
# a repository someone is working on.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UP="$ROOT/scripts/update-global.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
has() { if grep -qxF -- "$2" <<<"$1"; then pass "$3"; else bad "$3 (sem '$2' em: $1)"; fi; }
[[ -f "$UP" ]] || { bad "update-global.sh não existe"; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global init.defaultBranch main; git config --global core.autocrlf false

A="$TMP/author"; mkdir -p "$A/agentes" "$A/commands"
echo v1 >"$A/agentes/TL.md"
printf -- '---\ndescription: um\n---\ncorpo\n' >"$A/commands/um.md"
git -C "$A" init -q; git -C "$A" symbolic-ref HEAD refs/heads/main; git -C "$A" add -A; git -C "$A" commit -qm v1
git clone -q --bare "$A" "$TMP/remote.git"
git -C "$A" remote add origin "$TMP/remote.git"
G="$TMP/global"; git clone -q "$TMP/remote.git" "$G"
export AGENTES_PIPELINE_HOME="$G"
head_of() { git -C "$G" rev-parse HEAD; }
publish() { git -C "$A" add -A; git -C "$A" commit -qm "$1"; git -C "$A" push -q origin main; }

o="$(bash "$UP")"; eq "$?" 0 "sem novidade sai 0"
has "$o" "CHANGED=0" "sem novidade nada muda"

echo v2 >"$A/agentes/TL.md"; printf -- '---\ndescription: um\n---\ncorpo novo\n' >"$A/commands/um.md"; publish v2
before="$(git -C "$G" rev-parse --short HEAD)"
o="$(bash "$UP")"
has "$o" "FROM=$before" "mostra a versão anterior"
has "$o" "TO=$(git -C "$A" rev-parse --short HEAD)" "mostra a versão nova"
has "$o" "CHANGED=2" "conta os arquivos"
has "$o" "FILE=agentes/TL.md" "lista os arquivos"
grep -q REINSTALL <<<"$o" && bad "pediu reinstalação sem precisar" || pass "corpo de comando não pede reinstalação"
eq "$(cat "$G/agentes/TL.md")" v2 "a instalação global avançou"

printf -- '---\ndescription: dois\n---\nx\n' >"$A/commands/dois.md"; publish v3
has "$(bash "$UP")" "REINSTALL=yes" "comando novo pede o instalador"
printf -- '---\ndescription: outra\n---\ncorpo novo\n' >"$A/commands/um.md"; publish v4
has "$(bash "$UP")" "REINSTALL=yes" "frontmatter alterado pede o instalador"

echo v5 >"$A/agentes/TL.md"; publish v5
h="$(head_of)"; echo mexendo >>"$G/agentes/TL.md"
o="$(bash "$UP")"; eq "$?" 0 "árvore suja sai 0"
has "$o" "SKIPPED=dirty" "árvore suja não é tocada"; eq "$(head_of)" "$h" "HEAD igual com árvore suja"
git -C "$G" checkout -q -- .
git -C "$G" checkout -q -b trabalho
o="$(bash "$UP")"; has "$o" "SKIPPED=branch trabalho" "outro branch não é tocado"; eq "$(head_of)" "$h" "HEAD igual em outro branch"
git -C "$G" checkout -q main

git -C "$G" commit -q --allow-empty -m local; h="$(head_of)"
o="$(bash "$UP" 2>/dev/null)"; eq "$?" 2 "histórico divergente sai 2"
has "$o" "ERROR=diverged" "histórico divergente é relatado"; eq "$(head_of)" "$h" "HEAD igual quando diverge"
git -C "$G" reset -q --hard HEAD~1; h="$(head_of)"
git -C "$G" remote set-url origin "$TMP/nao-existe.git"
o="$(bash "$UP" 2>/dev/null)"; eq "$?" 2 "remoto inacessível sai 2"
has "$o" "ERROR=fetch" "remoto inacessível é relatado"; eq "$(head_of)" "$h" "HEAD igual sem rede"
mkdir "$TMP/nogit"; o="$(AGENTES_PIPELINE_HOME="$TMP/nogit" bash "$UP")"; eq "$?" 2 "sem git sai 2"
has "$o" "ERROR=not-a-git-repo" "instalação sem git é relatada"

o="$(AGENTES_PIPELINE_HOME="$TMP/sumiu" bash "$UP" 2>&1)"; eq "$?" 2 "instalação ausente sai 2"
has "$o" "ERROR=not-installed" "instalação ausente é relatada"

# --- the command and its mirrors ---
C="$ROOT/commands/orquestrador-atualizar.md"
for t in update-global.sh 'agent-local.sh refresh' 'agent-local.sh status' REINSTALL CONFLICT; do
  for f in "$C" "$ROOT/gemini/skills/orquestrador-atualizar/SKILL.md"; do
    grep -qF -- "$t" "$f" && pass "${f#"$ROOT"/} cita $t" || bad "${f#"$ROOT"/} sem $t"
  done
done
cmp -s "$C" "$ROOT/.claude/commands/orquestrador-atualizar.md" && pass "espelho idêntico" || bad "espelho diferente"
for e in codex cursor; do [[ -f "$ROOT/$e/skills/orquestrador-atualizar/SKILL.md" ]] && pass "dispatcher $e" || bad "dispatcher $e ausente"; done

if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
