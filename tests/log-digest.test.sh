#!/usr/bin/env bash
# log-digest.test.sh — errors filtered, masked and grouped before any model
# reads a log.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/log-digest.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "log-digest.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
run() { o="$(node "$S" "$@" 2>err)"; rc=$?; }
v() { sed -n "s/^$1=//p" <<<"$o"; }
q() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[2]));console.log(eval(process.argv[1]))' "$1" "${2:-o/digest.json}"; }

# --- plain text, the Winston + CloudWatch format ---
cat >app.log <<'L'
2026-12-10T10:00:00.000Z [info] : server started on port 3000
2026-12-10T10:00:01.000Z [error] : Scheduled process failed
Additional Info: {"process":"sync","id":4812,"attempts":3,"error":"ETIMEDOUT 10.0.3.17:3306"}
2026-12-10T10:05:00.000Z [error] : Scheduled process failed
Additional Info: {"process":"sync","id":4813,"attempts":3,"error":"ETIMEDOUT 10.0.3.18:3306"}
2026-12-10T10:06:00.000Z [error] : TypeError: Cannot read properties of undefined (reading 'name')
    at buildInvite (/app/dist/services/invite.js:42:17)
    at /app/node_modules/express/lib/router/layer.js:95:5
2026-12-10T10:07:00.000Z [warn] : slow query 1200ms
2026-12-10T10:08:00.000Z [error] : login failed for maria.silva@example.com token=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.abcDEF123_-xyz password=hunter2 cpf 123.456.789-09 key AKIAIOSFODNN7EXAMPLE
2026-12-10T10:09:00.000Z [info] : no error here, just the word
L
run --from app.log --out o; eq "$rc" 0 "lê um arquivo de texto"
eq "$(v EVENTS)|$(v ERRORS)|$(v GROUPS)" "7|4|3" "conta eventos, erros e grupos"
eq "$(q 'd.groups[0].count+" "+d.groups[0].title')" "2 Scheduled process failed" "mesmo erro com ids diferentes é um grupo, o mais frequente primeiro"
eq "$(q 'd.groups[0].first+" "+d.groups[0].last')" "2026-12-10T10:00:01.000Z 2026-12-10T10:05:00.000Z" "primeira e última ocorrência"
eq "$(q 'd.groups[0].samples.length')" 2 "guarda amostras distintas"
eq "$(q 'd.groups.find(g=>g.title.includes("TypeError")).frames.join()')" "/app/dist/services/invite.js:42" "pilha: só o código do projeto"
all="$(cat o/digest.json)"
for secret in maria.silva eyJhbGci hunter2 123.456.789-09 AKIAIOSFODNN7EXAMPLE 10.0.3.17; do grep -qF -- "$secret" <<<"$all" && bad "vazou: $secret" || pass "mascarado: $secret"; done
grep -q '<email>' <<<"$all" && pass "a máscara diz o que havia" || bad "sem marcador de máscara"
grep -q 'server started\|slow query\|just the word' <<<"$all" && bad "linha sem erro entrou" || pass "o que não é erro fica de fora"
[[ -s o/digest.md ]] && grep -q 'Scheduled process failed' o/digest.md && pass "gera o resumo legível" || bad "digest.md"

# --- the same signature again, and the registry of known errors ---
sig="$(q 'd.groups[0].signature')"; run --from app.log --out o2; eq "$(q 'd.groups[0].signature' o2/digest.json)" "$sig" "a assinatura é estável"
eq "$(v NEW)|$(v KNOWN)" "3|0" "sem registro, tudo é novo"
run record --known k.json "$sig" reportado "card 77"; eq "$rc" 0 "registra um erro conhecido"
run --from app.log --out o3 --known k.json; eq "$(v NEW)|$(v KNOWN)" "2|1" "erro registrado não volta como novo"
eq "$(q 'd.groups.find(g=>g.status=="known").ref' o3/digest.json)" "card 77" "e traz onde foi tratado"
sed 's/2026-12-10/2099-01-01/' app.log >depois.log
run record --known k.json "$sig" resolvido; run --from depois.log --out o4 --known k.json; eq "$(v REGRESSED)" 1 "erro resolvido que reaparece é regressão"
run record --known k.json "$sig" ignorado; run --from app.log --out o5 --known k.json; eq "$(v NEW)|$(v KNOWN)|$(v REGRESSED)" "2|1|0" "ignorado fica quieto"
run record --known k.json "$sig" inventado; eq "$rc" 2 "estado desconhecido é recusado"
run record --known k.json "nao-e-assinatura" reportado; eq "$rc" 2 "assinatura inválida é recusada"
for k in 1 2 3 4 5 6; do node "$S" record --known par.json "$(printf '%010x' "$k")" reportado "card $k" & done; wait
eq "$(q 'Object.keys(d).length' par.json)" 6 "registros simultâneos não se perdem"

# --- CloudWatch JSON and JSON lines ---
cat >cw.json <<'J'
{"events":[
 {"logStreamName":"i-0abc","timestamp":1796896800000,"message":"[error] : Failed to record audit event\nAdditional Info: {\"user\":913}"},
 {"logStreamName":"i-0def","timestamp":1796896860000,"message":"[error] : Failed to record audit event\nAdditional Info: {\"user\":2}"},
 {"logStreamName":"i-0abc","timestamp":1796896870000,"message":"[info] : ok"}],
 "nextToken":"mais"}
J
run --from cw.json --out c; eq "$(v EVENTS)|$(v GROUPS)|$(v TRUNCATED)" "3|1|yes" "lê a saída do CloudWatch e avisa quando há mais"
eq "$(q 'd.groups[0].count+" "+d.groups[0].streams.sort().join()' c/digest.json)" "2 i-0abc,i-0def" "junta as instâncias"
printf '%s\n' '{"level":"error","time":"2026-12-10T10:00:00Z","msg":"db down"}' '{"level":"info","msg":"contains error word"}' '{"level":50,"message":"boom"}' >j.log
run --from j.log --out j; eq "$(v EVENTS)|$(v ERRORS)" "3|2" "JSON por linha: quem manda é o nível"
run --from app.log --from j.log --out m; eq "$(v EVENTS)" 10 "aceita mais de um arquivo"

# --- errors that must not be missed ---
one() { printf '%s\n' "$@" >u.log; run --from u.log --out u; }
one 'TypeError: Cannot read properties of null' 'java.lang.NullPointerException: x' 'SEVERE: servlet threw IllegalStateException' 'ValueError: bad' 'UnhandledPromiseRejectionWarning: SequelizeConnectionError'
eq "$(v ERRORS)" 5 "erro com nome composto (TypeError, ...Exception) é erro"
one '2026-12-10T10:00:00Z [info] : request ok' 'TypeError: boom' '    at handler (/app/src/index.js:10:10)'
eq "$(v ERRORS)|$(q 'd.groups[0].frames[0]' u/digest.json)" "1|/app/src/index.js:10" "queda sem data depois de uma linha de info não se perde"
one '2026-12-10T10:00:00Z [error] : job failed' 'TypeError: boom' '    at run (/app/src/job.js:3:1)'; eq "$(v ERRORS)|$(v GROUPS)" "1|1" "pilha de um erro já registrado continua sendo um evento só"
cat >cwj.json <<'J'
{"events":[{"timestamp":1796896800000,"message":"{\"level\":50,\"time\":1796896800000,\"msg\":\"db connection refused\"}"},
 {"timestamp":1796896800000,"message":"{\"level\":30,\"msg\":\"no error found, all good\"}"}]}
J
run --from cwj.json --out u; eq "$(v ERRORS)|$(q 'd.groups[0].title' u/digest.json)" "1|db connection refused" "CloudWatch com JSON dentro: quem manda é o nível"
one '2026-12-10 10:00:00.123  INFO 1 --- [main] c.a.Health : health ok, last error cleared' '2026-12-10 10:00:01,000 - app - INFO - retrying after error' '2026-12-10 10:00:02.000  WARN 1 --- [main] c.a.X : Exception ignored' '2026-12-10 10:00:03.000 ERROR 1 --- [main] c.a.X : real failure'
eq "$(v ERRORS)" 1 "nível sem dois-pontos (Spring, logging do Python) é respeitado"

# --- one group per error ---
one '2026-12-10T10:00:00Z [error] : Scheduled process failed' 'Additional Info: {"error":"ETIMEDOUT"}' '2026-12-10T10:01:00Z [error] : Scheduled process failed' "Additional Info: {\"error\":\"TypeError: Cannot read properties of undefined (reading 'amount')\"}"
eq "$(v GROUPS)" 2 "mesmo título com causas diferentes são dois erros"
cat >py.log <<'L'
ERROR Exception on /api/orders [POST]
Traceback (most recent call last):
  File "/app/middleware.py", line 10, in call
  File "/app/views.py", line 88, in create
ValueError: bad amount
ERROR Exception on /api/orders [POST]
Traceback (most recent call last):
  File "/app/middleware.py", line 10, in call
  File "/app/views.py", line 140, in create
OperationalError: db gone
L
run --from py.log --out u; eq "$(v GROUPS)|$(q 'd.groups.map(g=>g.frames[0]).sort().join()' u/digest.json)" "2|/app/views.py:140,/app/views.py:88" "Python: o quadro que conta é o último"
one '[error] : payment failed for order a1b2c3' '[error] : payment failed for order f9e8d7' '[error] : x' '    at f (/app/static/main.3f2a1b9c.js:1:1)' '[error] : x' '    at f (/app/static/main.77aa00bb.js:1:1)'
eq "$(v GROUPS)" 2 "identificador e hash de arquivo não multiplicam o erro"

# --- personal data and secrets that must not pass ---
cat >pii.log <<'L'
[error] : auth failed access_token=tokA1 refresh_token=tokB2 client_secret=secC3 DB_PASSWORD=dbD4 userPassword=upE5
[error] : bad body
Additional Info: {"body":"{\"password\":\"hunter2pass\",\"senha\":\"minhasenha1\"}","user":{"nome":"Carlos Eduardo Lima","endereco":"Rua das Flores 12"},"error":"ValidationError"}
[error] : upstream 500 Cookie: sessionid=ckA; csrftoken=ckB; connect.sid=ckC
[error] : upstream 401 Authorization: Token abc123shorttoken
[error] : cannot connect redis://:redisPASS1@localhost postgres://app:pgPASS22@db:5432/x mongodb://admin:S3nh4!Forte@m:27017
[error] : GET /cb?email=joao.pereira%40gmail.com&nome=Joao+Pereira&code=847261 failed
[error] : sms failed to +55 11 91234-5678 and 11 98765-4321, cpf 123456789-09, rg 12.345.678-9, card 4111 1111 1111 1111
[error] : query failed: INSERT INTO users (name) VALUES ('Ana Paula Ferreira') parameters: ["Maria Souza"]
[error] : "pwd":"a\"b-leak-tail" then password=minha senha secreta
[error] : key 0123456789abcdef0123456789abcdef rejected
L
run --from pii.log --out p; all="$(cat p/digest.json p/digest.md)"
for secret in tokA1 tokB2 secC3 dbD4 upE5 hunter2pass minhasenha1 'Carlos Eduardo' 'Rua das Flores' ckA ckB ckC abc123shorttoken redisPASS1 pgPASS22 'S3nh4' joao.pereira 'Joao+Pereira' 847261 91234 98765 123456789-09 12.345.678-9 '4111 1111' 'Ana Paula' 'Maria Souza' leak-tail 'senha secreta' 0123456789abcdef; do grep -qF -- "$secret" <<<"$all" && bad "vazou: $secret" || pass "mascarado: $secret"; done
grep -q 'ValidationError' <<<"$all" && grep -q 'INSERT INTO users' <<<"$all" && pass "o que serve ao diagnóstico fica" || bad "mascarou demais"

one '[error] : TokenExpiredError: jwt expired'; eq "$(q 'd.groups[0].title' u/digest.json)" "TokenExpiredError: jwt expired" "nome de erro com 'Token' não é segredo"

# --- registry: robust ---
run record --known novo/dir/k.json "$sig" reportado "card 1"; eq "$rc" 0 "cria a pasta do registro"
run record --known k.json "$sig" resolvido; run --from app.log --out o6 --known k.json; eq "$(v REGRESSED)|$(v KNOWN)" "0|1" "ocorrência anterior à correção não é regressão"
echo '{quebrado' >ruim.json; run --from app.log --out o7 --known ruim.json; eq "$rc" 1 "registro corrompido sai 1"; grep -q 'ruim.json' err && ! grep -q '    at ' err && pass "com mensagem clara" || bad "mensagem do registro corrompido"
echo null >nulo.json; run --from app.log --out o7 --known nulo.json; eq "$rc" 1 "registro que não é objeto sai 1"
: >preso.json.lock; run record --known preso.json "$sig" reportado; eq "$rc" 0 "trava esquecida por uma execução morta não impede o registro"
run --from cw.json --out c --known k.json; eq "$(v INCOMPLETE)" yes "leitura cortada é dita à parte"
run --from app.log --out o8 --max-groups 1; eq "$(v INCOMPLETE)|$(v TRUNCATED)" "no|yes" "lista cortada não é leitura cortada"

# --- limits ---
for i in $(seq 40); do echo "2026-12-10T10:00:00Z [error] : falha tipo$( printf ' k%.0s' $(seq "$i") )"; done >muitos.log
run --from muitos.log --out l --max-groups 5; eq "$(v GROUPS)|$(v TRUNCATED)|$(q 'd.groups.length' l/digest.json)" "40|yes|5" "limita os grupos entregues e avisa"
node -e 'console.log("2026-12-10T10:00:00Z [error] : "+"y".repeat(20000))' >longo.log; run --from longo.log --out g; (( $(wc -c <g/digest.json) < 9000 )) && pass "amostra gigante é cortada" || bad "amostra sem limite"
: >vazio.log; run --from vazio.log --out e; eq "$rc|$(v ERRORS)" "0|0" "log vazio não é erro"

# --- reading AWS: read-only, bounded ---
run --group /aws/app --profile p1 --region sa-east-1 --since 2026-12-10T00:00:00Z --until 2026-12-10T06:00:00Z --out a --dry-run
eq "$rc" 0 "monta a leitura da AWS"
eq "$(sed -n 1p <<<"$o")" "aws logs filter-log-events" "só o comando de leitura"
for t in '--log-group-name /aws/app' '--profile p1' '--region sa-east-1' '--start-time 1796860800000' '--end-time 1796882400000' '--max-items 10000' '--filter-pattern'; do grep -qF -- "$t" <<<"$o" && pass "passa $t" || bad "sem $t em: $o"; done
run --group /aws/app --since 90m --out a --dry-run; s="$(sed -n 's/.*--start-time \([0-9]*\).*/\1/p' <<<"$o")"; e="$(sed -n 's/.*--end-time \([0-9]*\).*/\1/p' <<<"$o")"; eq "$((e - s))" 5400000 "janela relativa"
eq "$(sed -n 's/.*--log-group-name \([^ ]*\).*/\1/p' <<<"$o")" "/aws/app" "o nome do grupo chega inteiro, mesmo no Git Bash"
run --group 'C:/outra/pasta/aws/app' --out a --dry-run; eq "$rc" 2 "caminho de arquivo não é grupo"
run --group /aws/app --profile -x --out a --dry-run; eq "$rc" 2 "perfil que parece opção é recusado"
run --group /aws/app --pattern '--endpoint-url=http://x' --out a --dry-run; grep -qF -- '--filter-pattern=--endpoint-url' <<<"$o" && pass "filtro nunca vira outra opção" || bad "filtro solto: $o"
run --group /aws/app --since ontem --out a --dry-run; eq "$rc" 2 "janela inválida é recusada"
run --group '/aws/app; rm -rf x' --out a --dry-run; eq "$rc" 2 "nome de grupo estranho é recusado"
run --out a; eq "$rc" 2 "sem origem é erro de uso"
run --from nao-existe.log --out a; eq "$rc" 1 "arquivo ausente sai 1"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
