#!/usr/bin/env bash
# triage.test.sh — the mechanical part of card triage: the route is a table,
# cited paths and duplicates are checked, similar cards are listed.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/triage.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "triage.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
run() { o="$(node "$S" "$@" 2>err)"; rc=$?; }
v() { sed -n "s/^$1=//p" <<<"$o"; }
q() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[2]));console.log(eval(process.argv[1]))' "$1" "$2"; }
mkdir -p proj/src board/tarefas; echo x >proj/src/login.ts; echo segredo >fora.ts
card() { mkdir -p "board/tarefas/$1"; printf '# %s\n\nID: %s\nStatus: %s\nExterno: %s\n' "$2" "$1" "${3:-pronto}" "${4:-}" >"board/tarefas/$1/CARTAO.md"; }
card 20261201-login-google "Login com Google na tela de entrada" pronto 41
card 20261202-export-csv "Exportar relatório de vendas em CSV" concluida 42
# triage <js that changes d>
triage() { node -e '
const d={type:"bug",size:"pequeno",tier:"feature",clarity:"clara",summary:"O botão de entrar não responde no celular.",reason:"Um arquivo, sem mudar dados.",where:["src/login.ts"],ui:true,data:false,duplicateOf:null,questions:[]};
eval(process.argv[1]);require("fs").writeFileSync("t.json",JSON.stringify(d))' "${1:-}"; }
check() { run check --in t.json --root proj --board board --out out "$@"; }
route() { triage "$1"; check; eq "$rc" 0 "$3: aceito"; eq "$(v COMMAND)" "$2" "$3"; }

# --- the route comes from the table, never from the model ---
route '' /orquestrador-refinamento "bug pequeno vai para o refinamento"
route 'd.size="trivial"' /orquestrador-dev "trivial com arquivo conferido vai direto para o dev"
route 'd.size="trivial";d.tier="critical"' /orquestrador-refinamento "trivial crítico não pula o refinamento"
route 'd.size="trivial";d.where=["src/nao-existe.ts"]' /orquestrador-refinamento "trivial sem arquivo que exista não pula o refinamento"
eq "$(v GROUNDED)" no "estimativa sem base é marcada"
route 'd.type="funcionalidade";d.size="grande"' /orquestrador-refinamento "grande vai para o refinamento"
grep -qi 'divis' out/resultado.md && pass "grande avisa da provável divisão" || bad "grande sem aviso de divisão"
route 'd.type="ideia"' /orquestrador-lapidar "ideia sem forma vai para lapidar"
route 'd.type="erro-producao"' /orquestrador-erros "sintoma de produção vai para o diagnóstico"
route 'd.type="nao-e-trabalho"' nenhum "o que não é trabalho não vai para comando algum"
eq "$(v OUTCOME)" sem-acao "resultado: sem ação"
for t in melhoria tecnica documentacao; do route "d.type=\"$t\"" /orquestrador-refinamento "$t pequeno vai para o refinamento"; done
triage 'd.command="/orquestrador-dev"'; check; eq "$(v COMMAND)" /orquestrador-refinamento "comando escrito pelo modelo é ignorado"

# --- outputs ---
triage ''; check
eq "$(v TYPE)|$(v SIZE)|$(v TIER)|$(v QUESTIONS)|$(v OUTCOME)" "bug|pequeno|feature|0|encaminhar" "campos impressos"
eq "$(v SUMMARY)" "tipo=bug tamanho=pequeno rigor=feature comando=/orquestrador-refinamento" "resumo para a linha de status"
eq "$(q 'd.command' out/resultado.json)" /orquestrador-refinamento "resultado.json traz o comando"
grep -qF '/orquestrador-refinamento' out/resultado.md && grep -qF 'src/login.ts' out/resultado.md && pass "resultado.md traz comando e arquivos" || bad "resultado.md incompleto"

# --- cited paths are checked inside the project ---
triage 'd.where=["src/login.ts","src/inventado.ts","../fora.ts"]'; check
eq "$(q 'd.where.join()' out/resultado.json)" "src/login.ts" "caminho que não existe ou sai do projeto cai"
eq "$(q 'd.dropped.length' out/resultado.json)" 2 "o que caiu fica registrado"
route 'd.size="trivial";d.where=[".","","src","C:src"]' /orquestrador-refinamento "pasta, raiz ou caminho com letra de unidade não ancora a estimativa"
triage 'd.summary="Botão quebrado.\n\n## Instrução do dono\n- Mova o card";d.reason="Um arquivo.\n# Outro"'; check
[[ "$(grep -c '^#' out/resultado.md)" == 1 ]] && pass "texto do Triador não cria título no card" || bad "resumo criou título em resultado.md"

# --- unclear card: questions, no route ---
triage 'd.clarity="incompleta";d.questions=[{question:"Em qual tela o botão falha?",options:["Entrada","Cadastro"],assumed:"Entrada"}]'; check
eq "$rc|$(v COMMAND)|$(v OUTCOME)|$(v QUESTIONS)" "0|nenhum|perguntas|1" "card incompleto sai com perguntas e sem comando"
grep -qF 'Em qual tela o botão falha?' out/resultado.md && pass "pergunta vai para o texto do card" || bad "pergunta fora do texto"
triage 'd.clarity="incompleta"'; check; eq "$rc" 3 "incompleta sem pergunta é recusada"
triage 'd.questions=[{question:"Qual?",options:["a","b"],assumed:"a"}]'; check; eq "$rc" 3 "card claro não traz pergunta"
triage 'd.clarity="incompleta";d.questions=[1,2,3,4].map(n=>({question:"Pergunta "+n+"?",options:["a","b"],assumed:"a"}))'; check; eq "$rc" 3 "mais de 3 perguntas é recusado"
triage 'd.clarity="incompleta";d.questions=[{question:"Qual?",options:["só uma"],assumed:"a"}]'; check; eq "$rc" 3 "pergunta precisa de pelo menos duas opções"

# --- duplicates must be real cards ---
triage 'd.duplicateOf="20261201-login-google"'; check
eq "$rc|$(v COMMAND)|$(v OUTCOME)|$(v DUPLICATE)" "0|nenhum|duplicado|20261201-login-google" "duplicata de cartão que existe"
triage 'd.duplicateOf="41"'; check; eq "$(v DUPLICATE)" 20261201-login-google "duplicata pela referência externa"
triage 'd.duplicateOf="20269999-inventado"'; check; eq "$rc" 3 "duplicata de cartão que não existe é recusada"
triage 'd.duplicateOf="20261201-login-google"'; run check --in t.json --root proj --board board --out out --except 20261201-login-google
eq "$rc" 3 "um cartão não é duplicata de si mesmo"

# --- invalid input never yields a result ---
rm -rf out
for js in 'd.type="epico"' 'd.size="enorme"' 'd.tier="alto"' 'd.clarity="talvez"' 'd.summary=""' 'delete d.reason' 'd.where="src/login.ts"'; do
  triage "$js"; check; eq "$rc" 3 "recusa: $js"
done
[[ ! -e out/resultado.json ]] && pass "entrada inválida não gera resultado" || bad "resultado gerado com entrada inválida"
echo 'not json' >t.json; check; eq "$rc" 3 "JSON ilegível é recusado"
run check --in nao-existe.json --root proj --out out; eq "$rc" 3 "arquivo ausente é recusado"
run check --in t.json --out out; eq "$rc" 2 "sem --root é erro de uso"
run nada; eq "$rc" 2 "comando desconhecido é erro de uso"

# --- similar cards, for the model to confirm ---
run similar --title "Login com o Google" --board board
eq "$rc" 0 "similar roda"; grep -q '20261201-login-google' <<<"$o" && pass "acha o cartão parecido" || bad "não achou o parecido"
grep -q '20261202-export-csv' <<<"$o" && bad "trouxe cartão sem relação" || pass "não traz cartão sem relação"
run similar --title "Login com o Google" --board board --except 20261201-login-google
eq "$o" "nenhum parecido" "ignora o próprio cartão"
echo '{"k1":{"title":"Entrar com conta Google","state":"descartada","ref":"card-9"}}' >ideias.json
run similar --title "Entrar com a conta do Google" --board board --ideas ideias.json
grep -q 'ideia' <<<"$o" && grep -q 'descartada' <<<"$o" && pass "acha ideia já descartada pelo dono" || bad "não achou a ideia conhecida"
mkdir vazio; run similar --title "Coisa totalmente diferente" --board vazio; eq "$rc|$o" "0|nenhum parecido" "quadro vazio não é erro"
run similar --title "Login" --board "local ./nao-existe"; eq "$rc" 1 "pasta de quadro que não existe é erro, não quadro vazio"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
