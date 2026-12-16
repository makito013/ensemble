#!/usr/bin/env node
// council.mjs — the mechanical part of the ideas council: anonymous ballots,
// evidence check, vote count and the list of ideas already proposed, so no
// model decides who won. Deterministic, no LLM.
//
// Usage:
//   node council.mjs ballot --ideas <propostas.json> --code <folder> --data <dados.txt> --out <folder>
//        checks the list (1 to 8 ideas) and each evidence, then writes
//        <out>/ideias.json (checked, with authorship: use it from here on) and
//        <out>/votos/<seat>/cedula.json per seat: no authorship, its own labels
//        (V1, V2...) and order. Discards votes and result of an earlier ballot.
//   node council.mjs tally --ideas <ideias.json> --ballots <votos folder> --out <folder>
//        [--absent <seat>]
//        counts <seat>/voto.json and writes resultado.json, .md and .html
//   node council.mjs known  --known <file.json>      one line per known idea
//   node council.mjs record --known <file.json> --result <resultado.json> [--ref <reference>]
//   node council.mjs mark   --known <file.json> <title> <aceita|descartada>
//        the owner's decision; a later record never overwrites it
//
// Evidence: "path[:line[-line]]" inside --code, or "CONTEXTO: ...", "QUADRO:
// ...", "ERROS: ...", "CARD: ..." quoting an excerpt that is in the --data file
// (project data the run gathered). What is not found is dropped; an idea left
// with none gets grounded: false.
// Score: mean value + mean confidence - mean effort (1 to 5 each). An idea
// with at least half of the votes "contra" is rejected, whatever its score.
// Dissent: the idea with the widest spread of value, and its harshest voter.
//
// Exit codes: 0 ok; 1 cannot read or write, or idea not found; 2 usage;
// 3 missing or invalid ideas or votes (no result is written; stderr says what
// to fix).
import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join, relative, isAbsolute, resolve } from 'node:path';
import { readRegistry, updateRegistry } from './json-registry.mjs';

const SEATS = ['usuario', 'negocio', 'engenharia', 'cetico'];
const STANCES = ['apoia', 'ressalva', 'contra'];
const TEXTS = ['title', 'problem', 'proposal', 'audience', 'firstStep', 'successMetric'];
const PROJECT_DATA = /^(?:CONTEXTO|QUADRO|ERROS|CARD):\s*(.+)$/is;
const MIN_EXCERPT = 10;

const fail = (code, message) => {
  console.error(`council: ${message}`);
  process.exit(code);
};
const USAGE = 'usage: council.mjs ballot|tally|known|record|mark ... (see the header of this file)';

const [command, ...args] = process.argv.slice(2);
const options = {};
const rest = [];
while (args.length) {
  const arg = args.shift();
  if (/^--(ideas|code|data|out|ballots|absent|known|result|ref)$/.test(arg)) {
    if (!args.length) fail(2, `${arg} needs a value`);
    if (options[arg.slice(2)] !== undefined) fail(2, `repeated option: ${arg}`);
    options[arg.slice(2)] = args.shift();
  } else if (arg.startsWith('--')) fail(2, `unknown option: ${arg}`);
  else rest.push(arg);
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

function readJson(file, missing) {
  let content;
  try {
    content = readFileSync(file, 'utf8');
  } catch (error) {
    return fail(3, missing ?? `cannot read ${file}: ${error.code}`);
  }
  try {
    // Models wrap JSON in a code fence, and some Windows tools add a BOM.
    return JSON.parse(content.replace(/^\uFEFF/, '').trim().replace(/^```\w*\s*\n([\s\S]*)\n```$/, '$1'));
  } catch (error) {
    return fail(3, `invalid JSON in ${file}: ${error.message}`);
  }
}

const isText = (value) => typeof value === 'string' && value.trim() !== '';
const keyOf = (text) => text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim();

function readIdeas() {
  const data = readJson(options.ideas);
  const problems = [];
  const ideas = Array.isArray(data?.ideas) ? data.ideas : [];
  if (!['ideias', 'lapidar'].includes(data?.mode)) problems.push('mode must be "ideias" or "lapidar"');
  if (ideas.length < 1 || ideas.length > 8) problems.push(`expected 1 to 8 ideas, got ${ideas.length}`);
  const ids = new Set();
  const titles = new Set();
  ideas.forEach((idea, index) => {
    const name = idea?.id ?? `#${index + 1}`;
    if (!/^I\d+$/.test(idea?.id ?? '')) problems.push(`${name}: id must be I1, I2...`);
    if (ids.has(idea?.id)) problems.push(`${name}: repeated id`);
    ids.add(idea?.id);
    if (isText(idea?.title)) {
      if (titles.has(keyOf(idea.title))) problems.push(`${name}: repeated title`);
      titles.add(keyOf(idea.title));
    }
    if (data.mode === 'lapidar' && idea?.original !== true && !isText(idea?.changes)) problems.push(`${name}: missing changes (what differs from the original)`);
    for (const field of TEXTS) if (!isText(idea?.[field])) problems.push(`${name}: missing ${field}`);
    for (const field of ['evidence', 'sources']) {
      if (!Array.isArray(idea?.[field]) || !idea[field].every(isText)) problems.push(`${name}: ${field} must be a list of texts`);
    }
  });
  if (data?.mode === 'lapidar' && ideas.filter((idea) => idea?.original === true).length !== 1) {
    problems.push('lapidar needs exactly one idea with "original": true');
  }
  const questions = data?.questions ?? [];
  if (!Array.isArray(questions) || !questions.every((q) => isText(q?.question) && Array.isArray(q.options) && isText(q.recommended) && ['undefined', 'boolean'].includes(typeof q.blocking))) {
    problems.push('each question needs question, options, recommended and, if present, a boolean blocking');
  }
  if (questions.length > 3) problems.push(`at most 3 questions, got ${questions.length}`);
  if (problems.length) fail(3, `${options.ideas}: ${problems.join('; ')}`);
  return { mode: data.mode, ideas, questions, ballot: data.ballot };
}

// "path", "path:2", "path:2:5", "path:2-9", "path#L2-L9", "path (linha 2)".
const LOCATION = /^(.+?)(?:(?::|#L|\s*\(linhas?\s+)(\d+)(?::\d+)?(?:\s*(?:-|a)\s*L?(\d+))?\)?)?$/;

// The evidence as "path:line" relative to the code, or null when there is no
// such file or line there.
function codeEvidence(text, root) {
  const [, path, first, last] = LOCATION.exec(text) ?? [];
  if (!path) return null;
  try {
    const file = realpathSync(resolve(root, path.replaceAll('\\', '/')));
    const inside = relative(root, file);
    if (!inside || inside.startsWith('..') || isAbsolute(inside) || !statSync(file).isFile()) return null;
    const lines = first ? readFileSync(file, 'utf8').split('\n').length : 0;
    if (first && (Number(first) < 1 || Number(first) > lines || Number(last ?? first) > lines)) return null;
    return inside.replaceAll('\\', '/') + (first ? `:${first}${last ? `-${last}` : ''}` : '');
  } catch {
    return null;
  }
}

const plain = (text) => keyOf(text.replace(/[*_`]/g, ''));

// Checked evidence, or null. A comment after it (" — ...", " (...)") is allowed.
function checkEvidence(entry, root, data) {
  const excerpt = PROJECT_DATA.exec(entry.trim())?.[1];
  if (excerpt) {
    const quoted = plain(/["“](.+?)["”]/s.exec(excerpt)?.[1] ?? excerpt).replace(/[.…]+$/, '');
    return quoted.length >= MIN_EXCERPT && data.includes(quoted) ? entry.trim() : null;
  }
  const text = entry.replace(/[`"]/g, '').trim();
  return codeEvidence(text, root) ?? codeEvidence(text.split(/\s+[—–-]\s+|\s+\(/)[0], root);
}

function ballot() {
  need('ideas', 'code', 'data', 'out');
  const { mode, ideas: proposed, questions } = readIdeas();
  const root = attempt(() => realpathSync(options.code));
  const projectData = plain(attempt(() => readFileSync(options.data, 'utf8')));
  const ideas = proposed.map((idea) => {
    const evidence = idea.evidence.map((entry) => checkEvidence(entry, root, projectData)).filter(Boolean);
    return { ...idea, evidence, grounded: evidence.length > 0 };
  });
  const id = randomUUID();
  // Shuffled, then another first idea for each seat: neither the position nor
  // the label may say which idea is the owner's, or decide the vote.
  const shuffled = ideas.map((idea) => [Math.random(), idea]).sort((a, b) => a[0] - b[0]).map(([, idea]) => idea);
  const bySeat = SEATS.map((seat, index) => {
    const start = Math.floor((index * ideas.length) / SEATS.length) || index % ideas.length;
    return [seat, [...shuffled.slice(start), ...shuffled.slice(0, start)]];
  });
  const order = Object.fromEntries(bySeat.map(([seat, list]) => [seat, list.map((idea) => idea.id)]));
  attempt(() => {
    for (const name of ['votos', 'resultado.json', 'resultado.md', 'resultado.html']) rmSync(join(options.out, name), { recursive: true, force: true });
    mkdirSync(options.out, { recursive: true });
    writeFileSync(join(options.out, 'ideias.json'), `${JSON.stringify({ mode, ballot: { id, order }, ideas, questions }, null, 2)}\n`);
    for (const [seat, list] of bySeat) {
      const anonymous = list.map((idea, index) => ({
        id: `V${index + 1}`, ...Object.fromEntries(TEXTS.map((field) => [field, idea[field]])), evidence: idea.evidence, grounded: idea.grounded,
      }));
      mkdirSync(join(options.out, 'votos', seat), { recursive: true });
      writeFileSync(join(options.out, 'votos', seat, 'cedula.json'), `${JSON.stringify({ ballot: id, ideas: anonymous }, null, 2)}\n`);
    }
  });
  console.log(`IDEAS=${ideas.length}\nUNGROUNDED=${ideas.filter((idea) => !idea.grounded).length}`);
}

// Votes of each seat by the real idea id.
function readVotes(ideas, { id: ballotId, order }, absent) {
  const problems = [];
  const bySeat = {};
  for (const seat of SEATS.filter((name) => !absent.includes(name))) {
    const file = join(options.ballots, seat, 'voto.json');
    const cast = readJson(file, `${seat} did not vote (${file})`);
    if (cast?.ballot !== ballotId) problems.push(`${seat}: the vote is for another ballot ("ballot" must be copied from cedula.json)`);
    if (cast?.seat !== seat) problems.push(`${seat}: the vote is signed by another seat (${cast?.seat})`);
    bySeat[seat] = {};
    for (const vote of Array.isArray(cast?.votes) ? cast.votes : []) {
      const id = order[seat][/^V([1-9]\d*)$/.exec(vote?.id ?? '')?.[1] - 1];
      if (!id) problems.push(`${seat}: no such idea: ${vote?.id}`);
      else if (bySeat[seat][id]) problems.push(`${seat}: more than one vote for ${vote.id}`);
      else bySeat[seat][id] = vote;
    }
    for (const { id } of ideas) {
      const vote = bySeat[seat][id];
      const label = `V${order[seat].indexOf(id) + 1}`;
      if (!vote) {
        problems.push(`${seat}: no vote for ${label}`);
        continue;
      }
      for (const field of ['value', 'effort', 'confidence']) {
        if (!Number.isInteger(vote[field]) || vote[field] < 1 || vote[field] > 5) problems.push(`${seat}: ${label} ${field} must be 1 to 5`);
      }
      if (!STANCES.includes(vote.stance)) problems.push(`${seat}: ${label} stance must be ${STANCES.join(', ')}`);
      if (!isText(vote.objection)) problems.push(`${seat}: ${label} has no objection`);
    }
  }
  if (problems.length) fail(3, problems.join('; '));
  return bySeat;
}

const mean = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;
const round = (value) => Math.round(value * 100) / 100;

function tally() {
  need('ideas', 'ballots', 'out');
  const { mode, ideas, questions, ballot: cast } = readIdeas();
  if (!cast?.id || !cast.order || ideas.some((idea) => typeof idea.grounded !== 'boolean')) {
    fail(3, `${options.ideas} did not go through "ballot": use the ideias.json it wrote`);
  }
  const absent = (options.absent ?? '').split(',').filter(Boolean);
  if (absent.length > 1 || absent.some((seat) => !SEATS.includes(seat))) fail(3, 'at most one known seat may be absent');
  const bySeat = readVotes(ideas, cast, absent);
  const ranking = ideas.map((idea) => {
    const votes = Object.entries(bySeat).map(([seat, all]) => {
      const { value, effort, confidence, stance, objection } = all[idea.id];
      return { seat, value, effort, confidence, stance, objection };
    });
    const of = (field) => votes.map((vote) => vote[field]);
    const against = votes.filter((vote) => vote.stance === 'contra').length;
    return {
      ...idea, value: round(mean(of('value'))), effort: round(mean(of('effort'))), confidence: round(mean(of('confidence'))),
      score: round(mean(of('value')) + mean(of('confidence')) - mean(of('effort'))),
      spread: Math.max(...of('value')) - Math.min(...of('value')),
      outcome: against * 2 >= votes.length ? 'rejeitada' : 'recomendada', votes,
    };
  }).sort((a, b) => (a.outcome === b.outcome ? b.score - a.score || a.spread - b.spread : a.outcome === 'rejeitada' ? 1 : -1));
  const split = ranking.reduce((widest, idea) => (idea.spread > widest.spread ? idea : widest), { spread: 0 });
  const harshest = split.votes?.reduce((lowest, vote) => (vote.value < lowest.value ? vote : lowest));
  const dissent = harshest ? { id: split.id, title: split.title, seat: harshest.seat, objection: harshest.objection, spread: split.spread } : null;
  const top = ranking[0].outcome === 'recomendada' ? ranking.filter((idea) => idea.outcome === 'recomendada' && idea.score === ranking[0].score) : [];
  const tie = top.length > 1 ? top.map((idea) => idea.id) : [];
  const result = { mode, ranking, dissent, tie, questions, absent };

  mkdirSync(options.out, { recursive: true });
  writeFileSync(join(options.out, 'resultado.json'), `${JSON.stringify(result, null, 2)}\n`);
  writeFileSync(join(options.out, 'resultado.md'), markdown(result));
  writeFileSync(join(options.out, 'resultado.html'), html(result));
  console.log([
    `RECOMMENDED=${ranking.filter((idea) => idea.outcome === 'recomendada').length}`,
    `REJECTED=${ranking.filter((idea) => idea.outcome === 'rejeitada').length}`,
    `TOP=${top[0]?.id ?? 'none'}`, `TIE=${tie.join(',') || 'none'}`, `DISSENT=${dissent?.id ?? 'none'}`,
    `QUESTIONS=${questions.filter((question) => question.blocking).length}`,
  ].join('\n'));
}

// --- report ------------------------------------------------------------------

const SEAT_NAMES = { usuario: 'Quem usa', negocio: 'Negócio', engenharia: 'Engenharia', cetico: 'Cético' };
const HEADINGS = { ideias: 'Ideias do conselho', lapidar: 'Ideia lapidada' };
const TIE_NOTE = (tie) => `Empate em primeiro: as ${tie.length} primeiras têm a mesma pontuação; vem antes a que dividiu menos as vozes.`;
const badgeOf = (idea) => [idea.outcome, idea.original && 'ideia original', idea.grounded === false && 'sem evidência no projeto'].filter(Boolean);

function markdown({ mode, ranking, dissent, tie, questions, absent }) {
  return `${[
    `# ${HEADINGS[mode]}`, '',
    ...ranking.flatMap((idea, index) => [
      `${index + 1}. **${idea.title}** (${badgeOf(idea).join(', ')}) — ${idea.proposal}`,
      `   Valor ${idea.value}, esforço ${idea.effort}, confiança ${idea.confidence}. Primeiro passo: ${idea.firstStep}`,
      ...(idea.changes ? [`   O que muda em relação à original: ${idea.changes}`] : []),
    ]), '',
    ...(tie.length ? [TIE_NOTE(tie), ''] : []),
    dissent ? `**Maior discordância:** "${dissent.title}". ${SEAT_NAMES[dissent.seat]}: ${dissent.objection}` : '**Sem discordância de valor entre as vozes.**',
    ...(questions.length ? ['', '**Perguntas para o dono:**', ...questions.map((q) => `- ${q.question} (${q.options.join(' / ')}; sugerido: ${q.recommended})`)] : []),
    ...(absent.length ? ['', `Não votou: ${absent.map((seat) => SEAT_NAMES[seat]).join(', ')}.`] : []),
  ].join('\n')}\n`;
}

const esc = (value) => String(value).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function html({ mode, ranking, dissent, tie, questions, absent }) {
  const card = (idea, index) => `<section class="${idea.outcome}">
<h2>${index + 1}. ${esc(idea.title)}</h2>
<p class="tags">${badgeOf(idea).map((badge) => `<span>${esc(badge)}</span>`).join(' ')}</p>
<dl><dt>Problema</dt><dd>${esc(idea.problem)}</dd><dt>Proposta</dt><dd>${esc(idea.proposal)}</dd>${idea.changes ? `<dt>O que muda em relação à original</dt><dd>${esc(idea.changes)}</dd>` : ''}<dt>Para quem</dt><dd>${esc(idea.audience)}</dd>
<dt>Primeiro passo</dt><dd>${esc(idea.firstStep)}</dd><dt>Como saber se deu certo</dt><dd>${esc(idea.successMetric)}</dd>
<dt>Evidência</dt><dd>${idea.evidence.length ? idea.evidence.map((e) => `<code>${esc(e)}</code>`).join(' ') : 'nenhuma: é opinião'}</dd></dl>
<div class="scroll"><table><thead><tr><th>Voz</th><th>Valor</th><th>Esforço</th><th>Confiança</th><th>Posição</th><th>Maior objeção</th></tr></thead><tbody>
${idea.votes.map((v) => `<tr><td>${esc(SEAT_NAMES[v.seat])}</td><td>${v.value}</td><td>${v.effort}</td><td>${v.confidence}</td><td>${esc(v.stance)}</td><td>${esc(v.objection)}</td></tr>`).join('\n')}
<tr class="mean"><td>Média</td><td>${idea.value}</td><td>${idea.effort}</td><td>${idea.confidence}</td><td></td><td></td></tr></tbody></table></div>
</section>`;
  return `<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${HEADINGS[mode]}</title>
<style>
:root{--bg:#f7f7f5;--surface:#fff;--text:#1d1d1b;--muted:#5f5f5a;--line:#e2e1dc;--warn-bg:#fdf1d8}
@media (prefers-color-scheme:dark){:root{--bg:#151514;--surface:#1e1e1c;--text:#ecebe6;--muted:#a3a29b;--line:#34332f;--warn-bg:#3a2e14}}
body{margin:0 auto;max-width:860px;padding:32px 16px 64px;background:var(--bg);color:var(--text);font:16px/1.55 system-ui,sans-serif;overflow-wrap:anywhere}
section,aside{background:var(--surface);border:1px solid var(--line);border-radius:8px;padding:20px;margin:16px 0}
aside{background:var(--warn-bg)}h1{font-size:28px}h2{font-size:19px;margin:0}.rejeitada{opacity:.75}
.tags span{color:var(--muted);border:1px solid var(--line);border-radius:4px;padding:2px 8px;font-size:13px}
dt{color:var(--muted);font-size:13px;margin-top:10px}dd{margin:0}code{font-size:13px}
.scroll{overflow-x:auto;margin-top:16px}table{border-collapse:collapse;width:100%;font-size:14px}th,td{text-align:left;padding:6px 8px;border-top:1px solid var(--line);vertical-align:top;overflow-wrap:normal}.mean{font-weight:600}
</style></head><body><h1>${HEADINGS[mode]}</h1>
<aside>${dissent ? `<strong>Maior discordância:</strong> ${esc(dissent.title)}. ${esc(SEAT_NAMES[dissent.seat])}: ${esc(dissent.objection)}` : 'As vozes deram o mesmo valor a cada ideia.'}</aside>
${questions.length ? `<section><h2>Perguntas para você</h2><ul>${questions.map((q) => `<li>${esc(q.question)} <em>${q.options.map(esc).join(' / ')}</em>. Sugerido: ${esc(q.recommended)}${q.why ? ` (${esc(q.why)})` : ''}</li>`).join('')}</ul></section>` : ''}
${tie.length ? `<p>${TIE_NOTE(tie)}</p>` : ''}
${ranking.map(card).join('\n')}
<p>Notas de 1 a 5. Ordem: valor + confiança − esforço. Metade ou mais das vozes contra: rejeitada.${absent.length ? ` Não votou: ${absent.map((seat) => esc(SEAT_NAMES[seat])).join(', ')}.` : ''}</p>
</body></html>
`;
}

// --- ideas already proposed --------------------------------------------------

function known() {
  need('known');
  for (const entry of Object.values(attempt(() => readRegistry(options.known)))) {
    console.log(`${entry.state}${entry.ref ? ` (${entry.ref})` : ''}: ${entry.title}`);
  }
}

function record() {
  need('known', 'result');
  const { ranking } = readJson(options.result);
  attempt(() => updateRegistry(options.known, (all) => {
    for (const idea of ranking) {
      const key = keyOf(idea.title);
      if (['aceita', 'descartada'].includes(all[key]?.state)) continue;
      all[key] = {
        title: idea.title, state: idea.outcome === 'rejeitada' ? 'rejeitada' : 'proposta',
        ...(options.ref && { ref: options.ref }), updated: new Date().toISOString(),
      };
    }
  }));
}

function mark() {
  need('known');
  const [title, state] = rest;
  if (rest.length !== 2 || !['aceita', 'descartada'].includes(state)) fail(2, 'usage: council.mjs mark --known <file.json> <title> <aceita|descartada>');
  attempt(() => updateRegistry(options.known, (all) => {
    const entry = all[keyOf(title)];
    if (!entry) throw new Error(`idea not found: ${title}`);
    Object.assign(entry, { state, updated: new Date().toISOString() });
  }));
}

const commands = { ballot, tally, known, record, mark };
if (!Object.hasOwn(commands, command ?? '')) fail(2, USAGE);
commands[command]();
