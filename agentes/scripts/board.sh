#!/usr/bin/env bash
# board.sh — task board (one card per task) for the pipeline. Deterministic, no LLM.
#
# The board is decentralized: there is no central index file. Each task is a
# folder with its own CARTAO.md, so two devs working on different tasks never
# touch the same file, and the board is always computed from the cards.
#
# Where the board lives (opt-in sharing):
#   local  (default)  .agents/quadro/   — inside .agents/, which is gitignored
#   shared            .agents-shared/   — a visible folder the team may commit
# `share` / `unshare` move the board between the two. Nothing is ever deleted.
#
# Usage: board.sh [--root DIR] <command> [args]
#   where                         print "<mode> <dir>" (mode: local|shared)
#   new <slug> <title...>         create a card (status: refinando), print its id
#   set <id> <field> <value...>   set a header field (Status, Responsável, Branch, Tier, Perfil, Refinamento,
#                                 Externo, Fechamento, Rodada, PR)
#   log <id> <message...>         append a line to the card's "## Log"
#   attach <id> <file...>         copy files into the card's planejamento/ folder
#   show <id>                     print the card
#   list [--remote]               board grouped by status; --remote also reads remote branches
#   related [--except <id>] <path...>  cards whose "## Onde" mentions one of the paths
#   share | unshare               move the board to .agents-shared/ or back to .agents/quadro/
#
# Autonomous (unattended) runs — see ~/agentes-pipeline/agentes/AUTONOMO.md:
#   find-external <ref...>        print the id of the card with that "Externo" reference; "345", "#345",
#                                 "Card 345" and "card  #345" are the same reference
#   find-pr <number|url>          print the id of the card whose "PR" field is that pull request
#   claim <ref> <slug> <title...> atomic find-or-create by external ref; prints "existing <id>" or "new <id>"
#   run-dir <id> [<task>]         create if needed and print the card's own working folder; each
#                                 responsibility after refinement has its own (dev, qa, ajustar-pr)
#   lock <id> [max-age-minutes]   take the card's run lock (default max age: 180) and print its
#                                 token; exit 1 if another run holds it. The limit of whoever holds
#                                 the lock is the one that counts
#   refresh-lock <id> <token>     restart the lock's age during a long run; exit 1 if it was lost
#   unlock <id> <token>           release the card's run lock, only if <token> still owns it
#   learn <id> <PERSONA.md> <rule...>  queue a learning candidate inside the card folder
#   learnings                     print every queued learning candidate, prefixed by card id
#
# Exit codes: 0 ok · 1 not found / refused · 2 usage error
set -euo pipefail

ROOT="."
if [[ "${1:-}" == "--root" ]]; then
  ROOT="${2:?--root requires a directory}"
  shift 2
fi

LOCAL_DIR="$ROOT/.agents/quadro"
SHARED_DIR="$ROOT/.agents-shared"
SHARED_REL=".agents-shared"
STATUSES="refinando pronto em-andamento em-revisao bloqueada concluida cancelada"
FIELDS="Status Responsável Branch Tier Perfil Refinamento Externo Fechamento Rodada PR"
LOCK_MAX_AGE_MINUTES=180

usage() { sed -n '2,/^# Exit codes/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "$1" >&2; exit "${2:-1}"; }

now() { date '+%Y-%m-%d %H:%M'; }

author() {
  local name
  name="$(git -C "$ROOT" config user.name 2>/dev/null || true)"
  [[ -n "$name" ]] || name="${USER:-desconhecido}"
  printf '%s' "$name"
}

current_branch() { git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "-"; }

mode() { [[ -d "$SHARED_DIR" ]] && echo shared || echo local; }
board_dir() { [[ "$(mode)" == shared ]] && echo "$SHARED_DIR" || echo "$LOCAL_DIR"; }

card_path() {
  local id="$1" dir
  dir="$(board_dir)/tarefas/$id"
  [[ -f "$dir/CARTAO.md" ]] || die "cartão não encontrado: $id"
  printf '%s' "$dir/CARTAO.md"
}

valid_status() {
  local s
  for s in $STATUSES; do [[ "$1" == "$s" ]] && return 0; done
  return 1
}

valid_field() {
  local f
  for f in $FIELDS; do [[ "$1" == "$f" ]] && return 0; done
  return 1
}

# Create a file only if it does not exist, with one line of content. Returns 1
# if it already exists. Uses the shell's own noclobber (open with O_EXCL), so
# exclusivity does not depend on the system's mkdir/ln: some coreutils
# implementations report success when two processes race on the same mkdir.
create_exclusive() {
  ( set -o noclobber; printf '%s\n' "$2" >"$1" ) 2>/dev/null
}

# Rewrite a file in place through a temp file (portable: no `sed -i`).
rewrite() {
  local file="$1" tmp
  shift
  tmp="$(mktemp)"
  "$@" <"$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

# Set "Field: value" in the header (before the first "## "); adds it if missing.
set_field() {
  local file="$1" field="$2" value="$3"
  BOARD_VALUE="$value" rewrite "$file" awk -v f="$field" '
    BEGIN { done = 0; v = ENVIRON["BOARD_VALUE"] }
    # Blank lines wait, so a new field lands next to the others.
    !done && /^[ \t\r]*$/ { blank[++n] = $0; next }
    !done && /^## / { print f ": " v; done = 1 }
    { for (i = 1; i <= n; i++) print blank[i]; n = 0 }
    !done && index($0, f ":") == 1 { print f ": " v; done = 1; next }
    { print }
    END { if (!done) print f ": " v; for (i = 1; i <= n; i++) print blank[i] }
  '
}

append_log() {
  local file="$1" line="$2"
  BOARD_VALUE="$line" rewrite "$file" awk '
    BEGIN { l = ENVIRON["BOARD_VALUE"] }
    { lines[NR] = $0 }
    /^## Log[ \t]*$/ { log_at = NR }
    END {
      if (!log_at) {
        for (i = 1; i <= NR; i++) print lines[i]
        print ""; print "## Log"; print l
        exit
      }
      # Insert after the last non-blank line of the "## Log" section.
      end_at = log_at
      for (i = log_at + 1; i <= NR; i++) {
        if (lines[i] ~ /^## /) break
        if (lines[i] !~ /^[ \t]*$/) end_at = i
      }
      for (i = 1; i <= NR; i++) { print lines[i]; if (i == end_at) print l }
    }
  '
}

touch_card() { set_field "$1" "Atualizado" "$(now)"; }

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-48
}

cmd_where() { echo "$(mode) $(board_dir)"; }

cmd_new() {
  [[ $# -ge 2 ]] || usage
  local slug title base id n dir
  slug="$(slugify "$1")"
  shift
  title="$*"
  [[ -n "$slug" ]] || die "slug inválido" 2
  base="$(date '+%Y%m%d')-$slug"
  id="$base"
  n=2
  # Creating CARTAO.md exclusively reserves the id: two simultaneous `new`
  # never share a folder.
  while :; do
    dir="$(board_dir)/tarefas/$id"
    mkdir -p "$dir"
    create_exclusive "$dir/CARTAO.md" "# $title" && break
    [[ -e "$dir/CARTAO.md" ]] || die "não foi possível criar $dir/CARTAO.md"
    id="$base-$n"
    n=$((n + 1))
  done
  cat >"$dir/CARTAO.md" <<EOF
# $title

ID: $id
Status: refinando
Responsável: $(author)
Branch: $(current_branch)
Criado: $(now)
Atualizado: $(now)
Tier: -
Perfil: -
Refinamento: -

## Resumo
(preenchido pelo Orquestrador)

## Onde
(arquivos e módulos tocados — preenchido a partir do refinamento)

## Critérios de aceitação

## Progresso

## Decisões

## Log
- $(now) — $(author) — cartão criado
EOF
  echo "$id"
}

cmd_set() {
  [[ $# -ge 3 ]] || usage
  local id="$1" field="$2" file value
  shift 2
  value="$*"
  valid_field "$field" || die "campo não editável: $field (use: $FIELDS)" 2
  if [[ "$field" == Status ]] && ! valid_status "$value"; then
    die "status inválido: $value (use: $STATUSES)" 2
  fi
  file="$(card_path "$id")"
  set_field "$file" "$field" "$value"
  touch_card "$file"
  if [[ "$field" == Status ]]; then
    append_log "$file" "- $(now) — $(author) — status: $value"
  fi
}

cmd_log() {
  [[ $# -ge 2 ]] || usage
  local id="$1" file
  shift
  file="$(card_path "$id")"
  append_log "$file" "- $(now) — $(author) — $*"
  touch_card "$file"
}

cmd_attach() {
  [[ $# -ge 2 ]] || usage
  local id="$1" file dest f
  shift
  file="$(card_path "$id")"
  dest="$(dirname "$file")/planejamento"
  mkdir -p "$dest"
  for f in "$@"; do
    [[ -f "$f" ]] || die "arquivo não encontrado: $f"
    cp "$f" "$dest/"
  done
  touch_card "$file"
}

cmd_show() {
  [[ $# -eq 1 ]] || usage
  cat "$(card_path "$1")"
}

# One TSV row per card on stdin: id, status, title, owner, branch, updated, source.
card_row() {
  awk -v src="$1" '
    # sub() instead of substr(): byte vs character offsets differ between awks
    # for the accented "Responsável:" label.
    NR == 1 && sub(/^# /, "") { title = $0; next }
    /^## / { exit }
    sub(/^ID:/, "") { id = $0; next }
    sub(/^Status:/, "") { st = $0; next }
    sub(/^Responsável:/, "") { owner = $0; next }
    sub(/^Branch:/, "") { br = $0; next }
    sub(/^Atualizado:/, "") { up = $0; next }
    END {
      gsub(/^[ \t]+|[ \t]+$/, "", id); gsub(/^[ \t]+|[ \t]+$/, "", st)
      gsub(/^[ \t]+|[ \t]+$/, "", owner); gsub(/^[ \t]+|[ \t]+$/, "", br)
      gsub(/^[ \t]+|[ \t]+$/, "", up)
      if (id != "") printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", id, st, title, owner, br, up, src
    }
  '
}

local_rows() {
  local f
  for f in "$(board_dir)"/tarefas/*/CARTAO.md; do
    [[ -f "$f" ]] || continue
    card_row "local" <"$f"
  done
}

# Cards that exist only on remote branches (pushed by other devs, not merged yet).
remote_rows() {
  git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || return 0
  local ref path
  git -C "$ROOT" for-each-ref --format='%(refname:short)' refs/remotes | while IFS= read -r ref; do
    [[ "$ref" == */HEAD || "$ref" != */* ]] && continue
    git -C "$ROOT" ls-tree -r --name-only "$ref" -- "$SHARED_REL/tarefas" 2>/dev/null \
      | { grep '/CARTAO\.md$' || true; } | while IFS= read -r path; do
        git -C "$ROOT" show "$ref:$path" 2>/dev/null | card_row "$ref" || true
      done
  done
  return 0
}

cmd_list() {
  local remote=0 rows
  [[ "${1:-}" == "--remote" ]] && remote=1
  rows="$(mktemp)"
  local_rows >"$rows"
  [[ "$remote" == 1 ]] && remote_rows >>"$rows"
  if [[ "$(mode)" == shared ]]; then
    echo "Quadro compartilhado ($(board_dir))"
  else
    echo "Quadro local, fora do git ($(board_dir))"
  fi
  if [[ ! -s "$rows" ]]; then
    echo "  nenhuma tarefa no quadro"
    rm -f "$rows"
    return 0
  fi
  # Dedup by id: the local copy wins; among remote copies, the newest update wins.
  awk -F'\t' -v order="$STATUSES" '
    {
      id = $1
      if (!(id in row)) { row[id] = $0; up[id] = $6; src[id] = $7; ids[++n] = id; next }
      if (src[id] == "local") next
      if ($7 == "local" || $6 > up[id]) { row[id] = $0; up[id] = $6; src[id] = $7 }
    }
    END {
      k = split("em-andamento em-revisao bloqueada pronto refinando concluida cancelada", seq, " ")
      for (s = 1; s <= k; s++) {
        printed = 0
        for (i = 1; i <= n; i++) {
          split(row[ids[i]], c, "\t")
          if (c[2] != seq[s]) continue
          if (!printed) { printf "\n%s\n", toupper(seq[s]); printed = 1 }
          where = (c[7] == "local") ? "" : "  [" c[7] "]"
          printf "  %s  %s — %s (%s) · atualizado %s%s\n", c[1], c[3], c[4], c[5], c[6], where
        }
      }
      for (i = 1; i <= n; i++) {
        split(row[ids[i]], c, "\t")
        if (index(" " order " ", " " c[2] " ") == 0) printf "\n?? status desconhecido: %s (%s)\n", c[1], c[2]
      }
    }
  ' "$rows"
  rm -f "$rows"
}

cmd_related() {
  local except="" f p hits st id title owner br found=0
  if [[ "${1:-}" == "--except" ]]; then
    except="${2:?--except requires an id}"
    shift 2
  fi
  [[ $# -ge 1 ]] || usage
  for f in "$(board_dir)"/tarefas/*/CARTAO.md; do
    [[ -f "$f" ]] || continue
    [[ -n "$except" && "$(basename "$(dirname "$f")")" == "$except" ]] && continue
    hits=""
    for p in "$@"; do
      if awk '/^## Onde[ \t]*$/{s=1; next} /^## /{s=0} s' "$f" | grep -qF -- "$p"; then
        hits="$hits $p"
      fi
    done
    [[ -n "$hits" ]] || continue
    found=1
    IFS=$'\t' read -r id st title owner br _ _ < <(card_row local <"$f")
    if [[ "$st" == em-andamento || "$st" == em-revisao ]]; then
      echo "CONFLITO  $id  $title — $owner ($br) está com status $st e toca:$hits"
    else
      echo "RELACIONADA  $id  $title — $st — toca:$hits"
    fi
  done
  [[ "$found" == 1 ]] || echo "nenhuma tarefa relacionada"
}

# Value of an ASCII-named header field (before the first "## "), trimmed.
header_field() {
  awk -v f="$2" '
    /^## / { exit }
    index($0, f ":") == 1 {
      v = substr($0, length(f) + 2)
      gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      print v
      exit
    }
  ' "$1"
}

# One spelling per reference, or the same card would be created twice.
normalize_ref() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//; s/^(card|cart(ã|a)o)[ :#]+//; s/^#//'
}

cmd_find_external() {
  [[ $# -ge 1 ]] || usage
  local ref f value updated best="" best_updated=""
  ref="$(normalize_ref "$*")"
  for f in "$(board_dir)"/tarefas/*/CARTAO.md; do
    [[ -f "$f" ]] || continue
    value="$(header_field "$f" Externo)"
    [[ -n "$value" && "$value" != "-" ]] || continue
    [[ "$value" == "$ref" || "$(normalize_ref "$value")" == "$ref" ]] || continue
    updated="$(header_field "$f" Atualizado)"
    if [[ -z "$best" || "$updated" > "$best_updated" ]]; then
      best="$(basename "$(dirname "$f")")"
      best_updated="$updated"
    fi
  done
  [[ -n "$best" ]] || die "nenhum cartão com Externo: $ref"
  echo "$best"
}

cmd_find_pr() {
  [[ $# -eq 1 && "$1" =~ ^(https?://.*/)?([1-9][0-9]*)/?$ ]] || usage
  local number="${BASH_REMATCH[2]}" f
  for f in "$(board_dir)"/tarefas/*/CARTAO.md; do
    [[ -f "$f" ]] || continue
    if [[ "$(header_field "$f" PR)" =~ (^|/)$number/?$ ]]; then
      basename "$(dirname "$f")"
      return 0
    fi
  done
  die "nenhum cartão com PR: $1"
}

# Run state of autonomous executions is per machine: never versioned.
ensure_run_ignore() {
  [[ "$(mode)" == shared ]] || return 0
  [[ -f "$SHARED_DIR/.gitignore" ]] && grep -qxF 'tarefas/*/run/' "$SHARED_DIR/.gitignore" && return 0
  cat >>"$SHARED_DIR/.gitignore" <<'EOF'
tarefas/*/run/
tarefas/*/.lock*
tarefas/*/aprendizados-candidatos.md
.claim.lock
EOF
}

# Short board-wide mutex for find-or-create. It only guards a few file
# operations, so a mutex still held after ~10s belongs to a dead process.
claim_mutex() {
  local mutex tries=0
  mutex="$(board_dir)/.claim.lock"
  mkdir -p "$(board_dir)"
  until create_exclusive "$mutex" "$$"; do
    tries=$((tries + 1))
    if (( tries > 50 )); then
      rm -f "$mutex"
      tries=0
    fi
    sleep 0.2
  done
}

cmd_claim() {
  [[ $# -ge 3 ]] || usage
  local ref="$1" slug="$2" id
  shift 2
  [[ -n "$ref" && "$ref" != "-" ]] || die "referência externa inválida" 2
  ensure_run_ignore
  claim_mutex
  if id="$(cmd_find_external "$ref" 2>/dev/null)"; then
    rm -f "$(board_dir)/.claim.lock"
    echo "existing $id"
    return 0
  fi
  if ! id="$(cmd_new "$slug" "$@")"; then
    rm -f "$(board_dir)/.claim.lock"
    die "não foi possível criar o cartão para: $ref"
  fi
  set_field "$(board_dir)/tarefas/$id/CARTAO.md" Externo "$ref"
  rm -f "$(board_dir)/.claim.lock"
  echo "new $id"
}

cmd_run_dir() {
  [[ $# -eq 1 || ( $# -eq 2 && "${2:-}" =~ ^[a-z][a-z-]*$ ) ]] || usage
  local file dir
  file="$(card_path "$1")"
  ensure_run_ignore
  dir="$(dirname "$file")/run${2:+/$2}"
  mkdir -p "$dir"
  echo "$dir"
}

lock_token() { printf '%s-%s-%s' "$$" "$(date +%s)" "$RANDOM"; }

# The lock is one file, "<token> <epoch> <max age>", created exclusively.
cmd_lock() {
  [[ $# -ge 1 && $# -le 2 ]] || usage
  local id="$1" max_age="${2:-$LOCK_MAX_AGE_MINUTES}" file lock owner created limit age token
  [[ "$max_age" =~ ^[0-9]+$ ]] || die "max-age-minutes inválido: $max_age" 2
  max_age=$((10#$max_age))
  file="$(card_path "$id")"
  ensure_run_ignore
  lock="$(dirname "$file")/.lock"
  token="$(lock_token)"
  if create_exclusive "$lock" "$token $(date +%s) $max_age"; then
    echo "$token"
    return 0
  fi
  owner="" created="" limit=""
  read -r owner created limit <"$lock" 2>/dev/null || true
  # Empty = the owner is between creating the file and writing to it: held.
  [[ "$created" =~ ^[0-9]+$ ]] || die "cartão em execução: $id (trava recém-criada)"
  age=$(( $(date +%s) - 10#$created ))
  [[ "$limit" =~ ^[0-9]+$ ]] || limit="$max_age"
  (( age > 10#$limit * 60 )) || die "cartão em execução: $id (trava de $((age / 60)) min atrás)"
  # Abandoned. Only one taker may replace it: the takeover itself is guarded
  # by an exclusive marker (a marker left by a dead taker expires in 60s).
  if ! create_exclusive "$lock.takeover" "$(date +%s)"; then
    created=""
    read -r created <"$lock.takeover" 2>/dev/null || true
    if [[ "$created" =~ ^[0-9]+$ ]] && (( $(date +%s) - 10#$created > 60 )); then
      rm -f "$lock.takeover"
    fi
    die "cartão em execução: $id (trava sendo assumida por outra execução)"
  fi
  # Re-check under the marker: another taker may have replaced the lock
  # between our read and our marker.
  local owner_now="" created_now=""
  read -r owner_now created_now _ <"$lock" 2>/dev/null || true
  if [[ "$owner_now" != "$owner" || "$created_now" != "$created" ]]; then
    rm -f "$lock.takeover"
    die "cartão em execução: $id (trava assumida por outra execução)"
  fi
  rm -f "$lock"
  if ! create_exclusive "$lock" "$token $(date +%s) $max_age"; then
    rm -f "$lock.takeover"
    die "cartão em execução: $id (trava assumida por outra execução)"
  fi
  rm -f "$lock.takeover"
  append_log "$file" "- $(now) — $(author) — trava abandonada assumida (idade: $((age / 60)) min)"
  echo "$token"
}

cmd_refresh_lock() {
  [[ $# -eq 2 ]] || usage
  local file lock owner="" limit=""
  file="$(card_path "$1")"
  lock="$(dirname "$file")/.lock"
  read -r owner _ limit <"$lock" 2>/dev/null || true
  [[ -n "$owner" && "$owner" == "$2" ]] || die "a trava não é mais desta execução: $1"
  printf '%s %s %s\n' "$owner" "$(date +%s)" "${limit:-$LOCK_MAX_AGE_MINUTES}" >"$lock.$2"
  mv -f "$lock.$2" "$lock"
}

cmd_unlock() {
  [[ $# -eq 2 ]] || usage
  local file lock owner=""
  file="$(card_path "$1")"
  lock="$(dirname "$file")/.lock"
  [[ -e "$lock" ]] || return 0
  read -r owner _ <"$lock" 2>/dev/null || true
  if [[ "$owner" != "$2" ]]; then
    echo "trava de outra execução — não liberada: $1" >&2
    return 0
  fi
  rm -f "$lock"
}

cmd_learn() {
  [[ $# -ge 3 ]] || usage
  local id="$1" persona="$2" file
  shift 2
  file="$(card_path "$id")"
  ensure_run_ignore
  printf -- '- %s (persona: %s): %s\n' "$(date '+%Y-%m-%d')" "$persona" "$*" \
    >>"$(dirname "$file")/aprendizados-candidatos.md"
}

cmd_learnings() {
  local f id found=0
  for f in "$(board_dir)"/tarefas/*/aprendizados-candidatos.md; do
    [[ -s "$f" ]] || continue
    found=1
    id="$(basename "$(dirname "$f")")"
    awk -v id="$id" '{ print id " " $0 }' "$f"
  done
  [[ "$found" == 1 ]] || echo "nenhuma candidata"
}

cmd_share() {
  if [[ "$(mode)" == shared ]]; then
    ensure_run_ignore
    echo "o quadro já está compartilhado em $SHARED_DIR"
    return 0
  fi
  if [[ -d "$LOCAL_DIR" ]]; then
    mv "$LOCAL_DIR" "$SHARED_DIR"
  fi
  mkdir -p "$SHARED_DIR/tarefas"
  cat >"$SHARED_DIR/README.md" <<'EOF'
# Quadro de tarefas compartilhado

Cada pasta em `tarefas/` é uma tarefa: `CARTAO.md` diz o status (refinando,
pronto, em-andamento, em-revisao, bloqueada, concluida, cancelada), quem está
com ela, em qual branch, onde mexe e o histórico. `refinamento.html` (abra no
navegador) é o documento de refinamento: o quê, onde, por quê e as dúvidas
respondidas antes do desenvolvimento.

Ver o quadro inteiro, inclusive o que outros devs já subiram em branches
ainda não mergeadas: `bash ~/agentes-pipeline/agentes/scripts/board.sh list --remote`.

Nada aqui pode conter segredo, token, dado pessoal ou URL interna sensível:
esta pasta vai para o repositório.
EOF
  ensure_run_ignore
  echo "quadro compartilhado em $SHARED_DIR — revise o conteúdo e commite quando quiser"
  echo "AVISO: tudo em $SHARED_REL/ passa a ser versionável; não grave segredos nos cartões"
}

cmd_unshare() {
  if [[ "$(mode)" == local ]]; then
    echo "o quadro já é local em $LOCAL_DIR"
    return 0
  fi
  [[ -e "$LOCAL_DIR" ]] && die "já existe $LOCAL_DIR — mova-o antes de descompartilhar"
  mkdir -p "$ROOT/.agents"
  mv "$SHARED_DIR" "$LOCAL_DIR"
  rm -f "$LOCAL_DIR/README.md" "$LOCAL_DIR/.gitignore"
  echo "quadro movido para $LOCAL_DIR (local)"
  if git -C "$ROOT" ls-files --error-unmatch "$SHARED_REL" >/dev/null 2>&1; then
    echo "AVISO: $SHARED_REL/ já estava commitado; remova-o do histórico com 'git rm -r --cached $SHARED_REL' se for o caso"
  fi
}

cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift
case "$cmd" in
  where) cmd_where ;;
  new) cmd_new "$@" ;;
  set) cmd_set "$@" ;;
  log) cmd_log "$@" ;;
  attach) cmd_attach "$@" ;;
  show) cmd_show "$@" ;;
  list) cmd_list "$@" ;;
  related) cmd_related "$@" ;;
  find-external) cmd_find_external "$@" ;;
  find-pr) cmd_find_pr "$@" ;;
  claim) cmd_claim "$@" ;;
  run-dir) cmd_run_dir "$@" ;;
  lock) cmd_lock "$@" ;;
  refresh-lock) cmd_refresh_lock "$@" ;;
  unlock) cmd_unlock "$@" ;;
  learn) cmd_learn "$@" ;;
  learnings) cmd_learnings ;;
  share) cmd_share ;;
  unshare) cmd_unshare ;;
  -h|--help|help) usage ;;
  *) usage ;;
esac
