#!/usr/bin/env bash
# agent-local.test.sh — session bootstrap and persona resolution: global file,
# registered full copy, additive adjustment, stale detection and refresh.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/agentes/scripts/agent-local.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
has() { if grep -qxF -- "$2" <<<"$1"; then pass "$3"; else bad "$3 (sem '$2' em: $1)"; fi; }
hasnt() { if grep -qF -- "$2" <<<"$1"; then bad "$3 ('$2' em: $1)"; else pass "$3"; fi; }
[[ -f "$SCRIPT" ]] || { bad "agent-local.sh não existe"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global init.defaultBranch main

G="$TMP/global repo"
mkdir -p "$G/agentes"
printf 'linha 1\nlinha 2\nlinha 3\nlinha 4\nlinha 5\nlinha 6\nlinha 7\n' >"$G/agentes/TL.md"
cp "$G/agentes/TL.md" "$G/agentes/DEV.md"
printf 'pipeline\n' >"$G/agentes/PIPELINE.md"
git -C "$G" init -q && git -C "$G" add -A && git -C "$G" commit -qm base
export AGENTES_PIPELINE_HOME="$G"

al() { bash "$SCRIPT" "$@"; }
val() { sed -n "s/^$1=//p" <<<"$2"; }
is_abs() { [[ "$1" == /* || "$1" =~ ^[A-Za-z]:/ ]]; }

# --- global resolution in an untouched folder ---
P="$TMP/meu projeto"; mkdir -p "$P"; cd "$P"
r="$(al resolve TL)"
eq "$(val ORIGEM "$r")" global "pasta sem nada resolve a global"
eq "$(val AJUSTE "$r")" "" "sem ajuste o campo vem vazio"
eq "$(val DESATUALIZADA "$r")" nao "global nunca é desatualizada"
p="$(val PERSONA "$r")"
is_abs "$p" && [[ -f "$p" ]] && pass "PERSONA é caminho absoluto existente" || bad "PERSONA inválida: $p"
[[ ! -e .agents ]] && pass "resolve não cria .agents/" || bad "resolve criou .agents/"
al resolve NOPE >/dev/null 2>&1; eq "$?" 4 "persona inexistente sai 4"
al resolve ../TL >/dev/null 2>&1; eq "$?" 2 "nome com caminho é recusado"
eq "$(val ORIGEM "$(al resolve tl.md)")" global "aceita tl.md como TL"

# --- init outside git ---
o="$(al init)"; eq "$?" 0 "init fora do git sai 0"
[[ -d .agents ]] && pass "init cria .agents/" || bad "init não criou .agents/"
g="$(val GLOBAL "$o")"; is_abs "$g" && [[ -d "$g/agentes" ]] && pass "init dá GLOBAL absoluto" || bad "GLOBAL inválido: $g"
has "$o" "LEGACY=no" "projeto novo não é instalação antiga"

# --- adjustment ---
al adjust TL >/dev/null
a="$(val AJUSTE "$(al resolve TL)")"
is_abs "$a" && [[ -f "$a" ]] && pass "adjust cria o ajuste" || bad "ajuste ausente: $a"
grep -qx '## Aprendizados' .agents/ajustes/TL.md && pass "ajuste nasce com a seção Aprendizados" || bad "ajuste sem Aprendizados"
echo '- regra minha' >>.agents/ajustes/TL.md; al adjust TL >/dev/null
grep -q 'regra minha' .agents/ajustes/TL.md && pass "adjust não sobrescreve" || bad "adjust sobrescreveu"
grep -q "^AJUSTE=TL .*/ajustes/TL.md$" <<<"$(al init)" && pass "init lista o ajuste" || bad "init não lista o ajuste"

# --- full copy ---
al copy TL >/dev/null; r="$(al resolve TL)"
eq "$(val ORIGEM "$r")" local "cópia registrada substitui a global"
eq "$(val DESATUALIZADA "$r")" nao "cópia recém-criada está em dia"
[[ -n "$(val AJUSTE "$r")" ]] && pass "ajuste convive com a cópia" || bad "ajuste sumiu com a cópia"
al copy TL >/dev/null 2>&1; eq "$?" 5 "copy recusa arquivo existente"
sed -i.bak 's/$/\r/' .agents/TL.md; rm -f .agents/TL.md.bak
has "$(al status)" "TL copia em-dia" "CRLF não deixa a cópia desatualizada"
sed -i.bak 's/\r$//' .agents/TL.md; rm -f .agents/TL.md.bak

# --- stale + clean refresh ---
sed -i.bak 's/linha 1/linha 1 local/' .agents/TL.md; rm -f .agents/TL.md.bak
sed -i.bak 's/linha 7/linha 7 global/' "$G/agentes/TL.md"; rm -f "$G/agentes/TL.md.bak"
git -C "$G" commit -qam v2
eq "$(val DESATUALIZADA "$(al resolve TL)")" sim "global avançou: cópia desatualizada"
o="$(al init)"; eq "$?" 0 "cópia desatualizada não impede init"
has "$o" "STALE=TL" "init avisa a cópia desatualizada"
grep -q '^LOCAL=TL ' <<<"$o" && pass "init lista a cópia local" || bad "init não lista a cópia"
has "$(al refresh TL)" "REFRESHED=TL" "refresh sem conflito"
grep -q 'linha 1 local' .agents/TL.md && grep -q 'linha 7 global' .agents/TL.md && pass "merge mantém os dois lados" || bad "merge perdeu conteúdo"
eq "$(val DESATUALIZADA "$(al resolve TL)")" nao "depois do refresh está em dia"
has "$(al refresh TL)" "CURRENT=TL" "refresh repetido não faz nada"

# --- conflict ---
sed -i.bak 's/linha 1.*/linha 1 outra global/' "$G/agentes/TL.md"; rm -f "$G/agentes/TL.md.bak"
git -C "$G" commit -qam v3
cp .agents/TL.md "$TMP/before"
o="$(al refresh)"; eq "$?" 3 "conflito sai 3"
has "$o" "CONFLICT=TL" "conflito é relatado"
cmp -s .agents/TL.md "$TMP/before" && pass "conflito não toca na cópia" || bad "conflito alterou a cópia"
cmp -s .agents/TL.md.new "$G/agentes/TL.md" && pass ".new é a global atual" || bad ".new diferente da global"
has "$(al accept TL)" "ACCEPTED=TL" "accept encerra o conflito resolvido à mão"
[[ ! -e .agents/TL.md.new ]] && has "$(al status)" "TL copia em-dia" "depois do accept está em dia" || bad "accept deixou o .new"

# --- unknown base ---
printf '{\n  "version": 1,\n  "copies": {\n    "TL.md": { "base": null }\n  }\n}\n' >.agents/.copias-locais.json
has "$(al status)" "TL copia base-desconhecida" "base nula aparece no status"
al refresh TL >/dev/null; eq "$?" 3 "base nula vai para o caminho de conflito"
rm -f .agents/TL.md; eq "$(val ORIGEM "$(al resolve TL)")" global "cópia registrada mas apagada volta à global"

# --- legacy install ---
L="$TMP/legado"; mkdir -p "$L/.agents"; cd "$L"
echo velho >.agents/DEV.md; echo velho >.agents/PIPELINE.md
eq "$(val ORIGEM "$(al resolve DEV)")" global "arquivo não registrado é ignorado"
has "$(al init)" "LEGACY=yes" "instalação antiga é detectada"

# --- nested project never reads the parent ---
mkdir -p "$TMP/pai/filho"; cd "$TMP/pai"; al copy TL >/dev/null; al adjust DEV >/dev/null
cd filho; eq "$(val ORIGEM "$(al resolve TL)")" global "filho não lê a cópia do pai"
eq "$(val AJUSTE "$(al resolve DEV)")" "" "filho não lê o ajuste do pai"

# --- git ignore without touching versioned files ---
R="$TMP/repo"; mkdir -p "$R"; cd "$R"; git init -q; echo 'node_modules/' >.gitignore; git add -A; git commit -qm i
al init >/dev/null; al init >/dev/null
eq "$(grep -cx '\.agents/' .git/info/exclude)" 1 "entrada entra uma vez em info/exclude"
eq "$(git status --porcelain)" "" "nenhum arquivo versionado muda"
git worktree add -q "$TMP/wt" -b wt; cd "$TMP/wt"
al init >/dev/null; eq "$?" 0 "init funciona em worktree"
touch .agents/x; eq "$(git status --porcelain)" "" "worktree ignora .agents/"
al ensure-ignored .agents-backups/; cd "$R"
grep -qx '\.agents-backups/' .git/info/exclude && pass "ensure-ignored aceita outro caminho" || bad "ensure-ignored"
V="$TMP/versiona"; mkdir -p "$V/.agents"; cd "$V"; git init -q; echo x >.agents/CONTEXTO.md; git add -A; git commit -qm i
al init >/dev/null
grep -qx '\.agents/' .git/info/exclude 2>/dev/null && bad "escondeu .agents/ que o projeto versiona" || pass "projeto que versiona .agents/ fica como está"

# --- global folder that is not a git repository ---
N="$TMP/nogit"; mkdir -p "$N/agentes"; echo a >"$N/agentes/TL.md"
mkdir -p "$TMP/q"; cd "$TMP/q"
AGENTES_PIPELINE_HOME="$N" al copy TL >/dev/null; echo b >"$N/agentes/TL.md"
eq "$(val DESATUALIZADA "$(AGENTES_PIPELINE_HOME="$N" al resolve TL)")" sim "resolve não precisa de repositório git"
err="$(AGENTES_PIPELINE_HOME="$N" al refresh TL 2>&1 >/dev/null)"; rc=$?
[[ $rc -ne 0 && "$(wc -l <<<"$err")" -eq 1 && "$err" == *git* ]] && pass "refresh sem git falha com uma linha clara" || bad "refresh sem git: rc=$rc '$err'"

# --- a failed write is never reported as success ---
W="$TMP/escrita"; mkdir -p "$W/.agents"; cd "$W"; al copy TL >/dev/null
cp "$G/agentes/TL.md" "$TMP/tl.bak"; echo nova >>"$G/agentes/TL.md"
rm .agents/TL.md; mkdir -p "$TMP/fora"; cp "$TMP/tl.bak" .agents/TL.md; chmod 444 .agents/TL.md
if [[ "$(id -u)" -ne 0 ]]; then
  o="$(al refresh TL 2>/dev/null)"; eq "$?" 1 "sem permissão de escrita, refresh falha"
  hasnt "$o" "REFRESHED=TL" "e não diz que atualizou"
  has "$(al status)" "TL copia desatualizada" "e o aviso continua"
fi
chmod 644 .agents/TL.md; cp "$TMP/tl.bak" "$G/agentes/TL.md"
L="$TMP/pasta-antiga"; mkdir -p "$L/agentes"; echo p >"$L/agentes/PIPELINE.md"; cd "$L"
has "$(al init)" "LEGACY=yes" "pasta ./agentes também é instalação antiga"

# --- documents wired to the script ---
LOCAL_DOC="$ROOT/agentes/LOCAL.md"
grep -qF 'O agente local TL está desatualizado. Rode `/orquestrador-atualizar TL` para atualizar o agente local.' "$LOCAL_DOC" &&
  pass "LOCAL.md tem o aviso exato" || bad "LOCAL.md sem o aviso"
for n in orquestrador time-design orquestrador-{fix,init,plan,pr,refinar,refinamento,team}; do
  for f in "$ROOT/commands/$n.md" "$ROOT/gemini/skills/$n/SKILL.md"; do
    grep -qF 'agent-local.sh init' "$f" && grep -qF 'LOCAL.md' "$f" && pass "${f#"$ROOT"/} prepara a sessão" || bad "${f#"$ROOT"/} não chama agent-local.sh init"
  done
done
dispatch="$(grep -nE '(instru|leia|ler)[^.]*`~/agentes-pipeline/agentes/[A-Z<]' "$ROOT"/agentes/{TIME-DESIGN-FLOW,PLAN-FLOW}.md | grep -iE 'subagente|prompt|instruíd' || true)"
[[ -z "$dispatch" ]] && pass "fluxos sob demanda também disparam com caminho absoluto" || bad "disparo com ~: $dispatch"
grep -qF '<GLOBAL>/agentes/<PERSONA>.md' "$ROOT/agentes/ORQUESTRADOR.md" && pass "disparo usa caminho absoluto" || bad "disparo sem caminho absoluto"
grep -qF '.agents/ajustes/<PERSONA>.md' "$ROOT/agentes/APRENDIZADOS.md" && pass "aprendizado local vai para o ajuste" || bad "APRENDIZADOS.md sem ajustes"

if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
