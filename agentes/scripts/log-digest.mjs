#!/usr/bin/env node
// log-digest.mjs — turns raw logs into a short list of distinct errors, so no
// model ever reads a raw log: errors are filtered, secrets and personal data
// are masked, and equal errors are grouped and counted. Deterministic, no LLM.
//
// Usage:
//   node log-digest.mjs --out <folder> --from <file> [--from <file>...]
//   node log-digest.mjs --out <folder> --group <CloudWatch log group>
//        [--profile <aws profile>] [--region <region>] [--since 24h|90m|7d|<ISO>]
//        [--until <ISO>] [--pattern <CloudWatch filter>] [--max-events 10000]
//        [--dry-run]
//   common: [--known <file.json>] [--max-groups 30]
//   node log-digest.mjs record --known <file.json> <signature> <state> [<reference...>]
//
// --from reads plain text (one event per line; stack traces and indented lines
// join the event above), JSON lines, or the JSON of `aws logs
// filter-log-events`. --group runs that same command, the only AWS call this
// script makes: it reads, never writes. --dry-run prints it instead.
// --known: registry of errors already handled, so a daily run reports only
// what is new. States: reportado (a card exists), ignorado (noise), resolvido
// (fixed: seeing it again is a regression).
//
// Writes digest.json and digest.md to --out and prints EVENTS= ERRORS=
// GROUPS= NEW= KNOWN= REGRESSED= TRUNCATED=.
// Masking is by pattern: it lowers the risk, it does not prove a log is clean.
//
// Exit codes: 0 ok; 1 cannot read the source; 2 usage; 4 AWS credentials
// missing or expired.
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, renameSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { join } from 'node:path';

const fail = (code, message) => {
  console.error(`log-digest: ${message}`);
  process.exit(code);
};
const STATES = ['reportado', 'ignorado', 'resolvido'];
const DEFAULT_PATTERN = '?ERROR ?Error ?error ?Exception ?exception ?FATAL ?fatal ?Unhandled ?Uncaught';

const args = process.argv.slice(2);
const recording = args[0] === 'record';
if (recording) args.shift();
const options = { from: [] };
const rest = [];
while (args.length) {
  const arg = args.shift();
  if (arg === '--dry-run') options.dryRun = true;
  else if (arg === '--from') options.from.push(args.shift());
  else if (/^--(out|group|profile|region|since|until|pattern|known|max-events|max-groups)$/.test(arg)) {
    if (!args.length) fail(2, `${arg} needs a value`);
    options[arg.slice(2)] = args.shift();
  } else if (arg.startsWith('--')) fail(2, `unknown option: ${arg}`);
  else rest.push(arg);
}

// --- registry of known errors ------------------------------------------------

const readKnown = (file) => (file && existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : {});

function record() {
  const [signature, state, ...reference] = rest;
  if (!options.known || !/^[0-9a-f]{10}$/.test(signature ?? '') || !STATES.includes(state)) {
    fail(2, `usage: log-digest.mjs record --known <file.json> <signature> <${STATES.join('|')}> [<reference>]`);
  }
  // Several cards may record at once: one writer at a time.
  const lock = `${options.known}.lock`;
  for (let tries = 0; ; tries++) {
    try {
      closeSync(openSync(lock, 'wx'));
      break;
    } catch {
      if (tries > 100) fail(1, `cannot lock ${options.known}`);
      try {
        if (Date.now() - statSync(lock).mtimeMs > 10000) unlinkSync(lock);
      } catch { /* released meanwhile */ }
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50 + Math.random() * 50);
    }
  }
  try {
    const known = readKnown(options.known);
    known[signature] = { state, ...(reference.length && { ref: reference.join(' ') }), updated: new Date().toISOString() };
    writeFileSync(`${options.known}.tmp`, `${JSON.stringify(known, null, 2)}\n`);
    renameSync(`${options.known}.tmp`, options.known);
  } finally {
    unlinkSync(lock);
  }
}

// --- reading -----------------------------------------------------------------

// Git Bash on Windows rewrites an argument like /aws/app into a file path
// under its own folder. A log group never has ":", so this is safe to undo.
function unmangle(group) {
  const root = (process.env.EXEPATH ?? '').replace(/\\/g, '/').replace(/\/(bin|usr\/bin|cmd)\/?$/, '');
  const value = group.replace(/\\/g, '/');
  return root && value.toLowerCase().startsWith(`${root.toLowerCase()}/`) ? value.slice(root.length) : group;
}

function awsCommand() {
  options.group = unmangle(options.group);
  if (!/^[\w./#-]+$/.test(options.group)) fail(2, `invalid log group: ${options.group} (in Git Bash, write it with two slashes: //aws/...)`);
  for (const name of ['profile', 'region']) {
    if (options[name] && !/^[\w-]+$/.test(options[name])) fail(2, `invalid ${name}: ${options[name]}`);
  }
  const end = options.until ? Date.parse(options.until) : Date.now();
  const relative = /^(\d+)([mhd])$/.exec(options.since ?? '24h');
  const start = relative
    ? end - Number(relative[1]) * { m: 60e3, h: 3600e3, d: 86400e3 }[relative[2]]
    : Date.parse(options.since);
  const limit = Number(options['max-events'] ?? 10000);
  if (![start, end, limit].every(Number.isFinite) || start >= end || limit < 1) fail(2, 'invalid time window or limit');
  return ['logs', 'filter-log-events', '--log-group-name', options.group,
    '--start-time', String(start), '--end-time', String(end), '--max-items', String(limit),
    '--filter-pattern', options.pattern ?? DEFAULT_PATTERN,
    ...(options.profile ? ['--profile', options.profile] : []),
    ...(options.region ? ['--region', options.region] : []), '--output', 'json'];
}

function fetchFromAws(command) {
  const result = spawnSync('aws', command, { encoding: 'utf8', maxBuffer: 1024 * 1024 * 1024 });
  if (result.error) fail(1, `cannot run aws: ${result.error.message}`);
  if (result.status !== 0) {
    const reason = result.stderr.trim().split('\n').slice(-3).join(' ');
    fail(/expired|sso|credential|token|not authorized|AccessDenied/i.test(reason) ? 4 : 1, reason);
  }
  return result.stdout;
}

const TIMESTAMP = /^\[?(\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(?:[.,]\d+)?(?:Z|[+-]\d\d:?\d\d)?)\]?\s*/;
const toIso = (value) => {
  const time = typeof value === 'number' ? value : Date.parse(value);
  return Number.isFinite(time) ? new Date(time).toISOString() : null;
};

// Returns { events: [{ time, stream, level, text }], more }.
function parse(content) {
  const trimmed = content.trim();
  if (!trimmed) return { events: [], more: false };
  if (trimmed.startsWith('{') && /"events"\s*:/.test(trimmed.slice(0, 200))) {
    const data = JSON.parse(trimmed);
    return {
      events: data.events.map((e) => ({ time: toIso(e.timestamp), stream: e.logStreamName, ...splitTime(e.message ?? '') })),
      more: Boolean(data.nextToken ?? data.NextToken),
    };
  }
  const lines = content.split(/\r?\n/);
  const stamped = TIMESTAMP.test(lines.find((line) => line.trim()) ?? '');
  const events = [];
  for (const line of lines) {
    if (!line.trim()) continue;
    if (line.startsWith('{')) {
      try {
        const entry = JSON.parse(line);
        events.push({
          time: toIso(entry.time ?? entry.timestamp ?? entry['@timestamp'] ?? ''),
          level: entry.level ?? entry.severity ?? null,
          text: [entry.msg ?? entry.message ?? '', entry.stack ?? entry.err?.stack ?? ''].filter(Boolean).join('\n') || line,
        });
        continue;
      } catch { /* not JSON after all */ }
    }
    const continues = stamped ? !TIMESTAMP.test(line) : /^(\s|at |Additional Info:|Caused by|Traceback|\})/.test(line);
    if (continues && events.length) events.at(-1).text += `\n${line}`;
    else events.push(splitTime(line));
  }
  return { events, more: false };
}

function splitTime(text) {
  const match = TIMESTAMP.exec(text);
  return match ? { time: toIso(match[1]), text: text.slice(match[0].length) } : { text };
}

// --- filtering, masking, grouping -------------------------------------------

const LEVEL = /^\s*\[?(trace|debug|verbose|info|notice|warn|warning|error|err|fatal|crit|critical|alert|emerg)\]?\s*[:|-]\s*/i;
const ERROR_LEVELS = /^(error|err|fatal|crit|critical|alert|emerg)$/i;
const ERROR_WORDS = /\b(error|exception|unhandled|uncaught|traceback|panic|fatal)\b/i;

function isError(event) {
  let level = event.level;
  const prefix = LEVEL.exec(event.text);
  if (level == null && prefix) level = prefix[1];
  if (prefix) event.text = event.text.slice(prefix[0].length);
  if (typeof level === 'number') return level >= 50;
  if (level != null) return ERROR_LEVELS.test(String(level));
  return ERROR_WORDS.test(event.text);
}

const MASKS = [
  [/\beyJ[\w-]{5,}\.[\w-]{5,}\.[\w-]+/g, '<jwt>'],
  [/\b(?:AKIA|ASIA)[A-Z0-9]{16}\b/g, '<aws-key>'],
  [/\b(Bearer|Basic)\s+[\w.~+/=-]{8,}/gi, '$1 <secret>'],
  [/(["']?\b(?:pass(?:word|wd)?|pwd|senha|secret|token|api[_-]?key|authorization|cookie|session)\w*["']?\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;}&]+)/gi, '$1<secret>'],
  [/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/g, '<email>'],
  [/\b\d{3}\.\d{3}\.\d{3}-\d{2}\b/g, '<cpf>'],
  [/\b\d{2}\.\d{3}\.\d{3}\/\d{4}-\d{2}\b/g, '<cnpj>'],
  [/\b(?:\d{1,3}\.){3}\d{1,3}\b/g, '<ip>'],
  [/\(\d{2}\)\s?\d{4,5}-?\d{4}/g, '<phone>'],
  [/\+?\b\d{10,}\b/g, '<digits>'],
  [/\b[A-Za-z0-9+/_-]{40,}={0,2}/g, '<secret>'],
];
const mask = (text) => MASKS.reduce((masked, [pattern, replacement]) => masked.replace(pattern, replacement), text);

const FRAME = /((?:[A-Za-z]:)?[\w@.\\/-]+\.(?:[cm]?[jt]sx?|py|rb|go|java|kt|php|cs)):(\d+)|File "([^"]+)", line (\d+)/g;
const LIBRARY = /node_modules|node:|internal\/|site-packages|\/vendor\/|\/usr\/lib/;
function framesOf(text) {
  const frames = [];
  for (const match of text.matchAll(FRAME)) {
    const file = match[1] ?? match[3];
    const frame = `${file}:${match[2] ?? match[4]}`;
    if (!LIBRARY.test(file) && !frames.includes(frame)) frames.push(frame);
  }
  return frames.slice(0, 5);
}

// Same error, different ids: what varies becomes a placeholder.
const normalize = (title) => title
  .replace(/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi, '<uuid>')
  .replace(/\b[0-9a-f]{8,}\b/gi, '<hex>')
  .replace(/\d+/g, '<n>')
  .replace(/\s+/g, ' ').trim().toLowerCase();

function digest() {
  if (!options.out || (!options.from.length && !options.group) || rest.length) {
    fail(2, 'usage: log-digest.mjs --out <folder> (--from <file>... | --group <log group>) [--known <file.json>]');
  }
  const maxGroups = Number(options['max-groups'] ?? 30);
  if (!(maxGroups >= 1)) fail(2, 'invalid --max-groups');
  let contents;
  if (options.group) {
    const command = awsCommand();
    if (options.dryRun) {
      console.log(`aws logs filter-log-events\n${command.slice(2).join(' ')}`);
      return;
    }
    contents = [fetchFromAws(command)];
  } else {
    contents = options.from.map((file) => {
      try {
        return readFileSync(file, 'utf8');
      } catch (error) {
        return fail(1, `cannot read ${file}: ${error.code}`);
      }
    });
  }

  const known = readKnown(options.known);
  const groups = new Map();
  let total = 0;
  let errors = 0;
  let more = false;
  for (const content of contents) {
    const parsed = parse(content);
    more ||= parsed.more;
    total += parsed.events.length;
    for (const event of parsed.events) {
      if (!isError(event)) continue;
      errors++;
      const text = mask(event.text);
      const title = text.split('\n')[0].slice(0, 160);
      const frames = framesOf(text);
      const signature = createHash('sha1')
        .update(`${normalize(title)}|${(frames[0] ?? '').replace(/:\d+$/, '')}`).digest('hex').slice(0, 10);
      const group = groups.get(signature)
        ?? { signature, title, count: 0, first: event.time ?? null, last: event.time ?? null, streams: [], frames, samples: [] };
      groups.set(signature, group);
      group.count++;
      if (event.time && (!group.first || event.time < group.first)) group.first = event.time;
      if (event.time && (!group.last || event.time > group.last)) group.last = event.time;
      if (event.stream && group.streams.length < 5 && !group.streams.includes(event.stream)) group.streams.push(event.stream);
      const sample = text.length > 1500 ? `${text.slice(0, 1500)}\n[...cut]` : text;
      if (group.samples.length < 3 && !group.samples.includes(sample)) group.samples.push(sample);
    }
  }

  const all = [...groups.values()].sort((a, b) => b.count - a.count);
  for (const group of all) {
    const entry = known[group.signature];
    group.status = !entry ? 'new' : entry.state === 'resolvido' ? 'regressed' : 'known';
    if (entry) Object.assign(group, { knownAs: entry.state, ...(entry.ref && { ref: entry.ref }) });
  }
  const countOf = (status) => all.filter((group) => group.status === status).length;
  // What needs attention first: a cut list must not hide a new error behind known noise.
  const rank = { regressed: 0, new: 1, known: 2 };
  const listed = [...all].sort((a, b) => rank[a.status] - rank[b.status]).slice(0, maxGroups);
  const truncated = more || all.length > maxGroups;
  const summary = {
    events: total, errors, groups: all.length, new: countOf('new'), known: countOf('known'),
    regressed: countOf('regressed'), truncated,
  };

  mkdirSync(options.out, { recursive: true });
  writeFileSync(join(options.out, 'digest.json'), `${JSON.stringify({ summary, groups: listed }, null, 2)}\n`);
  const cell = (value) => String(value ?? '-').replace(/\|/g, '\\|');
  writeFileSync(join(options.out, 'digest.md'), [
    '| Assinatura | Situação | Vezes | Primeira | Última | Erro |', '|---|---|---|---|---|---|',
    ...listed.map((g) => `| ${g.signature} | ${g.status}${g.ref ? ` (${cell(g.ref)})` : ''} | ${g.count} | ${cell(g.first)} | ${cell(g.last)} | ${cell(g.title)} |`),
    '', ...listed.flatMap((g) => [`## ${g.signature}`, '', '```', g.samples[0], '```', '']),
  ].join('\n'));
  console.log(Object.entries(summary)
    .map(([key, value]) => `${key.toUpperCase()}=${value === true ? 'yes' : value === false ? 'no' : value}`).join('\n'));
}

if (recording) record();
else digest();
