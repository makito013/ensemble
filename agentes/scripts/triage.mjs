#!/usr/bin/env node
// triage.mjs — the mechanical part of card triage: the model classifies, this
// script checks the classification and picks the command from a fixed table,
// so the same classification always takes the same route. Deterministic, no LLM.
//
// Usage:
//   node triage.mjs similar --title <title> [--board <board folder>] [--ideas <conhecidas.json>]
//        [--except <card id>]
//        up to 5 lines "<score> card|ideia <id or ref> <status> <title>", or "nenhum parecido"
//   node triage.mjs check --in <triagem.json> --root <project folder> --out <folder>
//        [--board <board folder>] [--except <card id>]
//        writes <out>/resultado.json and <out>/resultado.md (the text for the card) and prints
//        TYPE= SIZE= TIER= COMMAND= OUTCOME= QUESTIONS= DUPLICATE= GROUNDED= SUMMARY=
//
// triagem.json: { type, size, tier, clarity, summary, reason, where[], ui, data,
//   duplicateOf, questions[{ question, options[], assumed }] }
// Route (first that matches): unclear card -> none (questions); duplicate -> none;
// not work -> none; production symptom -> /orquestrador-erros; shapeless idea ->
// /orquestrador-lapidar; trivial, not critical and with a cited file that exists ->
// /orquestrador-dev; everything else -> /orquestrador-refinamento.
// A cited path that does not exist inside --root is dropped. --board makes
// duplicateOf mandatory to be a real card (by id or external reference).
//
// Exit codes: 0 ok; 1 cannot read or write; 2 usage; 3 missing or invalid
// triage (no result is written; stderr says what to fix).
import { existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, writeFileSync, statSync } from 'node:fs';
import { isAbsolute, join, relative, resolve } from 'node:path';

const TYPES = {
  funcionalidade: 'funcionalidade nova', melhoria: 'melhoria do que existe', bug: 'bug',
  'erro-producao': 'erro em produção, ainda sem causa', ideia: 'ideia ainda sem forma',
  tecnica: 'tarefa técnica', documentacao: 'documentação', 'nao-e-trabalho': 'não é trabalho a fazer',
};
const SIZES = ['trivial', 'pequeno', 'padrao', 'grande'];
const TIERS = ['spike', 'feature', 'critical'];
const CLARITY = ['clara', 'incompleta'];
const MAX_QUESTIONS = 3;
const MAX_SIMILAR = 5;
const SIMILARITY = 0.4;
const STOPWORDS = new Set(['com', 'para', 'por', 'uma', 'uns', 'umas', 'dos', 'das', 'nos', 'nas', 'que', 'the', 'and', 'for', 'with', 'tela', 'card']);

// Model text goes to the card on one line: it cannot open a heading or a list.
const flat = (text) => String(text).replace(/\s+/g, ' ').trim();
const fail = (code, message) => {
  console.error(`triage: ${message}`);
  process.exit(code);
};
const USAGE = 'usage: triage.mjs similar|check ... (see the header of this file)';

const [command, ...args] = process.argv.slice(2);
const options = {};
while (args.length) {
  const arg = args.shift();
  if (!/^--(title|board|ideas|except|in|root|out)$/.test(arg)) fail(2, `unknown argument: ${arg}`);
  if (!args.length) fail(2, `${arg} needs a value`);
  if (options[arg.slice(2)] !== undefined) fail(2, `repeated option: ${arg}`);
  options[arg.slice(2)] = args.shift();
}
const need = (...names) => {
  for (const name of names) if (!options[name]) fail(2, `missing --${name}`);
};

const words = (text) => new Set(String(text).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  .split(/[^a-z0-9]+/).filter((word) => word.length > 2 && !STOPWORDS.has(word)));
const likeness = (a, b) => {
  const shared = [...a].filter((word) => b.has(word)).length;
  return shared ? shared / (a.size + b.size - shared) : 0;
};
// "345", "#345" and "Card 345" are the same reference, as in board.sh.
const reference = (text) => String(text).toLowerCase().replace(/^\s*(card|cart[aã]o)\b/, '').replace(/[\s#]/g, '');

function cards() {
  if (!options.board) return [];
  if (!existsSync(options.board)) fail(1, `board folder not found: ${options.board}`);
  const folder = join(options.board, 'tarefas');
  if (!existsSync(folder)) return [];
  return readdirSync(folder).flatMap((id) => {
    let text;
    try {
      text = readFileSync(join(folder, id, 'CARTAO.md'), 'utf8');
    } catch {
      return [];
    }
    const field = (name) => text.match(new RegExp(`^${name}:[ \\t]*(.*)$`, 'm'))?.[1].trim() ?? '';
    return [{ id, title: text.match(/^# (.+)$/m)?.[1].trim() ?? id, status: field('Status'), external: field('Externo') }];
  }).filter((card) => card.id !== options.except);
}

function similar() {
  need('title');
  const wanted = words(options.title);
  const found = cards().map((card) => ({ kind: 'card', ref: card.id, state: card.status || '-', title: card.title }));
  if (options.ideas && existsSync(options.ideas)) {
    let ideas = {};
    try {
      ideas = JSON.parse(readFileSync(options.ideas, 'utf8'));
    } catch { /* an unreadable registry only means no known idea is listed */ }
    for (const idea of Object.values(ideas ?? {})) {
      if (idea?.title) found.push({ kind: 'ideia', ref: idea.ref ?? '-', state: idea.state ?? '-', title: idea.title });
    }
  }
  const lines = found.map((item) => ({ ...item, score: likeness(wanted, words(item.title)) }))
    .filter((item) => item.score >= SIMILARITY).sort((a, b) => b.score - a.score).slice(0, MAX_SIMILAR)
    .map((item) => `${item.score.toFixed(2)} ${item.kind} ${item.ref} ${item.state} ${item.title}`);
  console.log(lines.length ? lines.join('\n') : 'nenhum parecido');
}

function route(triage, grounded) {
  if (triage.clarity === 'incompleta') return ['nenhum', 'perguntas'];
  if (triage.duplicateOf) return ['nenhum', 'duplicado'];
  if (triage.type === 'nao-e-trabalho') return ['nenhum', 'sem-acao'];
  if (triage.type === 'erro-producao') return ['/orquestrador-erros', 'encaminhar'];
  if (triage.type === 'ideia') return ['/orquestrador-lapidar', 'encaminhar'];
  if (triage.size === 'trivial' && triage.tier !== 'critical' && grounded) return ['/orquestrador-dev', 'encaminhar'];
  return ['/orquestrador-refinamento', 'encaminhar'];
}

function check() {
  need('in', 'root', 'out');
  let triage;
  try {
    triage = JSON.parse(readFileSync(options.in, 'utf8'));
  } catch (error) {
    fail(3, `cannot read ${options.in}: ${error.message}`);
  }
  const errors = [];
  const text = (name) => typeof triage[name] === 'string' && triage[name].trim() !== '';
  if (!triage || typeof triage !== 'object' || Array.isArray(triage)) fail(3, 'the triage must be a JSON object');
  if (!Object.hasOwn(TYPES, triage.type ?? '')) errors.push(`type must be one of: ${Object.keys(TYPES).join(', ')}`);
  if (!SIZES.includes(triage.size)) errors.push(`size must be one of: ${SIZES.join(', ')}`);
  if (!TIERS.includes(triage.tier)) errors.push(`tier must be one of: ${TIERS.join(', ')}`);
  if (!CLARITY.includes(triage.clarity)) errors.push(`clarity must be one of: ${CLARITY.join(', ')}`);
  for (const name of ['summary', 'reason']) if (!text(name)) errors.push(`${name} is missing`);
  const where = triage.where ?? [];
  if (!Array.isArray(where) || where.some((path) => typeof path !== 'string')) errors.push('where must be a list of paths');
  const questions = triage.questions ?? [];
  if (!Array.isArray(questions)) errors.push('questions must be a list');
  else {
    if (questions.length > MAX_QUESTIONS) errors.push(`at most ${MAX_QUESTIONS} questions: keep the ones that change the route`);
    if (triage.clarity === 'incompleta' && !questions.length) errors.push('an unclear card needs at least one question');
    if (triage.clarity === 'clara' && questions.length) errors.push('a clear card has no questions: use clarity "incompleta" or drop them');
    questions.forEach((item, index) => {
      if (typeof item?.question !== 'string' || !item.question.trim()) errors.push(`questions[${index}].question is missing`);
      if (!Array.isArray(item?.options) || item.options.length < 2) errors.push(`questions[${index}].options needs at least two options`);
      if (typeof item?.assumed !== 'string' || !item.assumed.trim()) errors.push(`questions[${index}].assumed is missing`);
    });
  }
  let duplicate = null;
  if (triage.duplicateOf != null && triage.duplicateOf !== '') {
    if (typeof triage.duplicateOf !== 'string') errors.push('duplicateOf must be a card id or reference');
    else if (options.board) {
      const wanted = reference(triage.duplicateOf);
      duplicate = cards().find((card) => card.id === triage.duplicateOf || (card.external && reference(card.external) === wanted))?.id;
      if (!duplicate) errors.push(`duplicateOf "${triage.duplicateOf}" is not a card of this board (or is the card itself): only point to a card listed as similar`);
    } else duplicate = triage.duplicateOf;
  }
  if (errors.length) fail(3, `invalid triage:\n- ${errors.join('\n- ')}`);

  let root;
  try {
    root = realpathSync(options.root);
  } catch {
    fail(1, `project folder not found: ${options.root}`);
  }
  const kept = [];
  const dropped = [];
  for (const path of where) {
    const full = resolve(root, path);
    // A cited place is a file of the project: not the root, a folder or another drive.
    const inside = !isAbsolute(path) && !/^[A-Za-z]:/.test(path) && !relative(root, full).startsWith('..');
    (inside && existsSync(full) && statSync(full).isFile() ? kept : dropped).push(path);
  }
  const grounded = kept.length > 0;
  const [chosen, outcome] = route({ ...triage, duplicateOf: duplicate }, grounded);
  const summary = [`tipo=${triage.type}`, `tamanho=${triage.size}`, `rigor=${triage.tier}`, `comando=${chosen}`,
    duplicate && `duplicado=${duplicate}`, questions.length && `perguntas=${questions.length}`].filter(Boolean).join(' ');
  const result = {
    type: triage.type, size: triage.size, tier: triage.tier, clarity: triage.clarity, command: chosen, outcome,
    summary: flat(triage.summary), reason: flat(triage.reason), where: kept, dropped, grounded,
    ui: triage.ui === true, data: triage.data === true, duplicateOf: duplicate, questions,
  };

  const notes = [];
  if (outcome === 'duplicado') notes.push(`Parece o mesmo pedido do cartão \`${duplicate}\`. Nenhum comando foi indicado: decida qual dos dois fica.`);
  if (outcome === 'sem-acao') notes.push('Não é um trabalho a fazer (dúvida, conversa ou algo já resolvido). Nenhum comando foi indicado.');
  if (outcome === 'perguntas') notes.push('Faltam informações para classificar. Responda às perguntas abaixo e a triagem roda de novo.');
  if (triage.size === 'grande' && outcome === 'encaminhar') notes.push('Tamanho grande: o refinamento provavelmente vai propor a divisão em mais de um cartão.');
  if (triage.tier === 'critical') notes.push('Rigor crítico (pagamento, autenticação, dado sensível ou ação irreversível): pede a etapa de segurança.');
  if (!grounded && outcome === 'encaminhar') notes.push('Estimativa sem base no código: nenhum arquivo citado foi encontrado. O tamanho é um palpite.');
  if (dropped.length) notes.push(`Caminhos citados que não existem no projeto e foram desconsiderados: ${dropped.map((path) => `\`${path}\``).join(', ')}.`);
  const markdown = [
    '## Triagem', '',
    `- **Tipo:** ${TYPES[triage.type]} · **Tamanho:** ${triage.size} · **Rigor:** ${triage.tier}`,
    `- **Comando indicado:** ${chosen === 'nenhum' ? 'nenhum' : `\`${chosen}\``}`,
    `- **O pedido, em uma frase:** ${result.summary}`,
    `- **Por quê:** ${result.reason}`,
    kept.length ? `- **Onde deve mexer (leitura rasa):** ${kept.map((path) => `\`${path}\``).join(', ')}` : null,
    result.ui || result.data ? `- **Envolve:** ${[result.ui && 'interface', result.data && 'dados ou contratos'].filter(Boolean).join(' e ')}` : null,
    ...notes.map((note) => `- ${note}`),
    ...(questions.length ? ['', '### Perguntas', '', ...questions.map((item, index) => `${index + 1}. ${flat(item.question)}\n`
      + `   - Opções: ${item.options.map((option, position) => `${String.fromCharCode(65 + position)}) ${flat(option)}`).join(' · ')}\n`
      + `   - Enquanto não houver resposta, a triagem assume: ${flat(item.assumed)}`)] : []),
    '',
  ].filter((line) => line !== null).join('\n');

  try {
    mkdirSync(options.out, { recursive: true });
    writeFileSync(join(options.out, 'resultado.json'), `${JSON.stringify(result, null, 2)}\n`);
    writeFileSync(join(options.out, 'resultado.md'), markdown);
  } catch (error) {
    fail(1, error.message);
  }
  console.log([`TYPE=${triage.type}`, `SIZE=${triage.size}`, `TIER=${triage.tier}`, `COMMAND=${chosen}`, `OUTCOME=${outcome}`,
    `QUESTIONS=${questions.length}`, `DUPLICATE=${duplicate ?? 'none'}`, `GROUNDED=${grounded ? 'yes' : 'no'}`, `SUMMARY=${summary}`].join('\n'));
}

const commands = { similar, check };
if (!Object.hasOwn(commands, command ?? '')) fail(2, USAGE);
commands[command]();
