#!/usr/bin/env node
// retro.mjs — the mechanical part of the retrospective: gathers the learning
// queue and the signs left in the board, checks the proposals a model wrote
// and applies only what the owner approved. Deterministic, no LLM.
//
// Usage:
//   node retro.mjs collect --board <board folder> [--queue <.aprendizados-candidatos.md>]
//        [--decided <decisoes.json>] --out <folder>
//        writes <out>/sinais.json: candidates (C1, C2... the same rule for the same persona
//        is one candidate, with a count) and signals (S1...: blocked cards, second round of
//        questions). A candidate already decided is left out. Prints CANDIDATES= SIGNALS=
//        CARDS= KNOWN=
//   node retro.mjs check --signals <sinais.json> --in <propostas.json> --personas <agentes folder>
//        [--local <.agents/ajustes>] --out <folder>
//        writes <out>/retro.json and <out>/retro.md; prints PROPOSALS= SAVE= ABSORB= DISCARD=
//   node retro.mjs apply --result <retro.json> --signals <sinais.json> --agents <.agents folder>
//        --board <board folder> --project <name> [--approve P1,P2:global] [--reject P3]
//        [--date <AAAA-MM-DD>]
//        ":local" or ":global" after an id is the owner changing the scope. Prints LOCAL=
//        GLOBAL= DISCARDED= KEPT= PENDING=
//
// propostas.json: { proposals: [{ id, verdict: salvar|absorver|descartar, persona, scope:
//   local|global, rule, replaces, sources[], reason }] }
// check refuses: a candidate in no proposal or in two; a source that does not exist; a
// persona that is not a file of --personas; "absorver" whose `replaces` is not, word for
// word, in the persona or in its local adjustment; "salvar" of a rule already there; a
// rule that takes a persona over its word limit.
// apply never edits a persona. An approved rule goes to <agents>/ajustes/<PERSONA>.md
// (local) or to <agents>/.aprendizados-globais-pendentes.md (global: the queue reviewed
// in the source repository). Approving a "descartar" confirms it; rejecting one keeps the
// candidate in the queue. What is not mentioned stays pending. Decided candidates leave
// the queues and are remembered in <agents>/retro/decisoes.json.
//
// Exit codes: 0 ok; 1 cannot read or write; 2 usage; 3 missing or invalid
// proposals (no result is written; stderr says what to fix).
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { readRegistry, updateRegistry } from './json-registry.mjs';

const VERDICTS = ['salvar', 'absorver', 'descartar'];
const SCOPES = ['local', 'global'];
const MAX_RULE_WORDS = 60;
const MIN_QUOTE = 15;
// Word limits a test of the source repository already enforces.
const WORD_LIMITS = { 'ORQUESTRADOR.md': 3000 };
const CANDIDATE = /^- (\S+) \(persona: ([^)]+)\): (.+)$/;
const PERSONA = /^[A-Z][A-Z0-9-]*\.md$/;

const fail = (code, message) => {
  console.error(`retro: ${message}`);
  process.exit(code);
};
const USAGE = 'usage: retro.mjs collect|check|apply ... (see the header of this file)';

const [command, ...args] = process.argv.slice(2);
const options = {};
while (args.length) {
  const arg = args.shift();
  if (!/^--(board|queue|decided|out|signals|in|personas|local|result|agents|project|approve|reject|date)$/.test(arg)) fail(2, `unknown argument: ${arg}`);
  if (!args.length) fail(2, `${arg} needs a value`);
  if (options[arg.slice(2)] !== undefined) fail(2, `repeated option: ${arg}`);
  options[arg.slice(2)] = args.shift();
}
const need = (...names) => {
  for (const name of names) if (!options[name]) fail(2, `missing --${name}`);
};
const attempt = (action) => {
  try {
    return action();
  } catch (error) {
    return fail(1, error.message);
  }
};

const read = (file) => (existsSync(file) ? readFileSync(file, 'utf8').replace(/\r/g, '') : '');
const plain = (text) => String(text).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
const flat = (text) => String(text).replace(/\s+/g, ' ').trim();
// A rule is written as a list item: a bullet copied with it is dropped.
const ruleText = (text) => flat(text).replace(/^[-*]\s+/, '');
const countWords = (text) => (String(text).trim() ? String(text).trim().split(/\s+/).length : 0);
const keyOf = (persona, rule) => `${persona}|${plain(rule)}`;
const readJson = (file, what) => {
  try {
    return JSON.parse(readFileSync(file, 'utf8'));
  } catch (error) {
    return fail(3, `cannot read ${what} ${file}: ${error.message}`);
  }
};
const write = (folder, name, content) => attempt(() => {
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, name), content);
});

function collect() {
  need('board', 'out');
  const decided = attempt(() => readRegistry(options.decided));
  const byKey = new Map();
  const signals = [];
  let malformed = 0;
  let known = 0;
  const take = (file, card) => {
    for (const line of read(file).split('\n')) {
      if (!line.trim()) continue;
      const [, date, persona, body] = line.match(CANDIDATE) ?? [];
      if (!body) {
        malformed += 1;
        continue;
      }
      const [rule, trigger] = body.split(/\s+— gatilho:\s+/);
      const key = keyOf(persona, rule);
      if (decided[key]) {
        known += 1;
        continue;
      }
      if (!byKey.has(key)) byKey.set(key, { persona, rule: rule.trim(), ...(trigger && { trigger: trigger.trim() }), count: 0, cards: [], dates: [], origins: [] });
      const entry = byKey.get(key);
      entry.count += 1;
      entry.dates.push(date);
      if (card && !entry.cards.includes(card)) entry.cards.push(card);
      entry.origins.push({ file, line });
    }
  };
  if (!existsSync(options.board)) fail(1, `board folder not found: ${options.board}`);
  const tasks = join(options.board, 'tarefas');
  const ids = existsSync(tasks) ? readdirSync(tasks).sort() : [];
  for (const id of ids) {
    const folder = join(tasks, id);
    take(join(folder, 'aprendizados-candidatos.md'), id);
    const card = read(join(folder, 'CARTAO.md'));
    const title = card.match(/^# (.+)$/m)?.[1].trim() ?? id;
    if (/^Status:[ \t]*bloqueada[ \t]*$/m.test(card)) signals.push({ kind: 'bloqueada', card: id, detail: `"${title}" está bloqueado` });
    const round = Number(card.match(/^Rodada:[ \t]*(\d+)/m)?.[1] ?? 0);
    if (round >= 2) signals.push({ kind: 'segunda-rodada', card: id, detail: `"${title}" precisou de ${round} rodadas de perguntas no refinamento` });
    const runs = join(folder, 'run');
    for (const task of existsSync(runs) ? readdirSync(runs).sort() : []) {
      const reason = flat(read(join(runs, task, 'bloqueio.md')).replace(/^#.*$/gm, '')).slice(0, 300);
      if (reason) signals.push({ kind: 'bloqueio', card: id, detail: `${task}: ${reason}` });
    }
  }
  if (options.queue) take(options.queue, null);
  const candidates = [...byKey.values()].map((candidate, index) => ({ id: `C${index + 1}`, ...candidate }));
  signals.forEach((signal, index) => Object.assign(signal, { id: `S${index + 1}`, ...signal }));
  write(options.out, 'sinais.json', `${JSON.stringify({ candidates, signals, skipped: { decided: known, malformed } }, null, 2)}\n`);
  console.log([`CANDIDATES=${candidates.length}`, `SIGNALS=${signals.length}`, `CARDS=${ids.length}`, `KNOWN=${known}`].join('\n'));
}

function check() {
  need('signals', 'in', 'personas', 'out');
  const { candidates = [], signals = [] } = readJson(options.signals, 'signals');
  const input = readJson(options.in, 'proposals');
  const proposals = input?.proposals;
  if (!Array.isArray(proposals)) fail(3, 'invalid proposals: "proposals" must be a list');
  const errors = [];
  const sources = new Set([...candidates, ...signals].map((item) => item.id));
  const usedBy = new Map();
  const ids = new Set();
  const personas = {};
  const personaOf = (name) => {
    if (!personas[name]) {
      const text = read(join(options.personas, name));
      const local = options.local ? read(join(options.local, name)) : '';
      personas[name] = { text, local, words: countWords(text), delta: 0 };
    }
    return personas[name];
  };
  proposals.forEach((proposal, index) => {
    const at = typeof proposal?.id === 'string' && proposal.id ? proposal.id : `proposals[${index}]`;
    if (!/^P\d+$/.test(proposal?.id ?? '')) errors.push(`${at}: id must be P1, P2...`);
    else if (ids.has(proposal.id)) errors.push(`${at}: repeated id`);
    ids.add(proposal?.id);
    if (!VERDICTS.includes(proposal?.verdict)) {
      errors.push(`${at}: verdict must be one of: ${VERDICTS.join(', ')}`);
      return;
    }
    if (typeof proposal.reason !== 'string' || !proposal.reason.trim()) errors.push(`${at}: reason is missing`);
    const cited = Array.isArray(proposal.sources) ? proposal.sources : [];
    if (!cited.length) errors.push(`${at}: sources is empty: cite the candidates (C...) or signals (S...) it comes from`);
    for (const source of cited) {
      if (!sources.has(source)) errors.push(`${at}: source ${source} is not in the signals file`);
      else if (/^C/.test(source)) {
        if (usedBy.has(source)) errors.push(`${at}: candidate ${source} is already in ${usedBy.get(source)}: one proposal per candidate`);
        usedBy.set(source, at);
      }
    }
    if (proposal.verdict === 'descartar') return;
    if (!SCOPES.includes(proposal.scope)) errors.push(`${at}: scope must be one of: ${SCOPES.join(', ')}`);
    const rule = typeof proposal.rule === 'string' ? ruleText(proposal.rule) : '';
    if (!rule) errors.push(`${at}: rule is missing`);
    else if (countWords(rule) > MAX_RULE_WORDS) errors.push(`${at}: rule has more than ${MAX_RULE_WORDS} words: a rule is one or two sentences`);
    if (!PERSONA.test(proposal.persona ?? '') || !existsSync(join(options.personas, proposal.persona))) {
      errors.push(`${at}: persona "${proposal.persona}" is not a file of the personas folder`);
      return;
    }
    const persona = personaOf(proposal.persona);
    const lines = `${persona.text}\n${persona.local}`.split('\n').map((line) => plain(line.replace(/^\s*[-*]\s+(\d{4}-\d{2}-\d{2}:\s*)?/, '')));
    if (rule && lines.includes(plain(rule))) errors.push(`${at}: the rule is already in ${proposal.persona}: use "descartar"`);
    let removed = 0;
    if (proposal.verdict === 'absorver') {
      const quote = typeof proposal.replaces === 'string' ? flat(proposal.replaces) : '';
      if (quote.length < MIN_QUOTE) errors.push(`${at}: "absorver" needs replaces, the existing text it rewrites (copied word for word)`);
      else if (!flat(persona.text).includes(quote) && !flat(persona.local).includes(quote)) {
        errors.push(`${at}: replaces is not in ${proposal.persona} word for word: copy the existing text or use "salvar"`);
      } else removed = countWords(quote);
    }
    proposal.words = countWords(rule) - removed;
    persona.delta += proposal.words;
  });
  for (const candidate of candidates) {
    if (!usedBy.has(candidate.id)) errors.push(`candidate ${candidate.id} is in no proposal: every candidate is saved, absorbed or discarded`);
  }
  for (const [name, persona] of Object.entries(personas)) {
    const limit = WORD_LIMITS[name];
    if (limit && persona.delta > 0 && persona.words + persona.delta > limit) {
      errors.push(`${name} is at its limit of ${limit} words (${persona.words} now): absorb into an existing rule or target another document`);
    }
  }
  if (errors.length) fail(3, `invalid proposals:\n- ${errors.join('\n- ')}`);

  const byId = new Map([...candidates, ...signals].map((item) => [item.id, item]));
  const impact = Object.fromEntries(Object.entries(personas).map(([name, persona]) => [name, { words: persona.words, delta: persona.delta }]));
  const checked = proposals.map((proposal) => ({
    id: proposal.id, verdict: proposal.verdict, reason: proposal.reason.trim(), sources: proposal.sources,
    ...(proposal.verdict !== 'descartar' && {
      persona: proposal.persona, scope: proposal.scope, rule: ruleText(proposal.rule), words: proposal.words,
      ...(proposal.verdict === 'absorver' && { replaces: flat(proposal.replaces) }),
    }),
  }));
  const count = (verdict) => checked.filter((proposal) => proposal.verdict === verdict).length;
  const origin = (proposal) => proposal.sources.map((source) => {
    const item = byId.get(source);
    return item.rule ? `${source} (${item.count}×${item.cards.length ? `, cartões ${item.cards.join(', ')}` : ''}): "${item.rule}"` : `${source}: ${item.detail}`;
  });
  const section = (verdict, title, describe) => {
    const list = checked.filter((proposal) => proposal.verdict === verdict);
    return list.length ? [`## ${title}`, '', ...list.flatMap((proposal) => [...describe(proposal),
      `- **Por quê:** ${proposal.reason}`, ...origin(proposal).map((line) => `- **Origem:** ${line}`), '']) ] : [];
  };
  const scope = (proposal) => (proposal.scope === 'local' ? 'só este projeto' : 'todos os projetos (passa pela revisão no repositório-fonte)');
  const markdown = [
    '# Retrospectiva: propostas para as personas', '',
    `${checked.length} propostas: ${count('salvar')} para salvar, ${count('absorver')} para absorver e ${count('descartar')} para descartar. Nada foi alterado.`,
    'Responda dizendo quais aprova e quais recusa (por exemplo: "aprovo P1 e P3, recuso P2"). O que você não citar fica para a próxima.', '',
    ...section('salvar', 'Salvar (regra nova)', (proposal) => [`### ${proposal.id} — ${proposal.persona}`,
      `- **Regra:** ${proposal.rule}`, `- **Vale para:** ${scope(proposal)} · **Palavras:** +${proposal.words}`]),
    ...section('absorver', 'Absorver (reescreve uma regra que já existe)', (proposal) => [`### ${proposal.id} — ${proposal.persona}`,
      `- **Hoje:** ${proposal.replaces}`, `- **Fica:** ${proposal.rule}`,
      `- **Vale para:** ${scope(proposal)} · **Palavras:** ${proposal.words >= 0 ? '+' : ''}${proposal.words}`]),
    ...section('descartar', 'Descartar', (proposal) => [`### ${proposal.id}`]),
    ...(Object.keys(impact).length ? ['## Tamanho das personas', '', '| Persona | Palavras hoje | Se tudo for aprovado |', '|---|---|---|',
      ...Object.entries(impact).map(([name, persona]) => `| ${name} | ${persona.words} | ${persona.delta >= 0 ? '+' : ''}${persona.delta} |`), ''] : []),
  ].join('\n');
  write(options.out, 'retro.json', `${JSON.stringify({ proposals: checked, personas: impact }, null, 2)}\n`);
  write(options.out, 'retro.md', markdown);
  console.log([`PROPOSALS=${checked.length}`, `SAVE=${count('salvar')}`, `ABSORB=${count('absorver')}`, `DISCARD=${count('descartar')}`].join('\n'));
}

// Adds one bullet at the end of the section `heading`, creating it if needed.
function addBullet(file, heading, bullet, header) {
  const lines = (read(file) || header).replace(/\n+$/, '').split('\n');
  if (lines.includes(bullet)) return;
  let start = lines.indexOf(heading);
  if (start < 0) {
    lines.push('', heading);
    start = lines.length - 1;
  }
  let end = lines.findIndex((line, index) => index > start && /^#{1,2} /.test(line));
  if (end < 0) end = lines.length;
  while (end > start + 1 && !lines[end - 1].trim()) end -= 1;
  lines.splice(end, 0, bullet, ...(end < lines.length ? [''] : []));
  writeFileSync(file, `${lines.join('\n').replace(/\n{3,}/g, '\n\n')}\n`);
}

function apply() {
  need('result', 'signals', 'agents', 'board', 'project');
  if (!options.approve && !options.reject) fail(2, 'nothing to apply: pass --approve and/or --reject');
  const date = options.date ?? new Date().toISOString().slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) fail(2, '--date must be AAAA-MM-DD');
  const { proposals = [] } = readJson(options.result, 'result');
  const { candidates = [] } = readJson(options.signals, 'signals');
  const byId = new Map(proposals.map((proposal) => [proposal.id, proposal]));
  const decisions = new Map();
  const parse = (list, approved) => {
    for (const item of (list ?? '').split(',').map((part) => part.trim()).filter(Boolean)) {
      const [id, scope] = item.split(':');
      if (!byId.has(id)) fail(2, `proposal not found: ${id}`);
      if (decisions.has(id)) fail(2, `${id} appears more than once: approve or reject, not both`);
      if (scope !== undefined && (!approved || !SCOPES.includes(scope))) fail(2, `invalid scope in ${item}: use <id>:local or <id>:global with --approve`);
      decisions.set(id, { approved, scope });
    }
  };
  parse(options.approve, true);
  parse(options.reject, false);

  // The owner may have reworded a rule after the check: the text is checked again.
  for (const [id, { approved }] of decisions) {
    const proposal = byId.get(id);
    if (!approved || proposal.verdict === 'descartar') continue;
    proposal.rule = ruleText(proposal.rule ?? '');
    if (proposal.replaces) proposal.replaces = flat(proposal.replaces);
    if (!proposal.rule) fail(3, `${id}: rule is missing`);
    if (countWords(proposal.rule) > MAX_RULE_WORDS) fail(3, `${id}: rule has more than ${MAX_RULE_WORDS} words: a rule is one or two sentences`);
    if (!PERSONA.test(proposal.persona ?? '')) fail(3, `${id}: persona "${proposal.persona}" is not a persona file name`);
  }

  const totals = { LOCAL: 0, GLOBAL: 0, DISCARDED: 0, KEPT: 0, PENDING: proposals.length - decisions.size };
  const candidateOf = new Map(candidates.map((candidate) => [candidate.id, candidate]));
  const decidedFile = join(options.agents, 'retro', 'decisoes.json');
  // A write that fails stops the run, but what was already applied stays recorded:
  // the rule is written first, then the decision, then the queue line leaves.
  let failure = null;
  attempt(() => updateRegistry(decidedFile, (registry) => {
    try {
    for (const [id, { approved, scope }] of decisions) {
      const proposal = byId.get(id);
      const discard = proposal.verdict === 'descartar';
      if (discard && !approved) {
        totals.KEPT += 1;
        continue;
      }
      const saved = !discard && approved;
      if (saved) {
        const target = scope ?? proposal.scope;
        const absorbs = proposal.replaces ? ` — absorve: "${proposal.replaces}"` : '';
        if (target === 'local') {
          const name = proposal.persona.replace(/\.md$/, '');
          mkdirSync(join(options.agents, 'ajustes'), { recursive: true });
          addBullet(join(options.agents, 'ajustes', proposal.persona), '## Aprendizados', `- ${date}: ${proposal.rule}${absorbs}`,
            `# Ajustes de ${name} neste projeto\n\n## Regras\n\n## Aprendizados\n`);
          totals.LOCAL += 1;
        } else {
          addBullet(join(options.agents, '.aprendizados-globais-pendentes.md'), `## ${proposal.persona}`,
            `- ${date} (projeto: ${options.project}): ${proposal.rule}${absorbs}`, '');
          totals.GLOBAL += 1;
        }
      } else totals.DISCARDED += 1;
      for (const source of proposal.sources) {
        const candidate = candidateOf.get(source);
        if (!candidate) continue;
        const decision = saved ? 'aprovada' : 'descartada';
        registry[keyOf(candidate.persona, candidate.rule)] = { persona: candidate.persona, rule: candidate.rule, decision, proposal: id, date };
        for (const { file, line } of candidate.origins) {
          const lines = read(file).split('\n');
          const position = lines.indexOf(line);
          if (position < 0) continue;
          lines.splice(position, 1);
          writeFileSync(file, lines.join('\n'));
          // The interactive queue is one file for the project; a card keeps its own record.
          if (file.replace(/\\/g, '/').endsWith('/aprendizados-candidatos.md')) {
            const record = join(file, '..', 'aprendizados-decididos.md');
            writeFileSync(record, `${read(record)}${line} — ${decision} em ${date} (${id})\n`);
          }
        }
      }
    }
    } catch (error) {
      failure = error;
    }
  }));
  if (failure) fail(1, failure.message);
  console.log(Object.entries(totals).map(([name, value]) => `${name}=${value}`).join('\n'));
}

const commands = { collect, check, apply };
if (!Object.hasOwn(commands, command ?? '')) fail(2, USAGE);
commands[command]();
