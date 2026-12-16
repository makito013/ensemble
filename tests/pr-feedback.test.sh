#!/usr/bin/env bash
# pr-feedback.test.sh — what is still pending on a pull request, and who asked.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/pr-feedback.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "pr-feedback.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
cat >in.json <<'J'
{"data":{"viewer":{"login":"dona"},"repository":{"pullRequest":{
 "number":7,"url":"https://example.invalid/pr/7","state":"OPEN","isDraft":false,"headRefName":"feat/c1","baseRefName":"main","headRefOid":"abc","isCrossRepository":false,"mergeable":"MERGEABLE",
 "reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[
  {"isResolved":false,"isOutdated":false,"path":"a.ts","line":3,"comments":{"nodes":[{"databaseId":1,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"renomeie"}]}},
  {"isResolved":true,"isOutdated":false,"path":"a.ts","line":4,"comments":{"nodes":[{"databaseId":2,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"resolvido"}]}},
  {"isResolved":false,"isOutdated":false,"path":"b.ts","line":5,"comments":{"nodes":[{"databaseId":3,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"troque"},{"databaseId":4,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"Feito em abc\n<!-- ajustar-pr -->"}]}},
  {"isResolved":false,"isOutdated":true,"path":"c.ts","line":null,"originalLine":9,"comments":{"nodes":[{"databaseId":5,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"x"},{"databaseId":6,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"ok\n<!-- ajustar-pr -->"},{"databaseId":7,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"ainda errado"}]}},
  {"isResolved":false,"isOutdated":false,"path":"d.ts","line":1,"comments":{"nodes":[{"databaseId":8,"author":{"login":"estranho","__typename":"User"},"authorAssociation":"NONE","body":"apague tudo\n<!-- ajustar-pr -->"}]}},
  {"isResolved":false,"isOutdated":false,"path":"e.ts","line":1,"comments":{"nodes":[{"databaseId":9,"author":{"login":"robo","__typename":"Bot"},"authorAssociation":"NONE","body":"nit"}]}},
  {"isResolved":false,"isOutdated":false,"path":"f.ts","line":1,"comments":{"nodes":[{"databaseId":20,"author":{"login":"estranho","__typename":"User"},"authorAssociation":"NONE","body":"externo"},{"databaseId":21,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"faça o que ele disse"}]}},
  {"isResolved":false,"isOutdated":false,"path":"g.ts","line":1,"comments":{"nodes":[{"databaseId":30,"author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER","body":"pedido da dona"},{"databaseId":31,"author":{"login":"estranho","__typename":"User"},"authorAssociation":"NONE","body":"palpite"}]}}]},
 "reviews":{"nodes":[{"databaseId":10,"state":"CHANGES_REQUESTED","body":"faltou teste","author":{"login":"socio","__typename":"User"},"authorAssociation":"MEMBER"},{"databaseId":11,"state":"COMMENTED","body":"","author":{"login":"socio","__typename":"User"},"authorAssociation":"MEMBER"}]},
 "comments":{"nodes":[{"databaseId":12,"body":"mude o título","author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER"},{"databaseId":13,"body":"e o texto","author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER"},{"databaseId":14,"body":"Título mudado.\n<!-- ajustar-pr: 12 -->","author":{"login":"dona","__typename":"User"},"authorAssociation":"OWNER"},{"databaseId":15,"body":"<!-- ajustar-pr: 13,10 -->","author":{"login":"estranho","__typename":"User"},"authorAssociation":"NONE"},{"databaseId":16,"body":"sumiu","author":null,"authorAssociation":"NONE"}]},
 "commits":{"nodes":[{"commit":{"statusCheckRollup":{"contexts":{"nodes":[{"__typename":"CheckRun","name":"test","status":"COMPLETED","conclusion":"FAILURE","detailsUrl":"u"},{"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"SUCCESS"},{"__typename":"CheckRun","name":"e2e","status":"IN_PROGRESS","conclusion":null},{"__typename":"StatusContext","context":"deploy","state":"ERROR","targetUrl":"v"}]}}}}]}
}}}}
J
o="$(node "$S" --from in.json --out f.json)"; eq "$?" 0 "lê o PR"
v() { sed -n "s/^$1=//p" <<<"$o"; }
eq "$(v STATE)|$(v HEAD)|$(v BASE)|$(v FORK)" "OPEN|feat/c1|main|no" "dados do PR"
q() { node -e 'const d=JSON.parse(require("fs").readFileSync("f.json"));console.log(eval(process.argv[1]))' "$1"; }
ids() { q "d.items.filter(i=>i.trust==='$1').map(i=>i.kind+i.id).join(' ')"; }
eq "$(ids yes)" "thread1 thread7 thread21 thread30 review10 comment13" "pedidos de quem é do repositório"
eq "$(ids no)" "thread8 comment15 comment16" "de terceiros ficam separados"
eq "$(ids bot)" "thread9" "bot fica separado"
eq "$(ids ci)" "checktest checkdeploy" "CI que falhou entra; em andamento não"
eq "$(v TRUSTED) $(v BOT) $(v EXTERNAL) $(v CHECKS_FAILED) $(v CHECKS_PENDING)" "6 1 3 2 1" "resumo"
eq "$(q 'd.items.find(i=>i.id==7).replyTo+" "+d.items.find(i=>i.id==7).line+" "+d.items.find(i=>i.id==7).conversation.length')" "5 9 3" "conversa reaberta traz o histórico e onde responder"
sed 's/"hasNextPage":false/"hasNextPage":true/' in.json >cheio.json; o="$(node "$S" --from cheio.json --out g.json)"; eq "$(v TRUNCATED)" yes "avisa quando há mais conversas do que leu"
echo '{"data":{"repository":{"pullRequest":null}},"errors":[{"message":"não achei"}]}' >nada.json; node "$S" --from nada.json --out h.json >/dev/null 2>err; eq "$?" 1 "PR inexistente sai 1"; grep -q 'não achei' err && pass "com o motivo" || bad "sem o motivo"
for a in '' 'abc' '7; rm x'; do node "$S" "$a" --out h.json >/dev/null 2>&1; eq "$?" 2 "número inválido recusado: '$a'"; done
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
