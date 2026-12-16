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
// join the event above), JSON lines (pino, bunyan), or the JSON of `aws logs
// filter-log-events`. With a level, the level decides what is an error;
// without one, the words do (TypeError, exception, fatal...). --group runs that same command, the only AWS call this
// script makes: it reads, never writes. --dry-run prints it instead.
// --known: registry of errors already handled, so a daily run reports only
// what is new. States: reportado (a card exists), ignorado (noise), resolvido
// (fixed: an occurrence after that moment is a regression).
// --pattern: the default looks for error words in text logs. For JSON logs
// pass the level instead, e.g. '{ $.level >= 50 }' or '{ $.level = "error" }'.
//
// Writes digest.json and digest.md to --out and prints EVENTS= ERRORS=
// GROUPS= NEW= KNOWN= REGRESSED= TRUNCATED= (the list was cut, by either
// limit) and INCOMPLETE= (the source had more events than were read).
//
// Masking: inside JSON, every text value is hidden except under a short list
// of technical keys (error, message, code, stack, path...); everywhere else it
// is by pattern (keys that look secret, headers, URLs, e-mail, documents,
// phones, cards, IPs, SQL values). A name written in free text is NOT
// recognised: masking lowers the risk, it does not prove a log is clean.
//
// Exit codes: 0 ok; 1 cannot read the source; 2 usage; 4 AWS credentials
// missing or expired.
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, renameSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';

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

function readKnown(file) {
  if (!file || !existsSync(file)) return {};
  let known = null;
  try {
    known = JSON.parse(readFileSync(file, 'utf8'));
  } catch { /* reported below */ }
  if (!known || typeof known !== 'object' || Array.isArray(known)) fail(1, `invalid registry ${file}: fix or remove it`);
  return known;
}

function record() {
  const [signature, state, ...reference] = rest;
  if (!options.known || !/^[0-9a-f]{10}$/.test(signature ?? '') || !STATES.includes(state)) {
    fail(2, `usage: log-digest.mjs record --known <file.json> <signature> <${STATES.join('|')}> [<reference>]`);
  }
  mkdirSync(dirname(options.known), { recursive: true });
  // Several cards may record at once: one writer at a time. A write takes
  // milliseconds, so a lock older than 5s was left by a dead run.
  const lock = `${options.known}.lock`;
  const deadline = Date.now() + 20000;
  for (;;) {
    try {
      closeSync(openSync(lock, 'wx'));
      break;
    } catch {
      if (Date.now() > deadline) fail(1, `cannot lock ${options.known}`);
      try {
        if (Date.now() - statSync(lock).mtimeMs > 5000) unlinkSync(lock);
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
  const value = group.replace(/\\/g, '/');
  const root = (process.env.EXEPATH ?? '').replace(/\\/g, '/').replace(/\/(bin|usr\/bin|cmd)\/?$/, '');
  if (root && value.toLowerCase().startsWith(`${root.toLowerCase()}/`)) return value.slice(root.length);
  return value.replace(/^[A-Za-z]:\/(?:.*?\/)?Git(?=\/)/, '');
}

function awsCommand() {
  options.group = unmangle(options.group);
  if (!/^[\w./#-]+$/.test(options.group)) fail(2, `invalid log group: ${options.group} (if Git Bash rewrote it into a path, run from PowerShell)`);
  for (const name of ['profile', 'region']) {
    if (options[name] && !/^\w[\w-]*$/.test(options[name])) fail(2, `invalid ${name}: ${options[name]}`);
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
    // One argument with "=": a pattern can never be taken for another option.
    `--filter-pattern=${options.pattern ?? DEFAULT_PATTERN}`,
    ...(options.profile ? ['--profile', options.profile] : []),
    ...(options.region ? ['--region', options.region] : []), '--output', 'json'];
}

function fetchFromAws(command) {
  const result = spawnSync('aws', command, { encoding: 'utf8', maxBuffer: 1024 * 1024 * 1024, timeout: 300000 });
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

const LEVEL_NAMES = 'trace|debug|verbose|info|notice|warn|warning|error|err|fatal|crit|critical|alert|emerg|severe';
const LEVEL_PREFIX = new RegExp(`^\\s*\\[?(${LEVEL_NAMES})\\]?\\s*[:|-]\\s*`, 'i');
// Spring, Python logging...: the level is a word in capitals near the start.
const LEVEL_WORD = new RegExp(`(?:^|[\\s\\[|-])(${LEVEL_NAMES.toUpperCase()})(?=[\\s\\]:|-]|$)`);
const ERROR_LEVELS = /^(error|err|fatal|crit|critical|alert|emerg|severe)$/i;
const ERROR_WORDS = /(error|exception)\b|\b(unhandled|uncaught|traceback|panic|fatal|severe)/i;
const CRASH = /^(?:Uncaught |Unhandled )?[\w.$]*(?:Error|Exception|Rejection\w*)\b|^Traceback \(most recent|^panic:|^fatal error:/;
const levelOf = (text) => LEVEL_PREFIX.exec(text)?.[1] ?? LEVEL_WORD.exec(text.split('\n')[0].slice(0, 100))?.[1] ?? null;

// One raw message: a JSON entry (pino, bunyan, winston json) or plain text.
function eventFrom(raw) {
  if (raw.trimStart().startsWith('{')) {
    try {
      const { level, severity, time, timestamp, '@timestamp': at, msg, message, stack, err, pid, hostname, v, ...other } = JSON.parse(raw);
      if (level !== undefined || severity !== undefined || msg !== undefined || message !== undefined) {
        const details = Object.keys(other).length ? JSON.stringify(other) : '';
        return {
          time: toIso(time ?? timestamp ?? at ?? ''), level: level ?? severity ?? null, structured: true,
          text: [msg ?? message ?? '', stack ?? err?.stack ?? err?.message ?? '', details].filter(Boolean).join('\n') || raw,
        };
      }
    } catch { /* not JSON after all */ }
  }
  const match = TIMESTAMP.exec(raw);
  return match ? { time: toIso(match[1]), text: raw.slice(match[0].length) } : { text: raw };
}

// Returns { events: [{ time, stream, level, text }], more }.
function parse(content) {
  const trimmed = content.trim();
  if (!trimmed) return { events: [], more: false };
  if (trimmed.startsWith('{') && /"events"\s*:/.test(trimmed.slice(0, 200))) {
    const data = JSON.parse(trimmed);
    return {
      events: data.events.map((e) => {
        const event = eventFrom(e.message ?? '');
        return { ...event, time: event.time ?? toIso(e.timestamp), stream: e.logStreamName };
      }),
      more: Boolean(data.nextToken ?? data.NextToken),
    };
  }
  const lines = content.split(/\r?\n/);
  const stamped = TIMESTAMP.test(lines.find((line) => line.trim()) ?? '');
  const events = [];
  for (const line of lines) {
    if (!line.trim()) continue;
    const last = events.at(-1);
    const indented = /^\s/.test(line);
    let continues;
    if (stamped) {
      continues = !TIMESTAMP.test(line);
      // A crash dump printed straight to the output, after an ordinary line.
      if (continues && last && !indented && CRASH.test(line)) {
        const level = last.structured ? last.level : levelOf(last.text);
        if (level && !ERROR_LEVELS.test(String(level))) {
          events.push({ time: last.time, text: line });
          continue;
        }
      }
    } else {
      // The last line of a Python traceback is not indented.
      continues = indented || /^(at |Additional Info:|Caused by|Traceback|\})/.test(line) || Boolean(last?.traceback);
    }
    if (continues && last && !last.structured) {
      last.text += `\n${line}`;
      if (/^Traceback/.test(line)) last.traceback = true;
      else if (!indented) last.traceback = false;
    } else events.push(eventFrom(line));
  }
  return { events, more: false };
}

// --- filtering ---------------------------------------------------------------

function isError(event) {
  let { level } = event;
  if (!event.structured) {
    const prefix = LEVEL_PREFIX.exec(event.text);
    level = levelOf(event.text);
    if (prefix) event.text = event.text.slice(prefix[0].length);
  }
  if (typeof level === 'number') return level >= 50;
  if (level != null) return ERROR_LEVELS.test(String(level));
  return ERROR_WORDS.test(event.text);
}

// --- masking -----------------------------------------------------------------

const SECRET_KEY = /pass|pwd|senha|secret|token|api[_-]?key|credential|signature|session|cookie|authorization/i;
// Inside JSON only these keys keep their text: what a diagnosis needs.
const TECHNICAL_KEY = /^(error|err|errors|message|msg|code|name|type|stack|reason|cause|process|method|path|route|url|status|statusCode|level|errno|syscall|event|action|service|module|function|handler|job|queue|table|column|field|operation|sql|query|kind|state|env|version|command|attempts|detail|details)$/i;

function maskValue(value, key) {
  if (SECRET_KEY.test(key)) return '<secret>';
  if (Array.isArray(value)) return value.map((item) => maskValue(item, key));
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([name, item]) => [name, maskValue(item, name)]));
  }
  if (typeof value !== 'string') return value;
  if (/^\s*[{[]/.test(value)) {
    try {
      return JSON.stringify(maskValue(JSON.parse(value), key));
    } catch { /* plain text */ }
  }
  return TECHNICAL_KEY.test(key) ? value : '<str>';
}

// Replaces every JSON object found in the text by its masked form.
function maskJson(text) {
  let out = '';
  for (let i = 0; i < text.length;) {
    if (text[i] === '{') {
      let depth = 0;
      let inString = false;
      let end = -1;
      for (let j = i; j < text.length; j++) {
        const c = text[j];
        if (inString) {
          if (c === '\\') j++;
          else if (c === '"') inString = false;
        } else if (c === '"') inString = true;
        else if (c === '{') depth++;
        else if (c === '}' && --depth === 0) {
          end = j;
          break;
        }
      }
      if (end > i) {
        try {
          out += JSON.stringify(maskValue(JSON.parse(text.slice(i, end + 1)), ''));
          i = end + 1;
          continue;
        } catch { /* not JSON: copy as text */ }
      }
    }
    out += text[i++];
  }
  return out;
}

const SQL = /\b(insert|update|delete|select|values|where)\b/i;
const MASKS = [
  [/\b((?:proxy-)?authorization|(?:set-)?cookie|x-api-key|x-auth-token)\b(["']?\s*[:=]\s*).*/gi, '$1$2<secret>'],
  [/\b([a-z][a-z0-9+.-]*:\/\/)[^\s/]*@/gi, '$1<secret>@'],
  [/\beyJ[\w-]{5,}\.[\w-]{5,}\.[\w-]+/g, '<jwt>'],
  [/\b(?:AKIA|ASIA)[A-Z0-9]{16}\b/g, '<aws-key>'],
  [/\b(Bearer|Basic|Token|Digest)\s+[\w.~+/=-]{8,}/gi, '$1 <secret>'],
  [/((?:\\?["'])?[\w.-]*(?:pass|pwd|senha|secret|token|api[_-]?key|credential|signature|session)[\w.-]*(?<!Error|Exception)(?:\\?["'])?\s*[:=]\s*)(?!<)(\\?"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|[^,;&}\n]*)/gi, '$1<secret>'],
  [/([?&][\w.%[\]-]+=)[^&\s#"'<>]*/g, '$1<v>'],
  [/[\w.+-]+%40[\w.-]+/g, '<email>'],
  [/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/g, '<email>'],
  [/\b\d{3}\.?\d{3}\.?\d{3}-\d{2}\b/g, '<cpf>'],
  [/\b\d{2}\.?\d{3}\.?\d{3}\/\d{4}-\d{2}\b/g, '<cnpj>'],
  [/\b\d{1,2}\.\d{3}\.\d{3}-[\dxX]\b/g, '<rg>'],
  [/\b(?:\d{4}[ -]){3}\d{1,4}\b/g, '<card>'],
  [/(?:\+?55[\s-]?)?(?:\(?\b\d{2}\)?[\s-]?)?\b9?\d{4}[-\s]\d{4}\b/g, '<phone>'],
  [/\b\d{5}-\d{3}\b/g, '<cep>'],
  [/\b\d{2}\/\d{2}\/\d{4}\b/g, '<date>'],
  [/\b(?:\d{1,3}\.){3}\d{1,3}\b/g, '<ip>'],
  [/\b(?:[0-9a-f]{1,4}:){4,7}[0-9a-f]{1,4}\b/gi, '<ip>'],
  [/\b(parameters|params|bind|replacements)\b(["']?\s*[:=]\s*)\[[^\]\n]*\]/gi, '$1$2[<v>]'],
  [/\+?\b\d{10,}\b/g, '<digits>'],
  [/\b[0-9a-f]{32,}\b/gi, '<hex>'],
  [/\b[A-Za-z0-9+/_-]{40,}={0,2}/g, '<secret>'],
];
function mask(text) {
  const masked = MASKS.reduce((value, [pattern, replacement]) => value.replace(pattern, replacement), maskJson(text));
  // Values written into SQL are data of somebody; the statement itself stays.
  return masked.split('\n').map((line) => (SQL.test(line) ? line.replace(/'(?:[^'\\]|\\.|'')*'/g, "'<v>'") : line)).join('\n');
}

// --- grouping ----------------------------------------------------------------

const FRAME = /((?:[A-Za-z]:)?[\w@.\\/-]+\.(?:[cm]?[jt]sx?|py|rb|go|java|kt|php|cs)):(\d+)|File "([^"]+)", line (\d+)/g;
const LIBRARY = /node_modules|node:|internal\/|site-packages|\/vendor\/|\/usr\/lib/;
// Project frames, the failing one first.
function framesOf(text) {
  const frames = [];
  let innermostLast = false;
  for (const match of text.matchAll(FRAME)) {
    const file = match[1] ?? match[3];
    const frame = `${file}:${match[2] ?? match[4]}`;
    if (match[3]) innermostLast = true; // Python: "most recent call last"
    if (!LIBRARY.test(file) && !frames.includes(frame)) frames.push(frame);
  }
  return (innermostLast ? frames.reverse() : frames).slice(0, 5);
}

// What kind of failure it is: two errors under the same wrapper message
// ("job failed") are different errors.
const KIND = /\b[A-Z][A-Za-z]*(?:Error|Exception)\b|\bE(?:CONN[A-Z]+|TIMEDOUT|NOTFOUND|ADDRINUSE|PIPE|ACCES|PERM|NOENT|HOSTUNREACH|AI_AGAIN|MFILE|EXIST)\b/g;
function kindOf(text) {
  const kinds = text.match(KIND) ?? [];
  return (/Traceback|Caused by/.test(text) ? kinds.at(-1) : kinds[0]) ?? '';
}

// Same error, different ids: what varies becomes a placeholder.
const normalize = (value) => value
  .replace(/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi, '<uuid>')
  .replace(/\b[0-9a-f]{8,}\b/gi, '<hex>')
  .replace(/\b(?=[a-z]*\d)(?=\d*[a-z])[a-z\d]{6,}\b/gi, '<id>')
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
        .update([normalize(title), kindOf(text), normalize((frames[0] ?? '').replace(/:\d+$/, ''))].join('|'))
        .digest('hex').slice(0, 10);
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
    // Fixed, then seen again: a regression only if it happened after the fix.
    const back = entry?.state === 'resolvido' && (!group.last || !entry.updated || group.last > entry.updated);
    group.status = !entry ? 'new' : back ? 'regressed' : 'known';
    if (entry) Object.assign(group, { knownAs: entry.state, ...(entry.ref && { ref: entry.ref }) });
  }
  const countOf = (status) => all.filter((group) => group.status === status).length;
  // What needs attention first: a cut list must not hide a new error behind known noise.
  const rank = { regressed: 0, new: 1, known: 2 };
  const listed = [...all].sort((a, b) => rank[a.status] - rank[b.status]).slice(0, maxGroups);
  const summary = {
    events: total, errors, groups: all.length, new: countOf('new'), known: countOf('known'),
    regressed: countOf('regressed'), truncated: more || all.length > maxGroups, incomplete: more,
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
