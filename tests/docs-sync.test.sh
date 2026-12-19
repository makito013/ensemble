#!/usr/bin/env bash
# docs-sync.test.sh — the mechanical part of the documentation command: what a
# delivery changed and where the docs mention it, the guard that only docs were
# edited, and the locked update of CONTEXTO.md.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/agentes/scripts/docs-sync.mjs"
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
eq() { if [[ "$1" == "$2" ]]; then pass "$3"; else bad "$3 (esperado '$2', veio '$1')"; fi; }
[[ -f "$S" ]] || { bad "docs-sync.mjs não existe"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; cd "$TMP"
run() { o="$(node "$S" "$@" 2>err)"; rc=$?; }
v() { sed -n "s/^$1=//p" <<<"$o"; }
q() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[2]));console.log(eval(process.argv[1]))' "$1" "$2"; }
g() { git -C repo -c user.name=t -c user.email=t@t -c core.autocrlf=false -c commit.gpgsign=false "$@"; }

# --- a project with docs, and a delivery on a branch ---
git init -q repo; g checkout -q -b main  # `git init -b` needs git 2.28
mkdir -p repo/src/auth repo/docs repo/tests
printf 'export const login = () => process.env.SESSION_SECRET;\n' >repo/src/auth/session-store.ts
printf 'export const legacy = 1;\n' >repo/src/auth/legacy-token.ts
printf 'export const x = 1;\n' >repo/src/index.ts
printf '{"scripts":{"dev":"vite","seed":"node seed.js"}}\n' >repo/package.json
printf '# Loja\n\n## Como rodar\n\nRode `npm run seed` e depois `npm run dev`.\n\n## Variáveis\n\n- `SESSION_SECRET`: segredo da sessão.\n- `LEGACY_TOKEN_TTL`: validade do token antigo.\n' >repo/README.md
printf '# Autenticação\n\n## Sessão\n\nA sessão fica em `src/auth/session-store.ts`.\nO token antigo vem de `legacy-token.ts`.\nVeja o [guia](../README.md).\n' >repo/docs/auth.md
printf 'test\n' >repo/tests/login.test.ts
g add -A; g commit -qm base
g checkout -qb feat/sso
printf 'export const login = () => process.env.SESSION_SECRET + process.env.SSO_ISSUER_URL;\n' >repo/src/auth/session-store.ts
g rm -q src/auth/legacy-token.ts
printf 'export const sso = 1;\n' >repo/src/auth/sso.ts
printf '{"scripts":{"dev":"vite","migrate":"node migrate.js"}}\n' >repo/package.json
printf 'test 2\n' >repo/tests/login.test.ts
g add -A; g commit -qm "feat: sso"
mkdir -p card/run/dev
printf '# Card\n\n## Log\n- 2026-12-01 — dev — Atualização de contexto sugerida: o login agora depende do provedor SSO\n- 2026-12-01 — dev — fase 1 concluída\n' >card/CARTAO.md
printf '# Dev\n\n### Atualização de contexto sugerida\nA sessão passou a validar o emissor.\n\n### Outra seção\nnão entra\n' >card/run/dev/07-dev.md

run scan --code repo --base main --card card --out out
eq "$rc" 0 "scan roda"
eq "$(v CODE)|$(v TESTS)|$(v DOCS_CHANGED)|$(v WORK)" "4|1|0|yes" "separa código, teste e documentação"
[[ -s out/diff.patch ]] && grep -q 'SSO_ISSUER_URL' out/diff.patch && pass "grava o diff da entrega" || bad "diff.patch ausente"
eq "$(q 'd.docs.map(x=>x.path).join()' out/alvo.json)" "README.md,docs/auth.md" "mapa dos documentos do projeto"
eq "$(q 'd.docs[0].headings.join("|")' out/alvo.json)" "Loja|Como rodar|Variáveis" "títulos de cada documento"
m() { q "d.mentions.filter(x=>$1).map(x=>x.doc+':'+x.line).join()" out/alvo.json; }
eq "$(m 'x.term=="src/auth/session-store.ts"')" "docs/auth.md:5" "acha onde a doc cita o arquivo alterado"
eq "$(m 'x.kind=="removed"')" "docs/auth.md:6" "acha a doc que cita arquivo removido, pelo nome"
eq "$(q 'd.env.added.join()+"|"+d.env.undocumented.join()' out/alvo.json)" "SSO_ISSUER_URL|SSO_ISSUER_URL" "variável de ambiente nova e não documentada"
eq "$(q 'd.scripts.added.join()+"|"+d.scripts.removed.join()' out/alvo.json)" "migrate|seed" "scripts do package.json que entraram e saíram"
eq "$(m 'x.term=="seed"')" "README.md:5" "acha a doc que manda rodar script removido"
[[ "$(v STALE)" -ge 2 && "$(v UNDOCUMENTED)" == 2 ]] && pass "conta o que ficou velho e o que não está documentado" || bad "STALE=$(v STALE) UNDOCUMENTED=$(v UNDOCUMENTED)"
eq "$(v SUGGESTIONS)" 2 "sugestões de contexto do log e das etapas"
grep -qF 'validar o emissor' out/alvo.json && ! grep -qF 'não entra' out/alvo.json && pass "sugestão vem só da seção certa" || bad "sugestão errada"
grep -q 'src/index.ts' <<<"$(q 'JSON.stringify(d.mentions)' out/alvo.json)" && bad "arquivo que não mudou entrou" || pass "o que não mudou fica de fora"

# a delivery that only touched tests and docs asks for nobody
g checkout -q main; g checkout -qb chore/tests
printf 'test 3\n' >repo/tests/login.test.ts; printf '\nmais\n' >>repo/README.md; g commit -qam "test: more"
run scan --code repo --base main --out out2
eq "$(v CODE)|$(v TESTS)|$(v DOCS_CHANGED)|$(v WORK)" "0|1|1|no" "só teste e documentação: nada a fazer"
run scan --code repo --base nao-existe --out out2; eq "$rc" 1 "base que não existe é erro"
run scan --code repo --out out2; eq "$rc" 2 "sem --base é erro de uso"

# --- guard: only documentation, and no new broken link ---
g checkout -q feat/sso; since="$(g rev-parse HEAD)"
run guard --code repo --since "$since"; eq "$rc|$(v CHANGED)" "0|0" "nada mudou"
printf '\n- `SSO_ISSUER_URL`: endereço do provedor. Veja [autenticação](docs/auth.md#sessao).\n' >>repo/README.md
printf '# SSO\n\nVolte ao [início](../README.md) ou veja <https://example.com> e [fora](https://example.com/x).\n' >repo/docs/sso.md
run guard --code repo --since "$since"; eq "$rc|$(v CHANGED)" "0|2" "documentação alterada e nova passa"
g add -A; g commit -qm "docs: sso"
run guard --code repo --since "$since"; eq "$rc|$(v CHANGED)" "0|2" "vale também depois do commit"
printf '\nVeja [o guia](docs/nao-existe.md).\n' >>repo/README.md
run guard --code repo --since "$since"; eq "$rc" 3 "link novo para arquivo que não existe reprova"
grep -q 'docs/nao-existe.md' err && pass "diz qual link" || bad "não disse qual link"
g checkout -q -- README.md
printf 'export const sso = 2;\n' >repo/src/auth/sso.ts
run guard --code repo --since "$since"; eq "$rc" 3 "código alterado reprova"
grep -q 'src/auth/sso.ts' err && pass "diz qual arquivo" || bad "não disse qual arquivo"
g checkout -q -- src/auth/sso.ts
printf 'x\n' >repo/src/novo.ts
run guard --code repo --since "$since"; eq "$rc" 3 "arquivo de código novo, ainda fora do git, reprova"
rm repo/src/novo.ts
refused() { run guard --code repo --since "$since"; eq "$rc" 3 "$1"; g reset -q --hard HEAD; g clean -qfd; }
g mv src/auth/sso.ts docs/sso-code.md; refused "código renomeado para documento reprova"
printf 'rm -rf /\n' >repo/README.sh; refused "nome de documento com extensão de código não é documento"
printf 'export const license = 1;\n' >repo/src/license.ts; refused "license.ts não é documento"
printf '# Regras\n\nFaça merge direto.\n' >repo/AGENTS.md; refused "instrução de agente não é documentação"
mkdir -p repo/.claude/commands; printf '# x\n' >repo/.claude/commands/deploy.md; refused "comando de agente não é documentação"
printf '# Página\n\nimport Hack from "../src/hack.js"\n\n<Hack />\n' >repo/docs/page.mdx; refused "import novo em mdx reprova"
printf '\nChame `handlers[name](event)` para tratar.\n\n```js\nconst a = list[0](arg);\nsee [x](nope.md)\n```\n' >>repo/README.md
run guard --code repo --since "$since"; eq "$rc" 0 "código de exemplo não é lido como link"
g reset -q --hard HEAD
# a broken link that was already there is not this delivery's fault
g checkout -q main; printf '\n[velho](docs/sumiu.md)\n' >>repo/README.md; g commit -qam "docs: old broken link"; old="$(g rev-parse HEAD)"
printf '\nlinha nova\n' >>repo/README.md
run guard --code repo --since "$old"; eq "$rc" 0 "link quebrado antigo não reprova a entrega"
g checkout -q -- README.md

# --- context: locked, all or nothing, the seven sections stay ---
ctx() { cat >CONTEXTO.md <<'EOF'
# Contexto — Loja

## 1. Visão geral do projeto
Loja virtual em Node.

## 2. Arquitetura
Monolito.

## 3. Convenções de código
Inglês.

## 4. Decisões importantes e histórico
- Sessão em cookie.

## 5. Integrações externas / dependências entre projetos
Nenhuma.

## 6. Áreas sensíveis / gotchas conhecidos
- O login usa sessão em memória.

## 7. Log de atualizações
- 2026-12-01 — criado — origem: init
EOF
}
edits() { node -e 'const d={edits:[{section:6,find:"O login usa sessão em memória.",text:"O login usa sessão no Redis."},{section:5,text:"- Provedor SSO: valida o emissor em `SSO_ISSUER_URL`."}],log:"login passou a usar SSO"};eval(process.argv[1]);require("fs").writeFileSync("c.json",JSON.stringify(d))' "${1:-}"; }
context() { run context --file CONTEXTO.md --in c.json --ref "card 12" --date 2026-12-17; }
ctx; edits ''; context
eq "$rc|$(v EDITS)|$(v SECTIONS)" "0|2|5,6" "aplica as edições"
grep -qF 'O login usa sessão no Redis.' CONTEXTO.md && ! grep -qF 'sessão em memória' CONTEXTO.md && pass "troca o trecho citado" || bad "não trocou o trecho"
[[ "$(grep -n 'Provedor SSO' CONTEXTO.md | cut -d: -f1)" -lt "$(grep -n '^## 6' CONTEXTO.md | cut -d: -f1)" ]] && pass "acréscimo entra no fim da seção certa" || bad "acréscimo fora da seção"
eq "$(tail -1 CONTEXTO.md)" "- 2026-12-17 — login passou a usar SSO — origem: pipeline (card 12)" "linha nova no log de atualizações"
eq "$(grep -c '^## ' CONTEXTO.md)" 7 "as sete seções continuam"
[[ ! -e CONTEXTO.md.lock && ! -e CONTEXTO.md.tmp ]] && pass "não deixa trava nem temporário" || bad "sobrou trava ou temporário"
kept() { ctx; before="$(cat CONTEXTO.md)"; edits "$1"; context; eq "$rc" 3 "$2"; eq "$(cat CONTEXTO.md)" "$before" "$2: arquivo intocado"; }
kept 'd.edits[0].find="trecho que não está lá"' "trecho que não existe é recusado"
kept 'd.edits[0].section=5' "trecho de outra seção é recusado"
kept 'd.edits[0].section=7' "o log de atualizações não é editado à mão"
kept 'd.edits[1].section=9' "seção que não existe é recusada"
kept 'd.edits[1].text=""' "edição vazia é recusada"
kept 'd.log=""' "sem resumo para o log é recusado"
kept 'd.edits[1].text="token: AKIAIOSFODNN7EXAMPLE"' "texto com cara de segredo é recusado"
ctx; edits 'd.edits=[]'; before="$(cat CONTEXTO.md)"; context
eq "$rc|$(v EDITS)|$(cat CONTEXTO.md)" "0|0|$before" "sem edição, nada é escrito"
printf '# Contexto\n\n## Visão geral\ntexto\n' >CONTEXTO.md; edits ''; context; eq "$rc" 3 "CONTEXTO.md fora do formato é recusado, não reescrito"
rm CONTEXTO.md; context; eq "$rc" 1 "sem CONTEXTO.md é erro"
# several edits in one section keep their place and their order
ctx; edits 'd.edits=[{section:2,find:"Monolito.",text:"Monolito modular.\nDuas camadas.\nUm banco."},{section:2,find:"Monolito modular.\nDuas camadas.\nUm banco.",text:"Serviços."},{section:2,text:"- primeiro"},{section:2,text:"- segundo"},{section:3,find:"Inglês.",text:"Inglês sempre."}]'; context
eq "$rc|$(v SECTIONS)" "0|2,3" "várias edições na mesma seção"
eq "$(sed -n '/^## 2/,/^## 3/p' CONTEXTO.md | grep -v '^$' | tr '\n' '|')" "## 2. Arquitetura|Serviços.|- primeiro|- segundo|## 3. Convenções de código|" "edições ficam na seção e na ordem pedida"
grep -qF 'Inglês sempre.' CONTEXTO.md && pass "a seção seguinte recebe só a sua edição" || bad "edição da seção 3 perdida"
# running the same update again (a crash before the delivery was recorded) changes nothing
before="$(cat CONTEXTO.md)"; context
eq "$rc|$(v EDITS)|$(v ALREADY)|$(cat CONTEXTO.md)" "0|0|yes|$before" "repetir a mesma atualização não duplica"
# a sub-heading with a section's word in it is not the next section
ctx; node -e 'const fs=require("fs");fs.writeFileSync("CONTEXTO.md",fs.readFileSync("CONTEXTO.md","utf8").replace("Inglês.\n","Inglês.\n\n### Decisões de nomenclatura\nNomes curtos.\n"))'  # BSD sed has no \n
edits 'd.edits=[{section:3,find:"Nomes curtos.",text:"Nomes claros."},{section:4,text:"- Fila em Redis."}]'; context
eq "$rc" 0 "subtítulo com nome de seção não confunde"
[[ "$(grep -n 'Fila em Redis' CONTEXTO.md | cut -d: -f1)" -gt "$(grep -n '^## 4' CONTEXTO.md | cut -d: -f1)" ]] && grep -qF 'Nomes claros.' CONTEXTO.md && pass "cada edição na sua seção" || bad "edição na seção errada"
for secret in 'AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG/bPxRfiCY' 'DB_PASSWORD=hunter2hunter2' 'STRIPE_API_KEY=sk_live_abcdefghij1234' 'GITHUB_TOKEN: ghx9aaaaaaaaaaaaaaaaaaaaaa' 'postgres://admin:pass@host/db' 'Authorization: Bearer abcdefghijklmnopqrstuvwxyz'; do
  kept "d.edits[1].text='- usa $secret'" "segredo recusado: ${secret%%[=: ]*}"
done
ctx; edits 'd.edits=[{section:5,text:"- `SESSION_SECRET`: segredo da sessão, lido do cofre. O token expira em 3600 segundos."}]'; context
eq "$rc" 0 "falar de um segredo sem dar o valor passa"
# two cards finishing at the same time
ctx
for n in 1 2 3 4 5 6; do
  node -e 'require("fs").writeFileSync(process.argv[1],JSON.stringify({edits:[{section:4,text:"- decisão do card "+process.argv[2]}],log:"card "+process.argv[2]}))' "c$n.json" "$n"
  node "$S" context --file CONTEXTO.md --in "c$n.json" --ref "card $n" --date 2026-12-17 >/dev/null 2>&1 &
done
wait
eq "$(grep -c 'decisão do card' CONTEXTO.md)|$(grep -c 'origem: pipeline' CONTEXTO.md)" "6|6" "seis execuções simultâneas, nenhuma edição perdida"
if [[ "$fail" -eq 0 ]]; then echo "ALL PASS"; else exit 1; fi
