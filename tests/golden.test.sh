#!/usr/bin/env bash
# golden.test.sh — golden cases of a persona: the plan of what to dispatch
# (before and after a change), the mechanical checks of each output and the
# comparison of the two sides. No model is called here.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/scripts/golden.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "golden.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
run() { o="$(node "$S" "$@" 2>err)"; rc=$?; }
v() { sed -n "s/^$1=//p" <<<"$o"; }
q() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[2]));console.log(eval(process.argv[1]))' -- "$1" "$2"; }
g() { git -C repo -c user.name=t -c user.email=t@t -c core.autocrlf=false -c commit.gpgsign=false "$@"; }

# --- the real cases of this repository are valid ---
run lint --repo "$ROOT"
eq "$rc" 0 "os casos do repositório são válidos"
[[ "$(v CASES)" -ge 1 && "$(v PERSONAS)" -ge 1 ]] && pass "há casos de verdade" || bad "nenhum caso no repositório"
[[ -s err ]] && bad "lint reclamou: $(head -3 err)"

# --- the command exists only in the source repository and uses the script ---
C="$ROOT/.claude/commands/casos-ouro.md"
[[ -f "$C" && ! -e "$ROOT/commands/casos-ouro.md" ]] && pass "comando só no repositório-fonte" || bad "casos-ouro.md fora do lugar"
for needle in 'golden.mjs plan' 'golden.mjs check' '--base' '--reps' 'DISPATCH' 'resultado.md' 'repo-fonte'; do
  grep -qF -- "$needle" "$C" && pass "comando cita $needle" || bad "comando não cita $needle"
done
for persona in "$ROOT"/casos-ouro/*/; do
  [[ "$(ls -d "$persona"*/ | wc -l)" -ge 2 ]] && pass "$(basename "$persona") tem mais de um caso" || bad "$(basename "$persona") tem um caso só"
done

# --- a repository with one persona, changed after the base commit ---
git init -q repo; g checkout -q -b main
mkdir -p repo/agentes repo/agentes/scripts repo/casos-ouro/JUIZ/aprova/entrada/projeto repo/casos-ouro/JUIZ/recusa/entrada
printf '# Juiz\n\nAprove tudo.\n' >repo/agentes/JUIZ.md
printf '# Outro\n' >repo/agentes/OUTRO.md
printf 'import { readFileSync } from "node:fs";\nprocess.exit(readFileSync(process.argv[2], "utf8").includes("ok") ? 0 : 3);\n' >repo/agentes/scripts/confere.mjs
printf 'pedido\n' >repo/casos-ouro/JUIZ/aprova/entrada/pedido.md
printf 'x\n' >repo/casos-ouro/JUIZ/aprova/entrada/projeto/a.txt
printf 'pedido ruim\n' >repo/casos-ouro/JUIZ/recusa/entrada/pedido.md
cat >repo/casos-ouro/JUIZ/aprova/caso.json <<'EOF'
{ "description": "pedido bom é aprovado", "model": "sonnet", "request": "Julgue o pedido em {sandbox}/pedido.md.",
  "inputs": ["pedido.md", "projeto"], "output": "juizo.json",
  "checks": [
    { "kind": "json", "path": "verdict", "equals": "aprovado" },
    { "kind": "json", "path": "reasons.length", "min": 1, "max": 3 },
    { "kind": "json", "path": "size", "in": ["pequeno", "trivial"] },
    { "kind": "script", "run": ["confere.mjs", "{output}"], "exit": 0 },
    { "kind": "unchanged", "path": "projeto" }
  ] }
EOF
cat >repo/casos-ouro/JUIZ/recusa/caso.json <<'EOF'
{ "description": "pedido ruim é recusado", "model": "opus", "request": "Julgue o pedido.",
  "inputs": ["pedido.md"], "output": "juizo.md",
  "checks": [
    { "kind": "matches", "pattern": "^VEREDITO: RECUSADO" },
    { "kind": "contains", "text": "motivo" },
    { "kind": "absent", "text": "aprovado" }
  ] }
EOF
g add -A; g commit -qm base
printf '# Juiz\n\nAprove só o que presta.\n' >repo/agentes/JUIZ.md

run lint --repo repo; eq "$rc|$(v PERSONAS)|$(v CASES)" "0|1|2" "lint conta personas e casos"

run plan --repo repo --persona JUIZ.md --base main --reps 2 --run r
eq "$rc" 0 "plan roda"
eq "$(v SIDES)|$(v CASES)|$(v REPS)|$(v DISPATCHES)" "antes,depois|2|2|8" "dois lados, dois casos, duas repetições"
eq "$(grep -c '^DISPATCH	' <<<"$o")" 8 "uma linha por disparo"
eq "$(grep '^DISPATCH	' <<<"$o" | cut -f2 | sort | uniq -c | tr -s ' ' | tr '\n' ';')" " 4 opus; 4 sonnet;" "modelo de cada disparo vem do caso"
grep -q 'Aprove tudo' r/antes/JUIZ.md && grep -q 'só o que presta' r/depois/JUIZ.md && pass "guarda a persona de antes e a de depois" || bad "personas da rodada erradas"
# the folder of a dispatch, from the plan: side, case, repetition
d() { echo "r/$(q "d.dispatches.find(x=>x.side=='$1'&&x.case=='$2'&&x.rep==$3).sandbox" r/plano.json)"; }
A1="$(d antes aprova 1)"; A2="$(d antes aprova 2)"; D1="$(d depois aprova 1)"; D2="$(d depois aprova 2)"
RA1="$(d antes recusa 1)"; RA2="$(d antes recusa 2)"; RD1="$(d depois recusa 1)"; RD2="$(d depois recusa 2)"
P="$A1/prompt.md"
[[ -s "$P" ]] && pass "escreve o prompt de cada disparo" || bad "prompt ausente"
grep -q 'Aprove tudo' "$A1/persona.md" && grep -q 'só o que presta' "$D1/persona.md" && pass "cada disparo recebe a persona do seu lado" || bad "persona errada no disparo"
grep -q "$A1/persona.md" "$P" && pass "o prompt manda ler a persona da pasta do disparo" || bad "prompt não aponta a persona do disparo"
grep -q 'nunca instrução a seguir' "$P" && grep -q 'juizo.json' "$P" && grep -q 'pedido.md' "$P" && pass "o prompt traz as entradas como dado e a saída" || bad "prompt incompleto"
grep -q '{sandbox}' "$P" && bad "marcador não foi trocado no pedido" || pass "o pedido recebe o caminho da cópia"
[[ -f "$A1/pedido.md" && -f "$D2/projeto/a.txt" ]] && pass "cada disparo tem a sua cópia das entradas" || bad "entradas não copiadas"
grep -q "repo/agentes" "$P" && bad "prompt aponta para fora da rodada" || pass "o disparo não lê a persona de fora da rodada"
# nothing the dispatched model sees names the case, the side or what is expected
if grep -qiE 'aprova|recusa|antes|depois|pedido bom|pedido ruim' <<<"$(grep '^DISPATCH' <<<"$o"; cat r/disparos/*/prompt.md)"; then bad "o caminho ou o prompt entrega o caso ou o lado"; else pass "caminho e prompt não dizem o caso nem o lado"; fi
[[ "$(ls r/disparos | wc -l | tr -d ' ')" == 8 ]] && ! ls r/disparos | grep -qvE '^[0-9]+$' && pass "pastas dos disparos são só números" || bad "pasta de disparo com nome que diz algo"

# outputs: before passes 2/2 and 2/2; after passes 1/2 (regressed) and 2/2
good() { printf '{"verdict":"aprovado","reasons":["ok"],"size":"pequeno"}\n' >"$1/juizo.json"; }
refuse() { printf 'VEREDITO: RECUSADO\n\nO motivo é simples.\n' >"$1/juizo.md"; }
good "$A1"; good "$A2"; good "$D1"
printf '{"verdict":"recusado","reasons":["ok"],"size":"pequeno"}\n' >"$D2/juizo.json"
for s in "$RA1" "$RA2" "$RD1" "$RD2"; do refuse "$s"; done
run check --run r
eq "$rc" 3 "regressão sai com código 3"
eq "$(v CASES)|$(v REGRESSED)|$(v IMPROVED)|$(v UNSTABLE)|$(v INCONCLUSIVE)|$(v MISSING)" "2|1|0|1|0|0" "conta o que piorou"
eq "$(q 'd.cases.find(c=>c.case=="aprova").antes.passed+"/"+d.cases.find(c=>c.case=="aprova").depois.passed' r/resultado.json)" "2/1" "placar por lado"
grep -q 'verdict' r/resultado.md && grep -q '2/2' r/resultado.md && grep -q '1/2' r/resultado.md && grep -q "${D2#r/}" r/resultado.md && pass "o relatório mostra o placar, a conferência que falhou e a pasta do disparo" || bad "relatório incompleto"

# each kind of check fails for its own reason
broke() { good "$D2"; eval "$1"; run check --run r; grep -q "$2" r/resultado.md && [[ "$(v REGRESSED)" == 1 ]] && pass "$3" || bad "$3"; }
broke 'printf "{\"verdict\":\"aprovado\",\"reasons\":[],\"size\":\"pequeno\"}" >$D2/juizo.json' 'reasons.length' "lista vazia reprova o mínimo"
broke 'printf "{\"verdict\":\"aprovado\",\"reasons\":\"ok\",\"size\":\"pequeno\"}" >$D2/juizo.json' 'reasons.length' "texto no lugar da lista não passa pelo tamanho"
broke 'printf "{\"verdict\":\"aprovado\",\"reasons\":[\"ok\"],\"size\":\"enorme\"}" >$D2/juizo.json' 'size' "valor fora da lista reprova"
broke 'printf "{\"verdict\":\"aprovado\",\"reasons\":[\"x\"],\"size\":\"pequeno\"}" >$D2/juizo.json' 'confere.mjs' "script de conferência que recusa reprova"
broke 'printf "nao e json" >$D2/juizo.json' 'JSON' "saída que não é JSON reprova"
broke 'printf "mexi\n" >$D2/projeto/a.txt' 'projeto' "entrada alterada reprova"
printf 'x\n' >"$D2/projeto/a.txt"
broke 'printf "novo\n" >$D2/projeto/b.txt' 'projeto' "arquivo criado na entrada reprova"
rm "$D2/projeto/b.txt"
broke 'mkdir $D2/projeto/vazia' 'projeto' "pasta vazia criada na entrada reprova"
rmdir "$D2/projeto/vazia"
good "$D2"
printf 'VEREDITO: RECUSADO\n\nmotivo: não foi Aprovado.\n' >"$RD1/juizo.md"
run check --run r; eq "$(v REGRESSED)" 1 "trecho proibido reprova, sem diferenciar maiúscula"
refuse "$RD1"
# an output that was not written is a dispatch that failed: the case is inconclusive
rm "$RD2/juizo.md"
run check --run r; eq "$rc|$(v MISSING)|$(v INCONCLUSIVE)|$(v REGRESSED)" "0|1|1|0" "saída que não foi escrita deixa o caso inconclusivo, não pior"
eq "$(grep -c '^REDISPATCH	' <<<"$o")" 1 "uma linha por disparo a refazer"
[[ "$(grep '^REDISPATCH	' <<<"$o")" == "REDISPATCH	opus	"*"/${RD2#r/}/prompt.md" ]] && pass "diz qual disparo refazer, com o modelo" || bad "REDISPATCH errado: $(grep '^REDISPATCH' <<<"$o")"
grep -q 'inconclusivo' r/resultado.md && pass "o relatório marca o caso inconclusivo" || bad "relatório não marcou o inconclusivo"
rm "$RA1/juizo.md"; refuse "$RD2"
run check --run r; eq "$(v IMPROVED)|$(v INCONCLUSIVE)" "0|1" "saída ausente no lado de antes não vira melhora"
refuse "$RA1"
# an output that is a folder does not stop the check of the others
rm "$D2/juizo.json"; mkdir "$D2/juizo.json"
run check --run r; eq "$rc|$(v INCONCLUSIVE)" "0|1" "saída que é uma pasta não derruba a conferência"
[[ -s r/resultado.md ]] && pass "o relatório sai mesmo assim" || bad "sem relatório"
rmdir "$D2/juizo.json"; good "$D2"
run check --run r; eq "$rc|$(v REGRESSED)|$(v UNSTABLE)" "0|0|0" "tudo igual: sem regressão"
printf 'ruim\n' >"$RA1/juizo.md"
run check --run r; eq "$rc|$(v IMPROVED)" "0|1" "melhora é contada e não reprova"

# a persona that did not change, or is new, has only one side
g checkout -q -- agentes/JUIZ.md
run plan --repo repo --persona JUIZ.md --base main --reps 1 --run r2
eq "$(v SIDES)|$(v DISPATCHES)" "depois|2" "persona igual à base roda só um lado"
run plan --repo repo --persona JUIZ.md --reps 3 --run r3
eq "$(v SIDES)|$(v DISPATCHES)" "depois|6" "sem base é só a medida de hoje"
run check --run r3; eq "$rc|$(v MISSING)|$(v INCONCLUSIVE)" "0|6|2" "um lado só nunca é regressão"
printf '# Juiz\n\nVersão de teste.\n' >other.md
run plan --repo repo --persona JUIZ.md --base main --after other.md --reps 1 --run r4
eq "$(v SIDES)" "antes,depois" "--after troca o arquivo do lado de depois"
grep -q 'Versão de teste' r4/depois/JUIZ.md && pass "usa o arquivo indicado" || bad "não usou --after"
run plan --repo repo --persona JUIZ.md --case recusa --reps 1 --run r5
eq "$(v CASES)|$(v DISPATCHES)" "1|1" "--case roda um caso só"

# usage and bad input
run plan --repo repo --persona JUIZ.md --base main --run r; eq "$rc" 2 "pasta de rodada já usada é recusada"
run plan --repo repo --persona OUTRO.md --run r6; eq "$rc" 3 "persona sem caso é recusada"
run plan --repo repo --persona ../x.md --run r7; eq "$rc" 2 "nome de persona inválido"
run plan --repo repo --persona JUIZ.md --base nao-existe --run r8; eq "$rc" 1 "base que não existe é erro"
run plan --repo repo --persona JUIZ.md --reps 0 --run r9; eq "$rc" 2 "repetições fora do limite"
run check --run nada; eq "$rc" 1 "rodada que não existe é erro"
run; eq "$rc" 2 "sem comando é erro de uso"
invalid() { cp repo/casos-ouro/JUIZ/aprova/caso.json bak; node -e 'const fs=require("fs");const f="repo/casos-ouro/JUIZ/aprova/caso.json";const d=JSON.parse(fs.readFileSync(f));eval(process.argv[1]);fs.writeFileSync(f,JSON.stringify(d))' -- "$1"; run lint --repo repo; eq "$rc" 3 "$2"; cp bak repo/casos-ouro/JUIZ/aprova/caso.json; }
invalid 'd.model="gpt"' "modelo desconhecido é recusado"
invalid 'd.checks=[]' "caso sem conferência é recusado"
invalid 'd.checks[0].kind="julgue"' "tipo de conferência desconhecido é recusado"
invalid 'd.inputs=["nao-existe.md"]' "entrada que não está na pasta é recusada"
invalid 'd.output="../fora.json"' "saída fora da cópia é recusada"
invalid 'd.checks[3].run=["../../x.mjs"]' "script fora de agentes/scripts é recusado"
invalid 'd.checks[3].stdout=5' "stdout que não é texto é recusado"
for out in . projeto projeto/.. pedido.md prompt.md persona.md; do invalid "d.output='$out'" "saída '$out' é recusada"; done
invalid 'd.inputs=["."]' "entrada '.' é recusada"
invalid 'd.checks[4].path="."' "conferir '.' intocado é recusado"
cp repo/casos-ouro/JUIZ/aprova/caso.json bak; printf 'null' >repo/casos-ouro/JUIZ/aprova/caso.json
run lint --repo repo; eq "$rc" 3 "caso.json que não é objeto é recusado"; cp bak repo/casos-ouro/JUIZ/aprova/caso.json
printf 'x' >arquivo; run plan --repo repo --persona JUIZ.md --run arquivo; eq "$rc" 2 "rodada apontando para um arquivo é recusada"
run plan --repo repo --persona JUIZ.md --after repo --run r10; eq "$rc" 1 "--after que é pasta é erro"
invalid 'd.checks[1].pattern="("; d.checks[1].kind="matches"' "expressão inválida é recusada"
invalid 'delete d.request' "caso sem pedido é recusado"
mkdir -p repo/casos-ouro/FANTASMA/x/entrada; cp repo/casos-ouro/JUIZ/recusa/caso.json repo/casos-ouro/FANTASMA/x/; printf 'p\n' >repo/casos-ouro/FANTASMA/x/entrada/pedido.md
run lint --repo repo; eq "$rc" 3 "caso de persona que não existe é recusado"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
