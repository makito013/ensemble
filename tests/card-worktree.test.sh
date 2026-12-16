#!/usr/bin/env bash
# card-worktree.test.sh — one isolated working copy per card.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/card-worktree.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
val() { sed -n "s/^$1=//p" <<<"$2"; }
[[ -f "$S" ]] || { bad "card-worktree.sh não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid; git config --global core.autocrlf false

A="$TMP/autor"; mkdir "$A"; git -C "$A" init -q; git -C "$A" symbolic-ref HEAD refs/heads/main
echo um >"$A/a.txt"; printf '.env\n.env.local\nnode_modules/\n' >"$A/.gitignore"; git -C "$A" add -A; git -C "$A" commit -qm i
git clone -q --bare "$A" "$TMP/r.git"; P="$TMP/meu projeto"; git clone -q "$TMP/r.git" "$P"
git -C "$A" remote add origin "$TMP/r.git"; echo dois >"$A/a.txt"; git -C "$A" commit -qam ii; git -C "$A" push -q origin main
cd "$P"; mkdir .agents; echo '.agents/' >>.git/info/exclude
echo trabalho >>a.txt; git checkout -q -b coisa-minha; before="$(git status --porcelain; git branch --show-current)"

o="$(bash "$S" create c1)"; eq "$?" 0 "cria a cópia"
w="$(val WORKTREE "$o")"; [[ "$w" == /* || "$w" =~ ^[A-Za-z]:/ ]] && [[ -d "$w" ]] && pass "caminho absoluto" || bad "caminho: $w"
eq "$(val BRANCH "$o")" "feat/c1" "branch padrão"
eq "$(cat "$w/a.txt")" dois "parte da main publicada, não da local velha"
eq "$(val BASE "$o")" "$(git rev-parse origin/main)" "informa o commit base"
eq "$(val BASE_BRANCH "$o")" main "informa a branch base"
eq "$(git status --porcelain; git branch --show-current)" "$before" "a pasta do dono não muda"
echo x >"$w/novo.txt"
o2="$(bash "$S" create c1)"; eq "$(val WORKTREE "$o2")|$(val STATE "$o2")" "$w|existing" "chamar de novo devolve a mesma"
[[ -f "$w/novo.txt" ]] && pass "e preserva o trabalho" || bad "perdeu o trabalho"
eq "$(val BASE "$o2")" "$(val BASE "$o")" "a base continua a mesma"
o3="$(bash "$S" create c2 --branch fix/outro)"; eq "$(val BRANCH "$o3")" fix/outro "branch escolhida"
[[ "$(val WORKTREE "$o3")" != "$w" ]] && pass "cada cartão tem a sua" || bad "mesma pasta"
for b in main master; do bash "$S" create c3 --branch $b >/dev/null 2>&1; eq "$?" 2 "recusa a branch $b"; done
bash "$S" create '../fora' >/dev/null 2>&1; eq "$?" 2 "id com caminho é recusado"
bash "$S" create c4 --branch fix/outro >/dev/null 2>&1; eq "$?" 1 "branch em uso por outro cartão é recusada"

# --- an existing remote branch (a PR) ---
git -C "$A" checkout -q -b pr-1; echo pr >"$A/pr.txt"; git -C "$A" add -A; git -C "$A" commit -qm pr; git -C "$A" push -q origin pr-1
o="$(bash "$S" create c5 --branch pr-1)"; [[ -f "$(val WORKTREE "$o")/pr.txt" ]] && pass "abre a branch de um PR existente" || bad "branch do PR: $o"
eq "$(val BASE "$o")" "$(git merge-base origin/main origin/pr-1)" "base do PR é o ponto de saída"

# --- ignored files, only when the project asks ---
echo s >.env; echo l >.env.local; mkdir -p node_modules/x; echo n >node_modules/x/i.js
o="$(bash "$S" create c6)"; [[ ! -e "$(val WORKTREE "$o")/.env" ]] && pass "arquivo ignorado não é copiado" || bad "copiou .env"
printf '# comentário\n.env\na.txt\n' >.worktreeinclude
o="$(bash "$S" create c7)"; w7="$(val WORKTREE "$o")"; [[ -f "$w7/.env" && ! -e "$w7/.env.local" ]] && pass "copia só o que .worktreeinclude lista" || bad ".worktreeinclude"
eq "$(cat "$w7/a.txt")" dois "arquivo versionado nunca é copiado por cima"; rm .worktreeinclude

# --- list and remove ---
grep -q '^c1 feat/c1 ' <<<"$(bash "$S" list)" && pass "lista as cópias" || bad "list: $(bash "$S" list)"
bash "$S" remove c1 >/dev/null 2>&1; eq "$?" 1 "não remove com mudança não commitada"; [[ -f "$w/novo.txt" ]] && pass "e mantém tudo" || bad "apagou"
git -C "$w" add -A; git -C "$w" commit -qm x; bash "$S" remove c1 >/dev/null 2>&1; eq "$?" 1 "não remove com commit não enviado"
git -C "$w" push -q -u origin feat/c1; bash "$S" remove c1 >/dev/null; eq "$?" 0 "remove depois de enviado"; [[ ! -d "$w" ]] && pass "a pasta sai" || bad "pasta ficou"
git rev-parse --verify -q feat/c1 >/dev/null && pass "a branch fica" || bad "apagou a branch"
w2="$(val WORKTREE "$o3")"; echo y >"$w2/y"; git -C "$w2" add -A; git -C "$w2" commit -qm y
bash "$S" remove c2 --merged >/dev/null; eq "$?" 0 "--merged aceita commit sem remoto (squash)"
bash "$S" remove nada >/dev/null 2>&1; eq "$?" 1 "cópia inexistente sai 1"

# --- offline, and outside git ---
git remote set-url origin "$TMP/nao-existe.git"; o="$(bash "$S" create c8 2>/dev/null)"; eq "$?|$(val FETCH "$o")" "0|failed" "sem rede cria e avisa"
mkdir "$TMP/n"; cd "$TMP/n"; bash "$S" create c1 >/dev/null 2>&1; eq "$?" 1 "fora do git falha"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
