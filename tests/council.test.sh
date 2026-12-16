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
# vote <folder> <seat> <id:value:effort:confidence:stance>... — translated to the labels of that ballot
vote() { node -e '
const fs=require("fs"),[dir,seat,...vs]=process.argv.slice(1),d=`${dir}/votos/${seat}`;
const labels=JSON.parse(fs.readFileSync(`${dir}/ideias.json`)).ballot.order[seat],c=JSON.parse(fs.readFileSync(`${d}/cedula.json`));
fs.writeFileSync(`${d}/voto.json`,JSON.stringify({ballot:c.ballot,seat,votes:vs.map(x=>{const[id,value,effort,confidence,stance]=x.split(":");return{id:"V"+(labels.indexOf(id)+1),value:+value,effort:+effort,confidence:+confidence,stance,objection:`objeção de ${seat} a ${id}`}})}))' "$@"; }
# edit <file> <js that changes d>
edit() { node -e 'const fs=require("fs"),d=JSON.parse(fs.readFileSync(process.argv[1]));eval(process.argv[2]);fs.writeFileSync(process.argv[1],JSON.stringify(d))' "$@"; }
ballot() { run ballot --ideas ideas.json --code code --data dados.txt --out "$1"; }
tally() { run tally --ideas "$1/ideias.json" --ballots "$1/votos" --out "$@"; }
# what one seat sees, with the original ids back
seen() { node -e 'const fs=require("fs"),[dir,seat,js]=process.argv.slice(1);const o=JSON.parse(fs.readFileSync(`${dir}/ideias.json`)).ballot.order[seat];const ideas=JSON.parse(fs.readFileSync(`${dir}/votos/${seat}/cedula.json`)).ideas;const at=id=>ideas[o.indexOf(id)];console.log(eval(js))' "$@"; }
printf '# Contexto\n\nO **convite** por e-mail expira em\n24 horas.\n' >dados.txt
default_votes() {
  vote "$1" usuario I1:5:2:4:apoia I2:5:1:4:apoia I3:3:3:3:ressalva
  vote "$1" negocio I1:5:2:4:apoia I2:1:1:4:contra I3:2:4:2:contra
  vote "$1" engenharia I1:4:2:4:apoia I2:3:1:4:ressalva I3:2:5:2:contra
  vote "$1" cetico I1:4:3:3:ressalva I2:2:2:3:ressalva I3:1:5:2:ressalva
}

# --- ballots: nobody knows whose idea it is, and the order is not the same ---
ideas; ballot b; eq "$rc" 0 "monta as cédulas"
eq "$(ls b/votos/*/cedula.json | wc -l | tr -d ' ')" 4 "uma por cadeira, cada uma na sua pasta"
grep -qE 'sources|"I[0-9]' b/votos/*/cedula.json && bad "a cédula revela a autoria ou o id do Mediador" || pass "a cédula não revela a autoria nem o id do Mediador"
eq "$(q 'd.ideas.map(i=>i.id).join()' b/votos/usuario/cedula.json)" "V1,V2,V3" "com todas as ideias"
eq "$(q 'd.ballot.order.usuario.slice().sort().join()' b/ideias.json)" "I1,I2,I3" "e o rótulo volta para a ideia certa"
[[ "$(q 'd.ballot.order.usuario[0]' b/ideias.json)" != "$(q 'd.ballot.order.negocio[0]' b/ideias.json)" ]] && pass "a ordem muda entre as cadeiras" || bad "mesma ordem para todos"
firsts=""; for i in 1 2 3 4 5 6 7 8; do ideas "d.ideas[2].title=\"T$i\""; ballot o; firsts+="$(q 'd.ballot.order.usuario[0]' o/ideias.json) "; done
grep -q 'I[23]' <<<"$firsts" && pass "a I1 não é sempre a primeira de uma cadeira" || bad "posição previsível: $firsts"
refused() { ideas "$1"; ballot b2; eq "$rc" 3 "$2"; if [[ -n "${3:-}" ]]; then grep -q "$3" err && pass "  dizendo o quê" || bad "  sem dizer o quê: $(cat err)"; fi; }
refused 'delete d.ideas[1].proposal' "ideia incompleta é recusada" 'I2.*proposal'
refused 'd.ideas[2].id="I1"' "id repetido é recusado"
refused 'd.ideas=[]' "lista vazia é recusada"
refused 'for(let i=4;i<=9;i++)d.ideas.push(idea("I"+i))' "mais de 8 ideias é recusado"
refused 'd.ideas[0].title="Exportação CSV";d.ideas[1].title="exportacao  csv"' "título repetido é recusado" 'I2.*title'
refused 'd.questions=[{question:"q",options:["a"],recommended:"a",blocking:"false"}]' "blocking que não é booleano é recusado" 'blocking'
refused 'd.questions=[1,2,3,4].map(n=>({question:"q"+n,options:["a"],recommended:"a"}))' "mais de 3 perguntas é recusado" 'questions'
echo '{' >ruim.json; run ballot --ideas ruim.json --code code --data dados.txt --out b2; eq "$rc" 3 "JSON quebrado é recusado"; grep -q '    at ' err && bad "despejou a pilha" || pass "com mensagem clara"
ideas; { printf '\357\273\277```json\n'; cat ideas.json; printf '\n```\n'; } >x && mv x ideas.json; ballot b2; eq "$rc" 0 "BOM e cerca de código em volta do JSON são tolerados"

# --- evidence is checked, not believed ---
# ev <evidence> <expected after the check, empty when dropped> <label>
ev() { E="$1" ideas 'd.ideas[0].evidence=[process.env.E]'; ballot e; eq "$(q 'd.ideas[0].evidence.join()+"|"+d.ideas[0].grounded' e/ideias.json)" "$2|$([[ -n "$2" ]] && echo true || echo false)" "evidência: $3"; }
mkdir -p "code/src/dir"
ev 'src/app.ts:2' 'src/app.ts:2' "arquivo e linha"; ev 'src/app.ts' 'src/app.ts' "só o arquivo"
ev '`src/app.ts:2`' 'src/app.ts:2' "entre crases"; ev 'src/app.ts:2:5' 'src/app.ts:2' "com coluna"
ev 'src/app.ts#L2-L3' 'src/app.ts:2-3' "no formato do GitHub"; ev 'src/app.ts (linha 2)' 'src/app.ts:2' "com a linha por extenso"
ev 'src\app.ts:2' 'src/app.ts:2' "com barra do Windows"; ev 'src/app.ts:2 — valida o convite' 'src/app.ts:2' "com comentário"
ev "$(node -p 'require("fs").realpathSync("code/src/app.ts")'):2" 'src/app.ts:2' "caminho absoluto vira relativo à cópia"
ev 'src/nao.ts:1' '' "arquivo que não existe cai"; ev 'src/app.ts:99' '' "linha que não existe cai"; ev 'src/app.ts:2-99' '' "fim do intervalo também é conferido"
ev '../fora.ts:1' '' "fora da cópia cai"; ev 'src/dir' '' "pasta não é evidência"
ev 'CONTEXTO: "o convite por e-mail expira em 24 horas"' 'CONTEXTO: "o convite por e-mail expira em 24 horas"' "trecho real do contexto vale"
ev 'contexto: convite por e-mail expira' 'contexto: convite por e-mail expira' "com prefixo em minúsculas e sem aspas"
ev 'CONTEXTO: usuários reclamam muito' '' "trecho inventado cai"; ev 'CONTEXTO: o' '' "trecho curto demais cai"
eq "$(v UNGROUNDED)" 1 "sem evidência é contada"; eq "$(seen e usuario 'at("I1").grounded')" false "e quem vota vê"

# --- tally ---
ideas; ballot b; default_votes b; tally b; eq "$rc" 0 "apura"
eq "$(q 'd.ranking.map(i=>i.id+":"+i.outcome).join()' b/resultado.json)" "I1:recomendada,I2:recomendada,I3:rejeitada" "ordena, e metade contra rejeita"
eq "$(q 'd.dissent.id+" "+d.dissent.seat+" "+d.dissent.objection' b/resultado.json)" "I2 negocio objeção de negocio a I2" "expõe a maior discordância e quem a fez"
eq "$(v RECOMMENDED)|$(v REJECTED)|$(v DISSENT)|$(v TOP)|$(v TIE)" "2|1|I2|I1|none" "resumo"
eq "$(q 'd.ranking[0].sources.join()' b/resultado.json)" "usuario" "a autoria volta no resultado"
grep -q 'objeção de cetico a I1' b/resultado.html && grep -q '<!doctype html>' b/resultado.html && pass "gera o HTML com as objeções" || bad "HTML"
[[ -s b/resultado.md ]] && pass "e o resumo em texto" || bad "md"
grep -qE 'src=|https?://' b/resultado.html && bad "HTML depende de recurso externo" || pass "HTML autocontido"
# Only the confidence differs: the more certain one wins.
ideas; ballot c; for s in usuario negocio engenharia cetico; do vote c $s I1:4:2:2:apoia I2:4:2:5:apoia I3:4:2:3:apoia; done; tally c; eq "$(q 'd.ranking.map(i=>i.id).join()' c/resultado.json)" "I2,I3,I1" "confiança pesa na ordem"
# Same score: the less divided one comes first, and the tie is told.
vote c usuario I1:5:2:3:apoia I2:4:2:3:apoia I3:1:2:3:apoia; vote c negocio I1:3:2:3:apoia I2:4:2:3:apoia I3:1:2:3:apoia
for s in engenharia cetico; do vote c $s I1:4:2:3:apoia I2:4:2:3:apoia I3:1:2:3:apoia; done
tally c; eq "$(v TOP)|$(v TIE)" "I2|I2,I1" "empate: a menos dividida vem antes, e o empate é dito"; grep -qi 'empat' c/resultado.html && grep -qi 'empat' c/resultado.md && pass "no relatório também" || bad "relatório sem o empate"
ideas 'd.ideas[0].title="<script>alert(1)</script>"'; ballot x; default_votes x; edit x/votos/cetico/voto.json 'd.votes[0].objection="<img onerror=1>"'; tally x; eq "$rc" 0 "apura texto com HTML"; grep -qE '<script>|<img' x/resultado.html && bad "HTML sem escape" || pass "texto das ideias e das objeções é escapado"

# --- votes that cannot be trusted ---
ideas; ballot b; default_votes b
wrong() { default_votes b; edit b/votos/engenharia/voto.json "$1"; rm -f b/resultado.json; tally b; eq "$rc" 3 "$2"; grep -q 'engenharia' err && pass "  dizendo de quem" || bad "  sem dizer de quem: $(cat err)"; }
wrong 'd.votes.pop()' "voto faltando não é apurado"; wrong 'd.votes[0].value=9' "nota fora de 1 a 5 é recusada"
wrong 'd.votes[0].stance="talvez"' "posição desconhecida é recusada"; wrong 'd.seat="cetico"' "voto de outra cadeira é recusado"
wrong 'd.votes.push(d.votes[0])' "voto repetido é recusado"; wrong 'd.votes.push({...d.votes[0],id:"V9"})' "voto em ideia que não existe é recusado"
wrong 'd.ballot="outra"' "voto de outra cédula é recusado"; wrong 'delete d.ballot' "voto sem cédula é recusado"
default_votes b; cp -r b/votos velhos; ideas 'd.ideas.forEach(i=>i.title="NOVA "+i.id)'; ballot b; tally b; eq "$rc" 3 "cédula nova descarta os votos da anterior"
for s in usuario negocio engenharia cetico; do cp velhos/$s/voto.json b/votos/$s/; done; tally b; eq "$rc" 3 "mesmo que o arquivo velho reapareça"
run tally --ideas ideas.json --ballots b/votos --out b; eq "$rc" 3 "a lista do Mediador, sem conferência, não é apurada"
ideas; ballot b; default_votes b; rm b/votos/engenharia/voto.json; tally b; eq "$rc" 3 "cadeira que não votou é recusada"; [[ ! -e b/resultado.json ]] && pass "sem resultado pela metade" || bad "gravou resultado"
tally b --absent engenharia; eq "$rc|$(q 'd.absent.join()' b/resultado.json)" "0|engenharia" "ausência declarada é aceita e registrada"
tally b --absent engenharia,cetico; eq "$rc" 3 "mas só uma"; tally b --absent engenharia --absent cetico; eq "$rc" 2 "opção repetida é erro de uso"
ballot b; [[ ! -e b/resultado.json ]] && pass "cédula nova descarta o resultado anterior" || bad "resultado velho ficou"

# --- lapidar: the owner's original competes with the improved versions ---
refused 'd.mode="lapidar"' "lapidar exige a ideia original na disputa"
L='d.mode="lapidar";d.ideas[0].original=true;d.ideas[1].changes="MUDANCA dois";d.ideas[2].changes="MUDANCA três";'
refused "$L delete d.ideas[2].changes" "versão melhorada diz o que mudou" 'I3.*changes'
ideas "$L"'d.questions=[{question:"Para quem?",options:["a","b"],recommended:"a",why:"x",blocking:true},{question:"Cor?",options:["a"],recommended:"a"}]'
ballot l; eq "$rc" 0 "lapidar monta as cédulas"; grep -qE 'original|MUDANCA' l/votos/*/cedula.json && bad "a cédula entrega qual é a do dono" || pass "a cédula não diz qual é a do dono"
default_votes l; tally l; eq "$(v QUESTIONS)" 1 "conta só as perguntas bloqueantes"; eq "$(q 'd.ranking.find(i=>i.original).id' l/resultado.json)" I1 "o resultado diz qual é a original"; grep -q 'MUDANCA dois' l/resultado.html && pass "e o que mudou nas outras" || bad "sem o que mudou"

# --- registry: what was already proposed ---
ideas; ballot r; default_votes r; tally r
run record --known k/c.json --result r/resultado.json --ref "card 9"; eq "$rc" 0 "registra o que foi proposto"
eq "$(q 'Object.values(d).map(i=>i.state+" "+i.ref).join()' k/c.json)" "proposta card 9,proposta card 9,rejeitada card 9" "com a situação e onde"
run known --known k/c.json; grep -q 'proposta.*Ideia I1' <<<"$o" && pass "lista para o conselho não repetir" || bad "known: $o"
run mark --known k/c.json "ideia i1" aceita; eq "$rc" 0 "o dono decide"; run known --known k/c.json; grep -q 'aceita.*Ideia I1' <<<"$o" && pass "e a decisão fica" || bad "mark"
run record --known k/c.json --result r/resultado.json --ref "card 10"; run known --known k/c.json; grep -q 'aceita.*Ideia I1' <<<"$o" && pass "nova rodada não apaga a decisão do dono" || bad "perdeu a decisão"
run mark --known k/c.json "não existe" aceita; eq "$rc" 1 "ideia desconhecida sai 1"; run mark --known k/c.json "ideia i1" talvez; eq "$rc" 2 "situação inválida sai 2"
run known --known nada.json; eq "$rc|$o" "0|" "sem registro, lista vazia"
run mark --known k/c.json "ideia i2" descartada; run record --known k/c.json --result r/resultado.json; run known --known k/c.json; grep -q 'descartada.*Ideia I2' <<<"$o" && pass "nem o descarte" || bad "perdeu o descarte"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do sed "s/Ideia I/P$i I/g" r/resultado.json >"r/p$i.json"; done
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do node "$S" record --known k/p.json --result "r/p$i.json" & done; wait
eq "$(q 'Object.keys(d).length' k/p.json)" 36 "registros simultâneos não se apagam"
echo lixo >k/x.json; run record --known k/x.json --result r/resultado.json; eq "$rc|$(cat k/x.json)" "1|lixo" "registro corrompido não é sobrescrito"
run; eq "$rc" 2 "sem comando é erro de uso"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
