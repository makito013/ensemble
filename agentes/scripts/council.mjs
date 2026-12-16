#!/usr/bin/env node
// council.mjs — the mechanical part of the ideas council: anonymous ballots,
// evidence check, vote count and the list of ideas already proposed, so no
// model decides who won. Deterministic, no LLM.
//
// Usage:
//   node council.mjs ballot --ideas <ideas.json> --code <folder> --out <folder>
//        checks the list (1 to 8 ideas) and each evidence, then writes
//        ideias.json (checked, with authorship: use it from here on) and one
//        cedula-<seat>.json per seat: no authorship, each in its own order
//   node council.mjs tally --ideas <ideias.json> --ballots <folder> --out <folder>
//        [--absent <seat>]
//        counts voto-<seat>.json and writes resultado.json, .md and .html
//   node council.mjs known  --known <file.json>      one line per known idea
//   node council.mjs record --known <file.json> --result <resultado.json> [--ref <reference>]
//   node council.mjs mark   --known <file.json> <title> <aceita|descartada>
//        the owner's decision; a later record never overwrites it
//
// Evidence: "path[:line]" inside --code, or "CONTEXTO: ...", "QUADRO: ...",
// "ERROS: ...", "CARD: ..." for what the project data says. A path that does
// not exist is dropped; an idea left with none gets grounded: false.
// Score: mean value + mean confidence - mean effort (1 to 5 each). An idea
// with at least half of the votes "contra" is rejected, whatever its score.
// Dissent: the idea with the widest spread of value, and its harshest voter.
//
// Exit codes: 0 ok; 1 cannot read or write, or idea not found; 2 usage;
// 3 invalid ideas or votes (nothing is written; stderr says what to fix).
import { mkdirSync, readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs';
import { join, relative, isAbsolute, resolve } from 'node:path';
import { readRegistry, updateRegistry } from './json-registry.mjs';

const SEATS = ['usuario', 'negocio', 'engenharia', 'cetico'];
const STANCES = ['apoia', 'ressalva', 'contra'];
const TEXTS = ['title', 'problem', 'proposal', 'audience', 'firstStep', 'successMetric'];
const PROJECT_DATA = /^(CONTEXTO|QUADRO|ERROS|CARD):\s*\S/;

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
  if (/^--(ideas|code|out|ballots|absent|known|result|ref)$/.test(arg)) {
    if (!args.length) fail(2, `${arg} needs a value`);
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
    return JSON.parse(content);
  } catch (error) {
    return fail(3, `invalid JSON in ${file}: ${error.message}`);
  }
}

const isText = (value) => typeof value === 'string' && value.trim() !== '';

function readIdeas() {
  const data = readJson(options.ideas);
  const problems = [];
  const ideas = Array.isArray(data?.ideas) ? data.ideas : [];
  if (!['ideias', 'lapidar'].includes(data?.mode)) problems.push('mode must be "ideias" or "lapidar"');
  if (ideas.length < 1 || ideas.length > 8) problems.push(`expected 1 to 8 ideas, got ${ideas.length}`);
  const ids = new Set();
  ideas.forEach((idea, index) => {
    const name = idea?.id ?? `#${index + 1}`;
    if (!/^I\d+$/.test(idea?.id ?? '')) problems.push(`${name}: id must be I1, I2...`);
    if (ids.has(idea?.id)) problems.push(`${name}: repeated id`);
    ids.add(idea?.id);
    for (const field of TEXTS) if (!isText(idea?.[field])) problems.push(`${name}: missing ${field}`);
    for (const field of ['evidence', 'sources']) {
      if (!Array.isArray(idea?.[field]) || !idea[field].every(isText)) problems.push(`${name}: ${field} must be a list of texts`);
    }
  });
  if (data?.mode === 'lapidar' && ideas.filter((idea) => idea?.original === true).length !== 1) {
    problems.push('lapidar needs exactly one idea with "original": true');
  }
  const questions = data?.questions ?? [];
  if (!Array.isArray(questions) || !questions.every((q) => isText(q?.question) && Array.isArray(q.options) && isText(q.recommended))) {
    problems.push('each question needs question, options and recommended');
  }
  if (problems.length) fail(3, `${options.ideas}: ${problems.join('; ')}`);
  return { mode: data.mode, ideas, questions };
}

// Inside the code folder, an existing file, and a line the file has.
function evidenceExists(entry, root) {
  if (PROJECT_DATA.test(entry)) return true;
  const [, path, line] = /^(.+?)(?::(\d+)(?:-\d+)?)?$/.exec(entry.trim());
  try {
    const file = realpathSync(resolve(root, path));
    const inside = relative(root, file);
    if (!inside || inside.startsWith('..') || isAbsolute(inside) || !statSync(file).isFile()) return false;
    return !line || (Number(line) >= 1 && Number(line) <= readFileSync(file, 'utf8').split('\n').length);
  } catch {
    return false;
  }
}

function ballot() {
  need('ideas', 'code', 'out');
  const data = readIdeas();
  const root = attempt(() => realpathSync(options.code));
  const ideas = data.ideas.map((idea) => {
    const evidence = idea.evidence.filter((entry) => evidenceExists(entry, root));
    return { ...idea, evidence, grounded: evidence.length > 0 };
  });
  mkdirSync(options.out, { recursive: true });
  writeFileSync(join(options.out, 'ideias.json'), `${JSON.stringify({ ...data, ideas }, null, 2)}\n`);
  SEATS.forEach((seat, index) => {
    // Another first idea for each seat: position must not decide the vote.
    const start = Math.floor((index * ideas.length) / SEATS.length) || index % ideas.length;
    const anonymous = [...ideas.slice(start), ...ideas.slice(0, start)]
      .map(({ id, evidence, grounded, ...idea }) => ({
        id, ...Object.fromEntries(TEXTS.map((field) => [field, idea[field]])), evidence, grounded,
      }));
    writeFileSync(join(options.out, `cedula-${seat}.json`), `${JSON.stringify({ seat, ideas: anonymous }, null, 2)}\n`);
  });
  console.log(`IDEAS=${ideas.length}\nUNGROUNDED=${ideas.filter((idea) => !idea.grounded).length}`);
}

function readVotes(ideas, absent) {
  const problems = [];
  const bySeat = {};
  for (const seat of SEATS.filter((name) => !absent.includes(name))) {
    const file = join(options.ballots, `voto-${seat}.json`);
    const votes = readJson(file, `${seat} did not vote (${file})`)?.votes;
    bySeat[seat] = {};
    for (const vote of Array.isArray(votes) ? votes : []) if (vote?.id) bySeat[seat][vote.id] = vote;
    for (const { id } of ideas) {
      const vote = bySeat[seat][id];
      if (!vote) {
        problems.push(`${seat}: no vote for ${id}`);
        continue;
      }
      for (const field of ['value', 'effort', 'confidence']) {
        if (!Number.isInteger(vote[field]) || vote[field] < 1 || vote[field] > 5) problems.push(`${seat}: ${id} ${field} must be 1 to 5`);
      }
      if (!STANCES.includes(vote.stance)) problems.push(`${seat}: ${id} stance must be ${STANCES.join(', ')}`);
      if (!isText(vote.objection)) problems.push(`${seat}: ${id} has no objection`);
    }
  }
  if (problems.length) fail(3, problems.join('; '));
  return bySeat;
}

const mean = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;
const round = (value) => Math.round(value * 100) / 100;

function tally() {
  need('ideas', 'ballots', 'out');
  const { mode, ideas, questions } = readIdeas();
  const absent = (options.absent ?? '').split(',').filter(Boolean);
  if (absent.length > 1 || absent.some((seat) => !SEATS.includes(seat))) fail(3, 'at most one known seat may be absent');
  const bySeat = readVotes(ideas, absent);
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
  const result = { mode, ranking, dissent, questions, absent };

  mkdirSync(options.out, { recursive: true });
  writeFileSync(join(options.out, 'resultado.json'), `${JSON.stringify(result, null, 2)}\n`);
  writeFileSync(join(options.out, 'resultado.md'), markdown(result));
  writeFileSync(join(options.out, 'resultado.html'), html(result));
  console.log([
    `RECOMMENDED=${ranking.filter((idea) => idea.outcome === 'recomendada').length}`,
    `REJECTED=${ranking.filter((idea) => idea.outcome === 'rejeitada').length}`,
    `TOP=${ranking[0].outcome === 'recomendada' ? ranking[0].id : 'none'}`, `DISSENT=${dissent?.id ?? 'none'}`,
    `QUESTIONS=${questions.filter((question) => question.blocking).length}`,
  ].join('\n'));
}

// --- report ------------------------------------------------------------------

const SEAT_NAMES = { usuario: 'Quem usa', negocio: 'Negócio', engenharia: 'Engenharia', cetico: 'Cético' };
const HEADINGS = { ideias: 'Ideias do conselho', lapidar: 'Ideia lapidada' };
const badgeOf = (idea) => [idea.outcome, idea.original && 'ideia original', idea.grounded === false && 'sem evidência no projeto'].filter(Boolean);

function markdown({ mode, ranking, dissent, questions, absent }) {
  return `${[
    `# ${HEADINGS[mode]}`, '',
    ...ranking.flatMap((idea, index) => [
      `${index + 1}. **${idea.title}** (${badgeOf(idea).join(', ')}) — ${idea.proposal}`,
      `   Valor ${idea.value}, esforço ${idea.effort}, confiança ${idea.confidence}. Primeiro passo: ${idea.firstStep}`,
    ]), '',
    dissent ? `**Maior discordância:** "${dissent.title}". ${SEAT_NAMES[dissent.seat]}: ${dissent.objection}` : '**Sem discordância de valor entre as vozes.**',
    ...(questions.length ? ['', '**Perguntas para o dono:**', ...questions.map((q) => `- ${q.question} (${q.options.join(' / ')}; sugerido: ${q.recommended})`)] : []),
    ...(absent.length ? ['', `Não votou: ${absent.map((seat) => SEAT_NAMES[seat]).join(', ')}.`] : []),
  ].join('\n')}\n`;
}

const esc = (value) => String(value).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function html({ mode, ranking, dissent, questions, absent }) {
  const card = (idea, index) => `<section class="${idea.outcome}">
<h2>${index + 1}. ${esc(idea.title)}</h2>
<p class="tags">${badgeOf(idea).map((badge) => `<span>${esc(badge)}</span>`).join(' ')}</p>
<dl><dt>Problema</dt><dd>${esc(idea.problem)}</dd><dt>Proposta</dt><dd>${esc(idea.proposal)}</dd><dt>Para quem</dt><dd>${esc(idea.audience)}</dd>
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
${ranking.map(card).join('\n')}
<p>Notas de 1 a 5. Ordem: valor + confiança − esforço. Metade ou mais das vozes contra: rejeitada.${absent.length ? ` Não votou: ${absent.map((seat) => esc(SEAT_NAMES[seat])).join(', ')}.` : ''}</p>
</body></html>
`;
}

// --- ideas already proposed --------------------------------------------------

const keyOf = (title) => title.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim();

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
