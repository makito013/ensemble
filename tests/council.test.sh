#!/usr/bin/env bash
# council.test.sh — ballots, tally and registry of the ideas council.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/council.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "council.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
run() { o="$(node "$S" "$@" 2>err)"; rc=$?; }
v() { sed -n "s/^$1=//p" <<<"$o"; }
q() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[2]));console.log(eval(process.argv[1]))' "$1" "$2"; }
mkdir -p code/src; printf 'a\nb\nc\n' >code/src/app.ts; echo segredo >fora.ts
# ideas <js that changes d>
ideas() { node -e '
const idea=(id,o={})=>({id,title:"Ideia "+id,problem:"p",proposal:"faz",audience:"quem usa",evidence:["src/app.ts:2"],firstStep:"passo",successMetric:"m",sources:["usuario"],...o});
const d={mode:"ideias",ideas:[idea("I1"),idea("I2",{sources:["cetico","negocio"]}),idea("I3")],questions:[]};
eval(process.argv[1]);require("fs").writeFileSync("ideas.json",JSON.stringify(d))' "${1:-}"; }
# vote <seat> <id:value:effort:confidence:stance>...
vote() { local seat="$1"; shift; mkdir -p b; node -e '
const [seat,...vs]=process.argv.slice(1);require("fs").writeFileSync(`b/voto-${seat}.json`,JSON.stringify({seat,votes:vs.map(x=>{const[id,value,effort,confidence,stance]=x.split(":");return{id,value:+value,effort:+effort,confidence:+confidence,stance,objection:`objeção de ${seat} a ${id}`}})}))' "$seat" "$@"; }

# --- ballots: nobody knows whose idea it is, and the order is not the same ---
ideas; run ballot --ideas ideas.json --code code --out b; eq "$rc" 0 "monta as cédulas"
eq "$(ls b/cedula-*.json | wc -l | tr -d ' ')" 4 "uma por cadeira"
grep -q 'sources' b/cedula-*.json && bad "a cédula revela a autoria" || pass "a cédula não revela a autoria"
eq "$(q 'd.ideas.map(i=>i.id).sort().join()' b/cedula-usuario.json)" "I1,I2,I3" "com todas as ideias"
[[ "$(q 'd.ideas[0].id' b/cedula-usuario.json)" != "$(q 'd.ideas[0].id' b/cedula-negocio.json)" ]] && pass "a ordem muda entre as cadeiras" || bad "mesma ordem para todos"
ideas 'delete d.ideas[1].proposal'; run ballot --ideas ideas.json --code code --out b2; eq "$rc" 3 "ideia incompleta é recusada"; grep -q 'I2.*proposal' err && pass "dizendo o que falta" || bad "sem dizer o que falta: $(cat err)"
ideas 'd.ideas[2].id="I1"'; run ballot --ideas ideas.json --code code --out b2; eq "$rc" 3 "id repetido é recusado"
ideas 'd.ideas=[]'; run ballot --ideas ideas.json --code code --out b2; eq "$rc" 3 "lista vazia é recusada"
ideas 'for(let i=4;i<=9;i++)d.ideas.push(idea("I"+i))'; run ballot --ideas ideas.json --code code --out b2; eq "$rc" 3 "mais de 8 ideias é recusado"
echo '{' >ruim.json; run ballot --ideas ruim.json --code code --out b2; eq "$rc" 3 "JSON quebrado é recusado"; grep -q '    at ' err && bad "despejou a pilha" || pass "com mensagem clara"

# --- evidence is checked, not believed ---
ideas 'd.ideas[0].evidence=["src/app.ts:2","src/nao.ts:1","src/app.ts:99","../fora.ts:1"];d.ideas[1].evidence=["src/sumiu.ts"];d.ideas[2].evidence=["CONTEXTO: fluxo de convite"]'
run ballot --ideas ideas.json --code code --out b; eq "$(q 'd.ideas.find(i=>i.id=="I1").evidence.join()' b/cedula-usuario.json)" "src/app.ts:2" "só fica a evidência que existe no código, e dentro dele"
eq "$(q 'd.ideas.find(i=>i.id=="I2").grounded+" "+d.ideas.find(i=>i.id=="I3").grounded' b/cedula-usuario.json)" "false true" "ideia sem evidência válida é marcada; contexto do projeto vale"
eq "$(v UNGROUNDED)" 1 "e contada"

# --- tally ---
ideas; run ballot --ideas ideas.json --code code --out b
vote usuario I1:5:2:4:apoia I2:5:1:4:apoia I3:3:3:3:ressalva
vote negocio I1:5:2:4:apoia I2:1:1:4:contra I3:2:4:2:contra
vote engenharia I1:4:2:4:apoia I2:3:1:4:ressalva I3:2:5:2:contra
vote cetico I1:4:3:3:ressalva I2:2:2:3:ressalva I3:1:5:2:contra
run tally --ideas ideas.json --ballots b --out r; eq "$rc" 0 "apura"
eq "$(q 'd.ranking.map(i=>i.id+":"+i.outcome).join()' r/resultado.json)" "I1:recomendada,I2:recomendada,I3:rejeitada" "ordena, e maioria contra rejeita"
eq "$(q 'd.dissent.id+" "+d.dissent.seat+" "+d.dissent.objection' r/resultado.json)" "I2 negocio objeção de negocio a I2" "expõe a maior discordância e quem a fez"
eq "$(v RECOMMENDED)|$(v REJECTED)|$(v DISSENT)" "2|1|I2" "resumo"
eq "$(q 'd.ranking[0].sources.join()' r/resultado.json)" "usuario" "a autoria volta no resultado"
grep -q 'objeção de cetico a I1' r/resultado.html && grep -q '<!doctype html>' r/resultado.html && pass "gera o HTML com as objeções" || bad "HTML"
[[ -s r/resultado.md ]] && pass "e o resumo em texto" || bad "md"
grep -qE 'src=|https?://' r/resultado.html && bad "HTML depende de recurso externo" || pass "HTML autocontido"
ideas 'd.ideas[0].title="<script>alert(1)</script>"'; run tally --ideas ideas.json --ballots b --out r2; grep -q '<script>' r2/resultado.html && bad "HTML sem escape" || pass "texto das ideias é escapado"
vote engenharia I1:4:2:4:apoia I2:3:1:4:ressalva; run tally --ideas ideas.json --ballots b --out r3; eq "$rc" 3 "voto faltando não é apurado"; grep -q 'engenharia.*I3' err && pass "dizendo qual" || bad "sem dizer qual: $(cat err)"
vote engenharia I1:9:2:4:apoia I2:3:1:4:ressalva I3:2:5:2:contra; run tally --ideas ideas.json --ballots b --out r3; eq "$rc" 3 "nota fora de 1 a 5 é recusada"
vote engenharia I1:4:2:4:talvez I2:3:1:4:ressalva I3:2:5:2:contra; run tally --ideas ideas.json --ballots b --out r3; eq "$rc" 3 "posição desconhecida é recusada"
rm b/voto-engenharia.json; run tally --ideas ideas.json --ballots b --out r3; eq "$rc" 3 "cadeira que não votou é recusada"; [[ ! -e r3/resultado.json ]] && pass "sem resultado pela metade" || bad "gravou resultado"
run tally --ideas ideas.json --ballots b --out r4 --absent engenharia; eq "$rc|$(q 'd.absent.join()' r4/resultado.json)" "0|engenharia" "ausência declarada é aceita e registrada"
run tally --ideas ideas.json --ballots b --out r5 --absent engenharia,cetico; eq "$rc" 3 "mas só uma"

# --- lapidar: the owner's original competes with the improved versions ---
ideas 'd.mode="lapidar"'; run ballot --ideas ideas.json --code code --out l; eq "$rc" 3 "lapidar exige a ideia original na disputa"
ideas 'd.mode="lapidar";d.ideas[0].original=true;d.questions=[{question:"Para quem?",options:["a","b"],recommended:"a",why:"x",blocking:true}]'
vote engenharia I1:4:2:4:apoia I2:3:1:4:ressalva I3:2:5:2:contra
run ballot --ideas ideas.json --code code --out b; eq "$(q 'd.ideas.some(i=>"original" in i)' b/cedula-cetico.json)" "false" "a cédula não diz qual é a do dono"
run tally --ideas ideas.json --ballots b --out l; eq "$(v QUESTIONS)" 1 "conta as perguntas bloqueantes"; eq "$(q 'd.ranking.find(i=>i.original).id' l/resultado.json)" I1 "o resultado diz"

# --- registry: what was already proposed ---
run tally --ideas ideas.json --ballots b --out r
run record --known k/c.json --result r/resultado.json --ref "card 9"; eq "$rc" 0 "registra o que foi proposto"
eq "$(q 'Object.values(d).map(i=>i.state+" "+i.ref).join()' k/c.json)" "proposta card 9,proposta card 9,rejeitada card 9" "com a situação e onde"
run known --known k/c.json; grep -q 'proposta.*Ideia I1' <<<"$o" && pass "lista para o conselho não repetir" || bad "known: $o"
run mark --known k/c.json "ideia i1" aceita; eq "$rc" 0 "o dono decide"; run known --known k/c.json; grep -q 'aceita.*Ideia I1' <<<"$o" && pass "e a decisão fica" || bad "mark"
run record --known k/c.json --result r/resultado.json --ref "card 10"; run known --known k/c.json; grep -q 'aceita.*Ideia I1' <<<"$o" && pass "nova rodada não apaga a decisão do dono" || bad "perdeu a decisão"
run mark --known k/c.json "não existe" aceita; eq "$rc" 1 "ideia desconhecida sai 1"; run mark --known k/c.json "ideia i1" talvez; eq "$rc" 2 "situação inválida sai 2"
run known --known nada.json; eq "$rc|$o" "0|" "sem registro, lista vazia"
run; eq "$rc" 2 "sem comando é erro de uso"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
