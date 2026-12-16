#!/usr/bin/env bash
# verify.test.sh — verification decided by exit code, compared to a baseline.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/verify.sh"; V="$ROOT/agentes/scripts/verdict.sh"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
has() { if grep -qF -- "$2" <<<"$1"; then pass "$3"; else bad "$3 (sem '$2' em: $1)"; fi; }
[[ -f "$S" && -f "$V" ]] || { bad "verify.sh ou verdict.sh não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
D="$TMP/um projeto"; mkdir "$D"; echo ok >"$D/marca"; cd "$TMP"
run() { bash "$S" --dir "$D" "$@"; }

printf '# comentário\n\ncat marca\ntrue && echo "12 passed"\r\n' >ok.txt
o="$(run --out o1 ok.txt)"; eq "$?" 0 "tudo passou sai 0"; has "$o" "VERIFY=pass" "diz pass"; has "$o" "PASS 2 " "conta só comandos"
has "$(cat o1/verificacao.txt)" "12 passed" "relatório traz a saída"; has "$(cat o1/verificacao.txt)" 'exit 0' "e o código de saída"
printf 'cat marca\necho quebrou >&2; exit 3\ncat marca\n' >ruim.txt
o="$(run --out o2 ruim.txt)"; eq "$?" 1 "falha sai 1"; has "$o" "VERIFY=fail" "diz fail"; has "$o" "FAIL 2 " "diz qual falhou"; has "$o" "PASS 3 " "os seguintes rodam mesmo assim"
has "$(cat o2/verificacao.txt)" quebrou "erro padrão entra no relatório"
o="$(run --out o3 --baseline o2 ruim.txt)"; eq "$?" 4 "falha que já existia sai 4"; has "$o" "KNOWN_FAIL 2 " "e é identificada"
printf 'exit 1\necho quebrou >&2; exit 3\n' >pior.txt
o="$(run --out o4 --baseline o2 pior.txt)"; eq "$?" 1 "falha nova não se esconde atrás da antiga"; has "$o" "FAIL 1 " "a nova aparece"
: >vazio.txt; run --out o5 vazio.txt >/dev/null; eq "$?" 3 "sem comandos sai 3"
run --out o6 nao-existe.txt >/dev/null 2>&1; eq "$?" 2 "arquivo ausente sai 2"
printf 'cat; echo fim\n' >stdin.txt; o="$(echo isca | run --out o7 stdin.txt)"; eq "$?" 0 "comando que lê a entrada não trava"
printf 'sleep 30\n' >lento.txt
if command -v timeout >/dev/null 2>&1; then s=$SECONDS; o="$(VERIFY_TIMEOUT=1 run --out o8 lento.txt)"; eq "$?" 1 "estourar o tempo é falha"; (( SECONDS - s < 15 )) && pass "e não espera o fim" || bad "esperou"; has "$o" "tempo esgotado" "e diz o motivo"; fi
run --out o1 ruim.txt >/dev/null; [[ -f o1/verificacao.txt ]] && ! grep -q '12 passed' o1/verificacao.txt && pass "repetir na mesma pasta substitui" || bad "misturou execuções"

printf '(echo "3 failed"; exit 1) | tee /dev/null\n' >pipe.txt; run --out p1 pipe.txt >/dev/null; eq "$?" 1 "falha antes de um pipe é falha"
printf 'comando-que-nao-existe\n' >falta.txt; run --out p2 falta.txt >/dev/null; run --out p3 --baseline p2 falta.txt >/dev/null; eq "$?" 1 "comando inexistente nunca é falha conhecida"
printf 'printf "a\\bc"; exit 1\n' >barra.txt; run --out p4 barra.txt >/dev/null; run --out p5 --baseline p4 barra.txt >/dev/null; eq "$?" 4 "barra invertida não atrapalha a comparação"
mkdir p6; echo meu >p6/meu.log; echo velho >p6/7.log; run --out p6 ok.txt >/dev/null; [[ -f p6/meu.log && ! -e p6/7.log ]] && pass "só apaga os logs que ele mesmo cria" || bad "logs em --out"
printf 'echo um\ntouch "%s/comecou"; sleep 20\n' "$TMP" >meio.txt; run --out p7 meio.txt >/dev/null 2>&1 & pid=$!
for _ in $(seq 60); do [[ -f comecou ]] && break; sleep 0.2; done; has "$(cat p7/verificacao.txt)" "VERIFY=incomplete" "relatório de execução interrompida não parece verde"; kill $pid 2>/dev/null; wait $pid 2>/dev/null
has "$(cat o1/verificacao.txt)" "VERIFY=" "relatório completo traz o resultado"; grep -q incomplete p6/verificacao.txt && bad "completo marcado como incompleto" || pass "e só o interrompido fica incompleto"

# --- verdicts ---
v() { printf '%b' "$1" >r.md; bash "$V" r.md; }
eq "$(v '[QA] Relatório de Testes\n\n### Veredito\n✅ APROVADO\nJustificativa: x\n')" "VERDICT=APROVADO" "QA aprovado"
eq "$(v '[QA] R\n### Veredito\n**⚠️ APROVADO COM RESSALVAS**\n')" "VERDICT=RESSALVAS" "com ressalvas"
eq "$(v '[REVISOR] R\n### Veredito Final\n\n❌ REPROVADO\n\n1. x\n')" "VERDICT=REPROVADO" "revisor reprovado"
eq "$(v '[SEGURANÇA] R\n### Veredito\n[🟢 LIBERADO]\n')" "VERDICT=APROVADO" "segurança liberado"
eq "$(v '[SEGURANÇA] R\n### Veredito\n🟡 LIBERADO COM RECOMENDAÇÕES\n')" "VERDICT=RESSALVAS" "segurança com recomendações"
eq "$(v '[SEGURANÇA] R\n### Veredito\r\n🔴 BLOQUEADO\r\n')" "VERDICT=REPROVADO" "segurança bloqueado (CRLF)"
eq "$(v '[QA-NAVEGADOR] R\n### Veredito\n❔ NÃO TESTADO\n')" "VERDICT=NAO_TESTADO" "navegador não testado"
v '[QA] R\n### Veredito\n✅ APROVADO\n' >/dev/null; bash "$V" r.md >/dev/null; eq "$?" 0 "aprovado sai 0"
v '[QA] R\n### Veredito\n❌ REPROVADO\n' >/dev/null; bash "$V" r.md >/dev/null; eq "$?" 1 "reprovado sai 1"
eq "$(v '[QA] R\n### Veredito\n[✅ APROVADO / ⚠️ APROVADO COM RESSALVAS / ❌ REPROVADO]\n')" "VERDICT=INVALIDO" "modelo não preenchido é inválido"
eq "$(v '[QA] R\ntudo certo, ✅ APROVADO\n')" "VERDICT=INVALIDO" "sem a seção é inválido"
eq "$(v '[QA] R\n```\n### Veredito\n✅ APROVADO\n```\n### Veredito\n❌ REPROVADO\n')" "VERDICT=REPROVADO" "trecho citado em bloco de código não conta"
eq "$(v '[QA] R\n### Veredito\n✅ APROVADO\n### Veredito\n❌ REPROVADO\n')" "VERDICT=INVALIDO" "dois vereditos é inválido"
eq "$(v '[QA] R\n### Veredito\n✅ REPROVADO\n')" "VERDICT=INVALIDO" "emoji e palavra que se contradizem"
eq "$(v '[QA] R\n### Veredito\nAinda não dá para marcar ✅\n')" "VERDICT=INVALIDO" "emoji sem a palavra não aprova"
bash "$V" nao.md >/dev/null 2>&1; eq "$?" 2 "relatório ausente sai 2"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
