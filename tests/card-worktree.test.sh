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
bash "$S" remove c2 --merged >/dev/null 2>&1; eq "$?" 2 "--merged exige o commit que entrou no PR"
bash "$S" remove c2 --merged "$(git rev-parse origin/main)" >/dev/null 2>&1; eq "$?" 1 "commit feito depois do merge não é descartado"
h2="$(git -C "$w2" rev-parse HEAD)"; git config status.showUntrackedFiles no; echo z >"$w2/z"
bash "$S" remove c2 --merged "$h2" >/dev/null 2>&1; eq "$?" 1 "arquivo não rastreado segura a remoção mesmo com showUntrackedFiles=no"; rm -f "$w2/z"; git config --unset status.showUntrackedFiles
bash "$S" remove c2 --merged "$h2" >/dev/null; eq "$?" 0 "--merged aceita commit sem remoto (squash)"
bash "$S" remove nada >/dev/null 2>&1; eq "$?" 1 "cópia inexistente sai 1"

# --- a copy another run is using is never removed ---
B="$ROOT/agentes/scripts/board.sh"; card="$(bash "$B" new trava "Trava")"; o="$(bash "$S" create "$card")"; wl="$(val WORKTREE "$o")"; tok="$(bash "$B" lock "$card")"
bash "$S" remove "$card" --merged "$(git -C "$wl" rev-parse HEAD)" >/dev/null 2>&1; eq "$?" 1 "cartão em execução: a cópia não sai"; [[ -d "$wl" ]] && pass "e continua no disco" || bad "apagou cópia em uso"
bash "$B" unlock "$card" "$tok"; bash "$S" remove "$card" --merged "$(git -C "$wl" rev-parse HEAD)" >/dev/null; eq "$?" 0 "livre, sai"
tok="$(bash "$B" lock "$card")"; eq "$?" 0 "e a trava usada na remoção foi solta"; bash "$B" unlock "$card" "$tok"

# --- the branch of a PR: exactly what is published, or nothing ---
bash "$S" create e1 --existing nao-publicada >/dev/null 2>&1; eq "$?" 1 "--existing recusa branch que não está no remoto"
git rev-parse --verify -q nao-publicada >/dev/null && bad "criou a branch" || pass "e não cria branch nenhuma"
pub() { git -C "$A" checkout -q -B "$1" main; echo "$2" >"$A/v.txt"; git -C "$A" add -A; git -C "$A" commit -qm "$2"; git -C "$A" push -q origin "$1"; }
pub pr-2 v1; git fetch -q; git branch -q pr-2 origin/pr-2; echo v2 >"$A/v.txt"; git -C "$A" commit -qam v2; git -C "$A" push -q origin pr-2
o="$(bash "$S" create e2 --existing pr-2)"; eq "$(cat "$(val WORKTREE "$o")/v.txt")" v2 "branch local velha é atualizada"; eq "$(val HEAD "$o")" "$(git rev-parse origin/pr-2)" "informa o commit"
echo v3 >"$A/v.txt"; git -C "$A" commit -qam v3; git -C "$A" push -q origin pr-2
o="$(bash "$S" create e2 --existing pr-2)"; eq "$(cat "$(val WORKTREE "$o")/v.txt")" v3 "cópia que já existia também"
bash "$S" create e2 --existing pr-1 >/dev/null 2>&1; eq "$?" 1 "cópia em outra branch é recusada"; bash "$S" create e2 --branch pr-1 >/dev/null 2>&1; eq "$?" 1 "também com --branch"
pub pr-3 v1; git fetch -q; git branch -q pr-3 origin/pr-3; git worktree add -q "$TMP/wip" pr-3; git -C "$TMP/wip" commit -q --allow-empty -m "wip do dono"; git worktree remove "$TMP/wip"
bash "$S" create e3 --existing pr-3 >/dev/null 2>&1; eq "$?" 1 "commit local não publicado do dono é recusado"; [[ ! -e .agents/.worktrees/e3 ]] && pass "sem deixar cópia" || bad "deixou cópia"

# --- push: only the card branch, never the default one ---
git branch -q dono origin/main; git branch -q -u origin/main dono; git config push.default upstream
o="$(bash "$S" create u1 --branch dono)"; wu="$(val WORKTREE "$o")"; git -C "$wu" commit -q --allow-empty -m c; m0="$(git -C "$TMP/r.git" rev-parse main)"
bash "$S" push u1 >/dev/null 2>&1; eq "$?" 0 "push envia a branch"; eq "$(git -C "$TMP/r.git" rev-parse main)" "$m0" "e nunca a main, mesmo que ela seja o upstream"
eq "$(git -C "$TMP/r.git" rev-parse dono)" "$(git -C "$wu" rev-parse HEAD)" "a branch chegou ao remoto"; git config --unset push.default
git -C "$wu" checkout -q -b Master 2>/dev/null; bash "$S" push u1 >/dev/null 2>&1; eq "$?" 2 "push recusa nome da branch principal"
bash "$S" create c9 --branch Main >/dev/null 2>&1; eq "$?" 2 "maiúscula não engana a proteção"
git -C "$TMP/r.git" branch -q develop main; git -C "$TMP/r.git" symbolic-ref HEAD refs/heads/develop; git remote set-head origin -d
bash "$S" create c9 --branch develop >/dev/null 2>&1; eq "$?" 2 "a branch principal é a que o remoto diz"
o="$(bash "$S" create c9)"; eq "$(val BASE_BRANCH "$o")" develop "e é dela que o cartão parte"

# --- .worktreeinclude: checked against the card branch; no half copy ---
printf 'segredo.env\n' >>.git/info/exclude; git -C "$A" checkout -q main
cp .gitignore "$TMP/gi"; sed -i.bak '/segredo.env/d' .git/info/exclude; rm -f .git/info/exclude.bak; echo 'segredo.env' >>.gitignore; echo s >segredo.env; echo segredo.env >.worktreeinclude
bash "$S" create s1 >/dev/null 2>&1; eq "$?" 1 "segredo que a branch não ignora é recusado"; [[ ! -e .agents/.worktrees/s1 ]] && pass "e a cópia não fica pela metade" || bad "cópia com segredo"
cp "$TMP/gi" .gitignore; rm -f segredo.env .worktreeinclude
mkdir -p sub; echo s >sub/.env; (cd sub && mkdir -p .agents && echo .env >.worktreeinclude && bash "$S" create s2 >"$TMP/s2"); [[ -f "$(val WORKTREE "$(cat "$TMP/s2")")/sub/.env" ]] && pass "projeto em subpasta: o arquivo vai para a subpasta" || bad "subpasta"; rm -rf sub/.worktreeinclude

# --- the owner's other worktrees are not unregistered; a lost copy is recreated ---
git worktree add -q "$TMP/fora" -b do-dono origin/main; mv "$TMP/fora" "$TMP/fora2"; rm -rf .agents/.worktrees/e2
bash "$S" create e2 --existing pr-2 >/dev/null 2>&1; eq "$?" 0 "cópia apagada à mão é recriada"
grep -q '/fora$' <<<"$(git worktree list --porcelain | sed -n 's/^worktree //p')" && pass "worktree do dono fora do ar continua registrada" || bad "desregistrou a worktree do dono"

# --- .agents/ versioned: the copies still stay out of git ---
V="$TMP/versionado"; git clone -q "$TMP/r.git" "$V"; (cd "$V"; mkdir .agents; echo c >.agents/CONTEXTO.md; git add -f .agents; git commit -qm c; bash "$S" create v1 >/dev/null 2>&1); eq "$(git -C "$V" status --porcelain)" "" "com .agents/ versionado as cópias não aparecem no git"

# --- a copy only to read the published code: no branch ---
nb="$(git branch | wc -l)"; o="$(bash "$S" create d1 --detached)"; eq "$?" 0 "cria cópia só de leitura"
eq "$(val BRANCH "$o")|$(val HEAD "$o")" "|$(git rev-parse origin/develop)" "sem branch, no código publicado"; eq "$(git branch | wc -l)" "$nb" "nenhuma branch nova"
git -C "$TMP/r.git" update-ref refs/heads/develop "$(git rev-parse origin/pr-2)"; o="$(bash "$S" create d1 --detached)"; eq "$(val STATE "$o")|$(val HEAD "$o")" "existing|$(git rev-parse origin/pr-2)" "chamar de novo atualiza"
bash "$S" create d1 --branch x/y >/dev/null 2>&1; eq "$?" 1 "cópia de leitura não vira cópia de trabalho"; bash "$S" create c9 --detached >/dev/null 2>&1; eq "$?" 1 "nem o contrário"
bash "$S" push d1 >/dev/null 2>&1; eq "$?" 1 "cópia de leitura não envia nada"; echo lixo >"$(val WORKTREE "$o")/rascunho.txt"
bash "$S" remove d1 >/dev/null; eq "$?" 0 "e sai sem deixar rastro, mesmo com arquivo solto"
card="$(bash "$B" new leitura "Leitura")"; bash "$S" create "$card" --detached >/dev/null; tok="$(bash "$B" lock "$card")"
bash "$S" remove "$card" >/dev/null 2>&1; eq "$?" 1 "cartão em execução por outro: não sai"
bash "$S" remove "$card" --holding errado >/dev/null 2>&1; eq "$?" 1 "token errado: não sai"
bash "$S" remove "$card" --holding "$tok" >/dev/null; eq "$?" 0 "quem tem a trava remove a própria cópia"
bash "$B" refresh-lock "$card" "$tok" >/dev/null 2>&1; eq "$?" 0 "e continua com a trava"; bash "$B" unlock "$card" "$tok"

# --- offline, and outside git ---
git remote set-url origin "$TMP/nao-existe.git"; o="$(bash "$S" create c8 2>/dev/null)"; eq "$?|$(val FETCH "$o")" "0|failed" "sem rede cria e avisa"
bash "$S" create c10 --existing pr-1 >/dev/null 2>&1; eq "$?" 1 "sem rede, --existing recusa"
mkdir "$TMP/n"; cd "$TMP/n"; bash "$S" create c1 >/dev/null 2>&1; eq "$?" 1 "fora do git falha"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
