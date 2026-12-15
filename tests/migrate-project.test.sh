#!/usr/bin/env bash
# migrate-project.test.sh — converts a per-project install into the global
# layout: unchanged templates go away, local rules survive, data is untouched.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -f "$ROOT/scripts/migrate-project.sh" ]] || { echo "FAIL: migrate-project.sh não existe"; exit 1; }
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
has() { if grep -qxF -- "$2" <<<"$1"; then pass "$3"; else bad "$3 (sem '$2' em: $1)"; fi; }
gone() { [[ ! -e "$1" ]] && pass "$2" || bad "$2 ($1 ainda existe)"; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global init.defaultBranch main; git config --global core.autocrlf false
sum() { (cd "$1" && find . -type f ! -path './.git/*' -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done | cksum); }

# --- fake global repository with two template versions ---
G="$TMP/global"; mkdir -p "$G"/{agentes/scripts,commands,skills/coding-standards,gemini/skills/dev,gemini/skills/qa,codex/skills/orquestrador/agents,cursor/skills/orquestrador,cursor/rules,scripts}
cp "$ROOT"/scripts/{migrate-project,rewrite-pipeline-paths,agents-md-block}.sh "$G/scripts/"
cp "$ROOT/agentes/scripts/agent-local.sh" "$G/agentes/scripts/"
persona() { printf '# %s\n\n## Missao\n' "$1"; for i in 1 2 3 4 5 6 7 8; do echo "regra $i de $1"; done; printf '\n## Saida\nrode `%s`\n%s\n' "$2" "$3"; }
for p in TL DEV QA PO PIPELINE ORQUESTRADOR; do persona $p 'bash .agents/scripts/board.sh list' v1 >"$G/agentes/$p.md"; done
echo 'echo v1' >"$G/agentes/scripts/board.sh"
for c in orquestrador orquestrador-pr; do printf -- '---\ndescription: x\n---\nLeia .agents/ORQUESTRADOR.md\n' >"$G/commands/$c.md"; done
for s in dev qa; do printf -- '---\nname: %s\n---\npersona %s\n\n## Aprendizados\n- 2026-01-01: global\n' $s $s >"$G/gemini/skills/$s/SKILL.md"; done
echo std >"$G/skills/coding-standards/SKILL.md"; echo rule >"$G/cursor/rules/coding-standards.mdc"
for e in codex cursor; do echo d >"$G/$e/skills/orquestrador/SKILL.md"; done; echo y >"$G/codex/skills/orquestrador/agents/openai.yaml"
echo 'bloco novo' >"$G/codex/AGENTS-block.md"
git -C "$G" init -q; git -C "$G" add -A; git -C "$G" commit -qm v1
OLD="$TMP/v1"; cp -R "$G" "$OLD"
for p in TL DEV QA PO PIPELINE ORQUESTRADOR; do persona $p 'bash ~/agentes-pipeline/agentes/scripts/board.sh list' v2 >"$G/agentes/$p.md"; done
printf -- '---\ndescription: x\n---\nLeia ~/agentes-pipeline/agentes/ORQUESTRADOR.md\n' >"$G/commands/orquestrador.md"
git -C "$G" add -A; git -C "$G" commit -qm v2
export CLAUDE_CONFIG_DIR="$TMP/profile"
mig() { bash "$G/scripts/migrate-project.sh" "$@"; }

# $1 = folder: an old install with one of each situation
old_install() {
  local p="$1"; mkdir -p "$p"/{.agents/skills,.agents/quadro/tarefas/1,.agents/planos,.claude/commands,.claude/skills,.codex/skills,.cursor/skills,.cursor/rules}
  cp "$OLD"/agentes/*.md "$p/.agents/"; cp -R "$OLD/agentes/scripts" "$p/.agents/scripts"; rm -f "$p/.agents/scripts/agent-local.sh"
  sed 's/$/\r/' "$OLD/agentes/TL.md" >"$p/.agents/TL.md"
  { cat "$OLD/agentes/DEV.md"; printf '\n## Aprendizados\n- 2026-05-01: sempre rode o lint\n'; } >"$p/.agents/DEV.md"
  sed 's/regra 2 de PO/&\nregra extra do projeto/' "$OLD/agentes/PO.md" >"$p/.agents/PO.md"
  sed 's/regra 3 de QA/regra 3 trocada/' "$OLD/agentes/QA.md" >"$p/.agents/QA.md"
  seq 1 80 >"$p/.agents/ORQUESTRADOR.md"
  echo lixo >"$p/.agents/TL.md.new"; echo '{}' >"$p/.agents/.init-manifest.json"
  echo contexto >"$p/.agents/CONTEXTO.md"; echo time >"$p/.agents/TEAM.md"; echo estado >"$p/.agents/PIPELINE-STATE.md"
  echo cartao >"$p/.agents/quadro/tarefas/1/CARTAO.md"; echo plano >"$p/.agents/planos/x.md"; echo meu >"$p/.agents/scripts/meu.sh"
  cp -R "$OLD"/gemini/skills/* "$p/.agents/skills/"; echo '- 2026-06-01: so no gemini' >>"$p/.agents/skills/dev/SKILL.md"
  sed 's/persona qa/persona qa mudada/' "$OLD/gemini/skills/qa/SKILL.md" >"$p/.agents/skills/qa/SKILL.md"
  mkdir -p "$p/.agents/skills/minha"; echo m >"$p/.agents/skills/minha/SKILL.md"
  cp "$OLD"/commands/*.md "$p/.claude/commands/"; echo mine >"$p/.claude/commands/mine.md"
  cp -R "$OLD/skills/coding-standards" "$p/.claude/skills/"
  for e in codex cursor; do cp -R "$OLD/$e/skills/orquestrador" "$p/.$e/skills/"; done
  cp "$OLD/cursor/rules/coding-standards.mdc" "$p/.cursor/rules/"; echo minha >"$p/.cursor/rules/minha.mdc"
  printf 'meu texto\n\n<!-- agentes-pipeline:begin -->\nbloco velho\n<!-- agentes-pipeline:end -->\n' >"$p/AGENTS.md"
}

P="$TMP/projeto com espaço"; old_install "$P"
mig "$P" >/dev/null 2>&1; eq "$?" 4 "sem comandos globais no perfil, recusa"
mkdir -p "$CLAUDE_CONFIG_DIR/commands"; echo x >"$CLAUDE_CONFIG_DIR/commands/orquestrador.md"

# --- dry run ---
before="$(sum "$P")"; dry="$(mig "$P" --dry-run)"; eq "$?" 0 "simulação sai 0"
eq "$(sum "$P")" "$before" "simulação não altera nada"
has "$dry" "REMOVE .agents/TL.md" "simulação lista o que sai"

# --- for real ---
data() { cat "$P"/.agents/{CONTEXTO,TEAM,PIPELINE-STATE}.md "$P/.agents/quadro/tarefas/1/CARTAO.md" "$P/.agents/planos/x.md" "$P/.agents/scripts/meu.sh" "$P/.agents/skills/minha/SKILL.md" "$P/.claude/commands/mine.md" "$P/.cursor/rules/minha.mdc" | cksum; }
d="$(data)"; o="$(mig "$P")"; eq "$?" 0 "migração sai 0"
eq "$(data)" "$d" "dados e arquivos do usuário intactos"
eq "$(grep -v '=' <<<"$o")" "$(grep -v '=' <<<"$dry")" "simulação previu as mesmas decisões"
gone "$P/.agents/TL.md" "cópia igual a versão antiga (CRLF) sai"
gone "$P/.agents/PIPELINE.md" "marca da instalação antiga sai"
gone "$P/.agents/TL.md.new" ".new pendente sai"
gone "$P/.agents/.init-manifest.json" "manifesto antigo sai"
gone "$P/.agents/scripts/board.sh" "script do pipeline sai"
has "$o" "TO_ADJUST .agents/DEV.md" "cópia só com acréscimos vira ajuste"
gone "$P/.agents/DEV.md" "e a cópia sai"
awk '/^## Aprendizados/{s=1} s' "$P/.agents/ajustes/DEV.md" | grep -qx -- '- 2026-05-01: sempre rode o lint' && pass "aprendizado vai para a seção certa" || bad "aprendizado do DEV"
grep -qx -- '- 2026-06-01: so no gemini' "$P/.agents/ajustes/DEV.md" && pass "aprendizado da skill do Antigravity é preservado" || bad "aprendizado do gemini"
eq "$(grep -c '2026-01-01' "$P/.agents/ajustes/DEV.md")" 0 "regra global não vira ajuste"
awk '/^## Aprendizados/{exit} {print}' "$P/.agents/ajustes/PO.md" | grep -qx 'regra extra do projeto' && grep -q 'Missao' "$P/.agents/ajustes/PO.md" && pass "regra acrescentada vai com a seção de origem" || bad "ajuste do PO: $(cat "$P/.agents/ajustes/PO.md" 2>&1)"
grep -q '^KEEP_LOCAL .agents/QA.md base=[0-9a-f]\{40\}$' <<<"$o" && pass "cópia alterada fica, com base" || bad "QA: $o"
grep -q 'regra 3 trocada' "$P/.agents/QA.md" && grep -qF '~/agentes-pipeline/agentes/scripts/board.sh' "$P/.agents/QA.md" && pass "cópia mantida aponta scripts globais" || bad "conteúdo da cópia"
has "$o" "KEEP_LOCAL .agents/ORQUESTRADOR.md base=null" "cópia irreconhecível fica sem base"
gone "$P/.agents/skills/dev" "skill do Antigravity sai"
has "$o" "KEEP_SKILL .agents/skills/qa" "skill customizada fica e é relatada"
gone "$P/.claude/commands/orquestrador.md" "comando local sai"
gone "$P/.claude/skills/coding-standards" "coding-standards local sai"
gone "$P/.codex" "pasta do Codex vazia sai"; gone "$P/.cursor/skills" "skills do Cursor saem"
gone "$P/.cursor/rules/coding-standards.mdc" "regra do Cursor sai"
grep -qx 'bloco novo' "$P/AGENTS.md" && grep -qx 'meu texto' "$P/AGENTS.md" && pass "bloco do AGENTS.md não versionado é atualizado" || bad "AGENTS.md"
b="$P/$(sed -n 's/^BACKUP=//p' <<<"$o")"
[[ -f "$b/.agents/TL.md" && -f "$b/.claude/commands/orquestrador.md" && -f "$b/.codex/skills/orquestrador/SKILL.md" && -f "$b/AGENTS.md" ]] && pass "backup tem tudo o que saiu" || bad "backup incompleto em $b"
cd "$P"
al() { bash "$G/agentes/scripts/agent-local.sh" "$@"; }
has "$(al init)" "LEGACY=no" "projeto migrado não é mais instalação antiga"
has "$(al init)" "STALE=QA" "cópia mantida aparece como desatualizada"
has "$(al refresh QA)" "REFRESHED=QA" "cópia mantida atualiza sem conflito"
grep -q 'regra 3 trocada' .agents/QA.md && grep -qx v2 .agents/QA.md && pass "e fica com a mudança local e a versão nova" || bad "merge da cópia mantida"
cd "$TMP"
has "$(mig "$P")" "NOTHING_TO_MIGRATE" "segunda execução não faz nada"
mkdir -p "$TMP/vazio"; has "$(mig "$TMP/vazio")" "NOTHING_TO_MIGRATE" "projeto sem instalação não muda"
[[ -z "$(ls -A "$TMP/vazio")" ]] && pass "e continua vazio" || bad "criou arquivos no projeto vazio"

# --- git project: nothing versioned changes ---
R="$TMP/repo"; old_install "$R"; cd "$R"; git init -q; printf '.agents/\n.codex/\n.cursor/\n.claude/commands/orq*\n' >.gitignore
git add AGENTS.md .gitignore .claude/skills .claude/commands/mine.md; git commit -qm i; cd "$TMP"
o="$(mig "$R")"; eq "$?" 0 "projeto git migra"
has "$o" "SKIP_TRACKED .claude/skills/coding-standards" "arquivo versionado fica"
has "$o" "STALE_BLOCK AGENTS.md" "bloco versionado só é relatado"
eq "$(git -C "$R" status --porcelain)" "" "git status continua limpo"

# --- versioned commands block the migration ---
V="$TMP/versionado"; old_install "$V"; cd "$V"; git init -q; git add -f .claude/commands/orquestrador.md; git commit -qm i; cd "$TMP"
before="$(sum "$V")"; o="$(mig "$V")"; eq "$?" 3 "comando versionado bloqueia a migração"
has "$o" "BLOCKED .claude/commands/orquestrador.md" "diz qual arquivo bloqueia"
eq "$(sum "$V")" "$before" "bloqueado não altera nada"
mig "$V" --remove-tracked >/dev/null; eq "$?" 0 "com autorização migra"
eq "$(git -C "$V" status --porcelain -- .claude/commands/orquestrador.md)" " D .claude/commands/orquestrador.md" "remoção fica para o usuário commitar"

# --- legacy ./agentes folder ---
L="$TMP/legado"; mkdir -p "$L"; cp -R "$OLD/agentes" "$L/agentes"; echo ctx >"$L/agentes/CONTEXTO.md"
o="$(mig "$L" --dry-run)"; has "$o" "MOVE agentes -> .agents" "simulação cita a pasta antiga"
mig "$L" >/dev/null; eq "$?" 0 "pasta antiga migra"
eq "$(cat "$L/.agents/CONTEXTO.md")" ctx "contexto da pasta antiga é preservado"; gone "$L/agentes" "pasta antiga sai"
T="$TMP/legado-git"; mkdir -p "$T"; cp -R "$OLD/agentes" "$T/agentes"; echo ctx >"$T/agentes/CONTEXTO.md"; git -C "$T" init -q; git -C "$T" add -A; git -C "$T" commit -qm i
mig "$T" >/dev/null; eq "$?" 0 "pasta antiga versionada migra por cópia"
eq "$(git -C "$T" status --porcelain)" "" "sem mexer no que é versionado"
eq "$(cat "$T/.agents/CONTEXTO.md")" ctx "e leva o contexto"
has "$(mig "$T")" "NOTHING_TO_MIGRATE" "e não repete"
B="$TMP/ambos"; old_install "$B"; cp -R "$OLD/agentes" "$B/agentes"
before="$(sum "$B")"; mig "$B" >/dev/null 2>&1; eq "$?" 2 "duas instalações: ambíguo"; eq "$(sum "$B")" "$before" "ambíguo não altera nada"

# --- git refuses to read the repository: never assume "nothing is versioned" ---
D="$TMP/dono"; old_install "$D"; git -C "$D" init -q; git -C "$D" add -A -f; git -C "$D" commit -qm i
before="$(sum "$D")"; err="$(GIT_TEST_ASSUME_DIFFERENT_OWNER=1 mig "$D" 2>&1 >/dev/null)"; eq "$?" 5 "repositório que o git recusa não migra"
eq "$(sum "$D")" "$before" "e nada muda"; grep -q 'safe.directory' <<<"$err" && pass "e mostra a mensagem do git" || bad "sem a mensagem do git: $err"

# --- ./agentes install with newer data already in .agents/ ---
N="$TMP/legado-novo"; mkdir -p "$N/.agents/design-system"; cp -R "$OLD/agentes" "$N/agentes"; mkdir -p "$N/agentes/design-system"
echo velho >"$N/agentes/CONTEXTO.md"; echo novo >"$N/.agents/CONTEXTO.md"; echo velho >"$N/agentes/design-system/t.json"; echo novo >"$N/.agents/design-system/t.json"; echo so-velho >"$N/agentes/TEAM.md"
dry="$(mig "$N" --dry-run)"; has "$dry" "KEEP_NEWER .agents/CONTEXTO.md" "simulação avisa do dado que já existe em .agents/"
o="$(mig "$N")"; eq "$?" 0 "pasta antiga com .agents/ novo migra"
eq "$(cat "$N/.agents/CONTEXTO.md" "$N/.agents/design-system/t.json" "$N/.agents/TEAM.md")" "$(printf 'novo\nnovo\nso-velho')" "dado novo não é sobrescrito"
b="$N/$(sed -n 's/^BACKUP=//p' <<<"$o")"
eq "$(cat "$b/agentes/CONTEXTO.md" "$b/.agents/CONTEXTO.md")" "$(printf 'velho\nnovo')" "backup tem os dois lados"

# --- a failure half way never loses a local rule ---
F="$TMP/falha"; old_install "$F"; mkdir -p "$F/.agents/ajustes/PO.md"   # a folder where a file must be written
mig "$F" >/dev/null 2>&1; [[ $? -ne 0 ]] && pass "falha ao gravar o ajuste é erro" || bad "falha ao gravar passou"
[[ -f "$F/.agents/DEV.md" && -f "$F/.agents/PO.md" ]] && pass "nenhum original sai antes de as regras estarem gravadas" || bad "apagou original antes de gravar"
rmdir "$F/.agents/ajustes/PO.md"; o="$(mig "$F")"; eq "$?" 0 "depois de resolver, migra"
eq "$(grep -c '2026-05-01: sempre rode o lint' "$F/.agents/ajustes/DEV.md")" 1 "repetir não duplica a regra"

Z="$TMP/falha-legado"; mkdir -p "$Z/.agents/ajustes/DEV.md"; cp -R "$OLD/agentes" "$Z/agentes"; echo 'regra propria' >>"$Z/agentes/DEV.md"
mig "$Z" >/dev/null 2>&1; rmdir "$Z/.agents/ajustes/DEV.md"
mig "$Z" >/dev/null 2>&1; eq "$?" 0 "pasta antiga: repetir depois de uma falha funciona"
grep -qx 'regra propria' "$Z/.agents/ajustes/DEV.md" 2>/dev/null && pass "e a regra é levada" || bad "regra da pasta antiga perdida"

# --- versioned personas and manifest ---
K="$TMP/personas-git"; old_install "$K"; rm -rf "$K"/.claude "$K"/.codex "$K"/.cursor "$K"/.agents/skills
git -C "$K" init -q; git -C "$K" add -A; git -C "$K" commit -qm i
o="$(mig "$K")"; eq "$?" 0 "personas versionadas: migra"
eq "$(git -C "$K" status --porcelain | grep -v '^??')" "" "nenhum arquivo versionado muda, nem o manifesto"
has "$o" "ADJUST_TRACKED .agents/DEV.md" "regra de persona versionada é levada e relatada"
grep -q 'sempre rode o lint' "$K/.agents/ajustes/DEV.md" 2>/dev/null && pass "e vale como ajuste" || bad "regra versionada perdida"
cd "$K"; has "$(al resolve QA)" "ORIGEM=local" "persona versionada alterada continua valendo"; has "$(al init)" "LEGACY=no" "e o projeto consta como migrado"; cd "$TMP"
has "$(mig "$K")" "NOTHING_TO_MIGRATE" "e não repete"

# --- the project's own scripts keep their path ---
S="$TMP/script-proprio"; old_install "$S"; printf '%s\n' '- 2026-07-01: rode .agents/scripts/meu.sh e .agents/scripts/board.sh' >>"$S/.agents/DEV.md"
mig "$S" >/dev/null
grep -qF 'rode .agents/scripts/meu.sh e ~/agentes-pipeline/agentes/scripts/board.sh' "$S/.agents/ajustes/DEV.md" && pass "script do projeto mantém o caminho" || bad "caminho do script do projeto: $(grep 2026-07 "$S/.agents/ajustes/DEV.md")"

# --- broken AGENTS.md markers do not abort at the end ---
M="$TMP/marcador"; old_install "$M"; printf 'texto\n<!-- agentes-pipeline:begin -->\nsem fim\n' >"$M/AGENTS.md"; before="$(cat "$M/AGENTS.md")"
o="$(mig "$M" 2>/dev/null)"; eq "$?" 0 "marcador quebrado não interrompe a migração"
has "$o" "STALE_BLOCK AGENTS.md" "e é relatado"; eq "$(cat "$M/AGENTS.md")" "$before" "sem mexer no arquivo"; grep -q '^BACKUP=' <<<"$o" && pass "com resumo" || bad "sem resumo"

# --- global install without git history ---
X="$TMP/global-sem-git"; cp -R "$G" "$X"; rm -rf "$X/.git"; Y="$TMP/py"; old_install "$Y"; before="$(sum "$Y")"
err="$(bash "$X/scripts/migrate-project.sh" "$Y" 2>&1 >/dev/null)"; eq "$?" 2 "global sem git: recusa"; eq "$(sum "$Y")" "$before" "global sem git: nada muda"
[[ "$err" == *"not a git repository"* ]] && pass "com mensagem clara" || bad "mensagem: $err"

# --- the global repository itself ---
mkdir -p "$G/.agents" "$G/.claude/commands"; cp "$OLD"/agentes/*.md "$G/.agents/"; cp "$G"/commands/*.md "$G/.claude/commands/"
mig "$G" >/dev/null; eq "$?" 0 "o próprio repositório global migra"
gone "$G/.agents/TL.md" "só .agents/ é limpa"; [[ -f "$G/.claude/commands/orquestrador.md" && -f "$G/agentes/TL.md" ]] && pass "espelho e fonte ficam" || bad "apagou a fonte"

if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
