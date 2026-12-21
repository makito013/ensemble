#!/usr/bin/env node
// docs-sync.mjs — the mechanical part of the documentation command: what a
// delivery changed and where the docs mention it, the guard that only
// documentation was edited, and the locked update of CONTEXTO.md.
// Deterministic, no LLM.
//
// Usage:
//   node docs-sync.mjs scan --code <working copy> --base <ref> [--head <ref>] [--card <card folder>]
//        --out <folder>
//        compares <base>...<head> (head: HEAD) and writes <out>/diff.patch and <out>/alvo.json:
//        changed files by kind, the project's documents with their headings, where a document
//        mentions a changed, renamed or removed file, environment variables and package.json
//        scripts that came or went, and the context suggestions found in the card.
//        Prints CODE= TESTS= DOCS_CHANGED= DOC_FILES= MENTIONS= STALE= UNDOCUMENTED=
//        SUGGESTIONS= WORK=yes|no (no: only tests or docs changed and nothing was suggested)
//   node docs-sync.mjs guard --code <working copy> --since <commit>
//        everything changed since <commit>, committed or not, must be documentation (not code,
//        not instructions for agents, no new import in .mdx), and every new relative link
//        outside code must point to a file that exists.
//        Prints CHANGED= and one DOC=<path> per file
//   node docs-sync.mjs context --file <CONTEXTO.md> --in <contexto.json> --ref <card reference>
//        [--date <AAAA-MM-DD>]
//        contexto.json: { edits: [{ section: 1..6, find, text }], log }. With `find` (text that
//        is in that section, word for word, once) the text replaces it; without, the text goes
//        to the end of the section. Adds the line to section 7. All or nothing, one writer at
//        a time; the same update run twice is applied once (ALREADY=yes). Prints EDITS= SECTIONS=
//
// Exit codes: 0 ok; 1 cannot read or write (git failed, file missing); 2 usage;
// 3 refused: something that is not documentation changed, a new link is
// broken, or the context edits do not apply (nothing is written; stderr says why).
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, readdirSync, renameSync, statSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, posix } from 'node:path';
import { withLock } from './json-registry.mjs';

const DOC_EXTENSION = /\.(md|mdx|markdown|rst|adoc)$/i;
const DOC_NAME = /^(readme|changelog|contributing|license|licence|authors|notice)(\.(txt|md|markdown|rst|adoc))?$/i;
// Markdown that an agent or a pipeline obeys is not documentation.
const AGENT_FILE = /(^|\/)(claude|agents|gemini|skill)\.md$|(^|\/)\.(claude|cursor|codex|gemini|agents|agents-shared|github)\//i;
const TEST_PATH = /(^|\/)(tests?|__tests__|specs?|e2e|fixtures)\//i;
const TEST_NAME = /(\.|_)(test|spec)\.[a-z0-9]+$|_test\.[a-z0-9]+$/i;
const SKIPPED = /(^|\/)(node_modules|vendor|dist|build|\.agents|\.agents-shared)\//;
const GENERIC_NAMES = /^(index|main|app|utils?|types?|helpers?|config|constants?|mod|lib|init|setup|package|__init__)\.[a-z0-9.]+$/i;
const ENV_USES = [/process\.env\.([A-Z][A-Z0-9_]{2,})/g, /process\.env\[['"]([A-Z][A-Z0-9_]{2,})['"]\]/g,
  /os\.environ(?:\.get)?[[(]\s*['"]([A-Z][A-Z0-9_]{2,})['"]/g, /getenv\(\s*['"]([A-Z][A-Z0-9_]{2,})['"]/g,
  /ENV\[['"]([A-Z][A-Z0-9_]{2,})['"]\]/g, /import\.meta\.env\.([A-Z][A-Z0-9_]{2,})/g];
const ENV_FILE = /(^|\/)\.env\.(example|sample|template|dist)$/;
const SECTIONS = ['visao geral', 'arquitetura', 'convencoes', 'decisoes', 'integracoes', 'areas sensiveis', 'log de atualizacoes'];
const SECRET_SHAPE = /AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY|\b(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|[spr]k_(live|test)_[A-Za-z0-9]{10,}|xox[abpr]-[A-Za-z0-9-]{10,})|\bBearer\s+[A-Za-z0-9._~+/-]{16,}|\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}|[a-z][a-z0-9+.-]*:\/\/[^\s/:@]+:[^\s/@]+@/i;
// NAME_WITH_SECRET_WORD = value: a value, not a description (it has a digit or is long).
const SECRET_ASSIGNMENT = /(password|passwd|senha|secret|token|api[_-]?key|access[_-]?key|private[_-]?key)[A-Za-z0-9_]*["'`]?\s*[:=]\s*["'`]?([^\s'"`<{$]{8,})/gi;
const hasSecret = (text) => SECRET_SHAPE.test(text) || [...String(text).matchAll(SECRET_ASSIGNMENT)].some((match) => /\d/.test(match[2]) || match[2].length >= 20);
const MAX_MENTIONS = 200;
const MAX_HEADINGS = 40;

const fail = (code, message) => {
  console.error(`docs-sync: ${message}`);
  process.exit(code);
};
const USAGE = 'usage: docs-sync.mjs scan|guard|context ... (see the header of this file)';

const [command, ...args] = process.argv.slice(2);
const options = {};
while (args.length) {
  const arg = args.shift();
  if (!/^--(code|base|head|card|out|since|file|in|ref|date)$/.test(arg)) fail(2, `unknown argument: ${arg}`);
  if (!args.length) fail(2, `${arg} needs a value`);
  if (options[arg.slice(2)] !== undefined) fail(2, `repeated option: ${arg}`);
  options[arg.slice(2)] = args.shift();
}
const need = (...names) => {
  for (const name of names) if (!options[name]) fail(2, `missing --${name}`);
};

const isDoc = (path) => !AGENT_FILE.test(path) && (DOC_EXTENSION.test(path) || DOC_NAME.test(basename(path)) || (/^docs?\//i.test(path) && /\.txt$/i.test(path)));
const isTest = (path) => TEST_PATH.test(path) || TEST_NAME.test(path);
const plain = (text) => String(text).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
const escaped = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const read = (file) => readFileSync(file, 'utf8').replace(/\r/g, '');

// Git output; `allowed` lists exit codes that are an answer, not a failure.
function git(parameters, allowed = [0]) {
  const result = spawnSync('git', ['-C', options.code, '-c', 'core.quotepath=false', ...parameters], { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 });
  if (result.error) fail(1, `cannot run git: ${result.error.message}`);
  if (!allowed.includes(result.status)) fail(1, `git ${parameters.slice(0, 2).join(' ')} failed: ${(result.stderr || '').trim().split('\n')[0]}`);
  return result.status === 0 ? result.stdout : null;
}
const lines = (text) => (text ?? '').split('\n').map((line) => line.replace(/\r$/, '')).filter(Boolean);

function suggestions(folder) {
  const found = [];
  if (!folder || !existsSync(folder)) return found;
  const card = join(folder, 'CARTAO.md');
  if (existsSync(card)) {
    for (const line of read(card).split('\n')) {
      if (/contexto sugerid/i.test(line)) found.push({ source: 'CARTAO.md', text: line.replace(/^\s*-\s*/, '').trim() });
    }
  }
  const walk = (dir) => {
    for (const entry of readdirSync(dir).sort()) {
      const full = join(dir, entry);
      if (statSync(full).isDirectory()) walk(full);
      else if (entry.endsWith('.md')) {
        const parts = read(full).split(/^(#{1,6} .*)$/m);
        for (let index = 1; index < parts.length; index += 2) {
          const text = (parts[index + 1] ?? '').trim();
          if (/contexto sugerid/i.test(parts[index]) && text && !/^(nenhuma|n\/a|-)\.?$/i.test(text)) found.push({ source: entry, text: text.slice(0, 800) });
        }
      }
    }
  };
  if (existsSync(join(folder, 'run'))) walk(join(folder, 'run'));
  return found;
}

function scan() {
  need('code', 'base', 'out');
  const head = options.head ?? 'HEAD';
  const range = `${options.base}...${head}`;
  const status = lines(git(['diff', '--name-status', '-M', range]));
  const diff = git(['diff', '-M', range]);
  const mergeBase = lines(git(['merge-base', options.base, head]))[0];

  const changed = { code: [], tests: [], docs: [] };
  for (const line of status) {
    const [state, first, second] = line.split('\t');
    const path = second ?? first;
    if (AGENT_FILE.test(path)) continue;
    const entry = { path, status: state[0], ...(second && { from: first }) };
    if (isDoc(path)) changed.docs.push(path);
    else if (isTest(path)) changed.tests.push(path);
    else changed.code.push(entry);
  }

  const docFiles = lines(git(['ls-tree', '-r', '--name-only', head])).filter((path) => isDoc(path) && !SKIPPED.test(path)).sort();
  const docs = docFiles.map((path) => {
    const text = (git(['show', `${head}:${path}`]) ?? '').replace(/\r/g, '');
    return { path, text: text.split('\n'), headings: [...text.matchAll(/^#{1,3} +(.+)$/gm)].map((match) => match[1].trim()).slice(0, MAX_HEADINGS) };
  });

  const mentions = [];
  const seen = new Set();
  const mention = (pattern, term, kind, about) => {
    for (const doc of docs) {
      doc.text.forEach((text, index) => {
        const key = `${doc.path}:${index}:${about}`;
        if (seen.has(key) || !pattern.test(text)) return;
        seen.add(key);
        mentions.push({ doc: doc.path, line: index + 1, text: text.trim().slice(0, 200), term, kind });
      });
    }
  };
  const word = (text) => new RegExp(`(^|[^A-Za-z0-9_/.-])${escaped(text)}($|[^A-Za-z0-9_-])`);
  for (const file of changed.code) {
    const targets = file.status === 'R' ? [[file.from, 'renamed']] : [[file.path, { D: 'removed', A: 'added' }[file.status] ?? 'changed']];
    for (const [path, kind] of targets) {
      if (kind === 'added') continue;
      mention(new RegExp(escaped(path)), path, kind, path);
      const name = basename(path);
      if (name.length >= 6 && !GENERIC_NAMES.test(name)) mention(word(name), name, kind, path);
    }
  }

  const env = { added: new Set(), removed: new Set() };
  let file = '';
  for (const line of (diff ?? '').split('\n')) {
    if (line.startsWith('+++ ') || line.startsWith('--- ')) {
      if (line.startsWith('+++ ')) file = line.slice(6);
      continue;
    }
    const side = line[0] === '+' ? env.added : line[0] === '-' ? env.removed : null;
    if (!side) continue;
    for (const pattern of ENV_USES) for (const match of line.matchAll(pattern)) side.add(match[1]);
    const declared = ENV_FILE.test(file) && line.slice(1).match(/^\s*#?\s*([A-Z][A-Z0-9_]{2,})=/);
    if (declared) side.add(declared[1]);
  }
  const only = (from, other) => [...from].filter((name) => !other.has(name)).sort();
  const envAdded = only(env.added, env.removed);
  const envRemoved = only(env.removed, env.added);

  const scripts = { added: [], removed: [] };
  for (const entry of changed.code.filter((item) => basename(item.path) === 'package.json')) {
    const at = (ref, path) => {
      try {
        return Object.keys(JSON.parse(git(['show', `${ref}:${path}`], [0, 128]) ?? '{}').scripts ?? {});
      } catch {
        return [];
      }
    };
    const before = entry.status === 'A' ? [] : at(mergeBase, entry.from ?? entry.path);
    const after = entry.status === 'D' ? [] : at(head, entry.path);
    scripts.added.push(...after.filter((name) => !before.includes(name)));
    scripts.removed.push(...before.filter((name) => !after.includes(name)));
  }
  const runs = (name) => new RegExp(`\\b(npm|pnpm|yarn|bun)( run)? ${escaped(name)}($|[^A-Za-z0-9_:-])`);
  const mentioned = (pattern) => docs.some((doc) => doc.text.some((text) => pattern.test(text)));
  const undocumented = { env: envAdded.filter((name) => !mentioned(word(name))), scripts: scripts.added.filter((name) => !mentioned(runs(name))) };
  for (const name of envRemoved) mention(word(name), name, 'env-removed', `env:${name}`);
  for (const name of scripts.removed) mention(runs(name), name, 'script-removed', `script:${name}`);

  const stale = mentions.filter((item) => item.kind !== 'changed').length;
  const suggested = suggestions(options.card);
  const work = changed.code.length > 0 || suggested.length > 0;
  const target = {
    base: mergeBase, head: lines(git(['rev-parse', head]))[0], changed,
    docs: docs.map(({ path, headings }) => ({ path, headings })),
    mentions: mentions.slice(0, MAX_MENTIONS), mentionsLeftOut: Math.max(0, mentions.length - MAX_MENTIONS),
    env: { added: envAdded, removed: envRemoved, undocumented: undocumented.env },
    scripts: { ...scripts, undocumented: undocumented.scripts },
    suggestions: suggested,
  };
  try {
    mkdirSync(options.out, { recursive: true });
    writeFileSync(join(options.out, 'diff.patch'), diff ?? '');
    writeFileSync(join(options.out, 'alvo.json'), `${JSON.stringify(target, null, 2)}\n`);
  } catch (error) {
    fail(1, error.message);
  }
  console.log([`CODE=${changed.code.length}`, `TESTS=${changed.tests.length}`, `DOCS_CHANGED=${changed.docs.length}`, `DOC_FILES=${docs.length}`,
    `MENTIONS=${mentions.length}`, `STALE=${stale}`, `UNDOCUMENTED=${undocumented.env.length + undocumented.scripts.length}`,
    `SUGGESTIONS=${suggested.length}`, `WORK=${work ? 'yes' : 'no'}`].join('\n'));
}

// Relative links of a document, leaving out what is inside code (a fenced block or `inline`).
function linksOf(text) {
  const found = new Set();
  let fenced = false;
  for (const line of text.split('\n')) {
    if (/^\s*(```|~~~)/.test(line)) {
      fenced = !fenced;
      continue;
    }
    if (fenced) continue;
    for (const [, link] of line.replace(/`[^`]*`/g, '').matchAll(/\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)/g)) {
      if (!/^([a-z][a-z0-9+.-]*:|\/\/|#)/i.test(link)) found.add(link);
    }
  }
  return found;
}

function guard() {
  need('code', 'since');
  // --no-renames: a code file renamed to a document shows up as a removed code file.
  const tracked = lines(git(['diff', '--name-only', '--no-renames', options.since]));
  const untracked = lines(git(['ls-files', '--others', '--exclude-standard']));
  const changed = [...new Set([...tracked, ...untracked])].sort();
  const problems = changed.filter((path) => !isDoc(path))
    .map((path) => (AGENT_FILE.test(path) ? `instructions for agents or automation, not documentation: ${path}` : `not documentation: ${path}`));
  for (const path of changed.filter(isDoc)) {
    const full = join(options.code, path);
    if (!existsSync(full)) continue;
    const now = read(full);
    const before = (git(['show', `${options.since}:${path}`], [0, 128]) ?? '').replace(/\r/g, '');
    const old = linksOf(before);
    for (const link of linksOf(now)) {
      if (old.has(link)) continue;
      let target = link.replace(/[#?].*$/, '');
      try {
        target = decodeURIComponent(target);
      } catch { /* kept as written */ }
      if (!target) continue;
      const resolved = target.startsWith('/') ? target.slice(1) : posix.join(posix.dirname(path), target);
      if (resolved.startsWith('..') || !existsSync(join(options.code, resolved))) problems.push(`broken link in ${path}: ${link}`);
    }
    if (/\.mdx$/i.test(path)) {
      const code = (text) => text.split('\n').filter((line) => /^\s*(import|export)\s/.test(line));
      const had = new Set(code(before));
      for (const line of code(now)) if (!had.has(line)) problems.push(`code in ${path}: ${line.trim().slice(0, 80)} (an .mdx page runs its imports and exports)`);
    }
  }
  if (problems.length) fail(3, `refused:\n- ${problems.join('\n- ')}`);
  console.log([`CHANGED=${changed.length}`, ...changed.map((path) => `DOC=${path}`)].join('\n'));
}

function context() {
  need('file', 'in', 'ref');
  const date = options.date ?? new Date().toISOString().slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) fail(2, '--date must be AAAA-MM-DD');
  if (!existsSync(options.file)) fail(1, `${options.file} not found: the project has no context file yet`);
  let input;
  try {
    input = JSON.parse(readFileSync(options.in, 'utf8'));
  } catch (error) {
    fail(3, `cannot read ${options.in}: ${error.message}`);
  }
  const edits = input?.edits;
  if (!Array.isArray(edits)) fail(3, 'invalid edits: "edits" must be a list');
  if (!edits.length) {
    console.log('EDITS=0\nSECTIONS=');
    return;
  }
  const log = typeof input.log === 'string' ? input.log.replace(/\s+/g, ' ').trim() : '';
  const errors = [];
  if (!log) errors.push('log is missing: one line saying what changed');
  edits.forEach((edit, index) => {
    if (!Number.isInteger(edit?.section) || edit.section < 1 || edit.section > 6) errors.push(`edits[${index}].section must be 1 to 6 (section 7 is written by this script)`);
    if (typeof edit?.text !== 'string' || !edit.text.trim()) errors.push(`edits[${index}].text is missing`);
    if (edit?.find !== undefined && (typeof edit.find !== 'string' || !edit.find.trim())) errors.push(`edits[${index}].find must be text copied from the section, or be left out`);
    if (hasSecret(`${edit?.text ?? ''}`)) errors.push(`edits[${index}].text looks like it carries a secret: describe where it lives, never its value`);
  });
  if (hasSecret(log)) errors.push('log looks like it carries a secret');
  if (errors.length) fail(3, `invalid edits:\n- ${errors.join('\n- ')}`);

  let touched = [];
  let refused = null;
  let already = false;
  const entry = ` — ${log} — origem: pipeline (${options.ref})`;
  try {
    withLock(options.file, () => {
      const text = read(options.file).split('\n');
      // The seven sections are headings of one level: a sub-heading is part of its section.
      const starts = [];
      let from = 0;
      let level = 0;
      for (const title of SECTIONS) {
        const at = text.findIndex((line, index) => {
          const marks = index >= from && line.match(/^(#{1,6}) /);
          return marks && (!level || marks[1].length === level) && plain(line).includes(title);
        });
        if (at < 0) break;
        level = text[at].match(/^#+/)[0].length;
        starts.push(at);
        from = at + 1;
      }
      if (starts.length !== SECTIONS.length) {
        refused = `${options.file} does not have the 7 sections in order (missing: "${SECTIONS[starts.length]}"): regenerate it before updating`;
        return;
      }
      // The same update run again (a crash before it was recorded) changes nothing.
      if (text.slice(starts[6]).some((line) => line.endsWith(entry))) {
        already = true;
        return;
      }
      const bodies = starts.slice(0, 6).map((start, index) => text.slice(start + 1, starts[index + 1]).join('\n'));
      const edited = new Set();
      for (const [index, edit] of edits.entries()) {
        const body = bodies[edit.section - 1];
        if (edit.find !== undefined) {
          const pieces = body.split(edit.find);
          if (pieces.length !== 2) {
            refused = `edits[${index}].find ${pieces.length === 1 ? 'is not in' : 'appears more than once in'} section ${edit.section}: copy the text word for word`;
            return;
          }
          bodies[edit.section - 1] = pieces.join(edit.text.trim());
        } else bodies[edit.section - 1] = `${body.replace(/\n+$/, '')}\n${edit.text.trim()}\n`;
        edited.add(edit.section);
      }
      const rebuilt = text.slice(0, starts[0]);
      bodies.forEach((body, index) => {
        const clean = edited.has(index + 1) ? body.replace(/^\n+/, '\n').replace(/\n*$/, '\n') : body;
        rebuilt.push(text[starts[index]], ...clean.split('\n'));
      });
      rebuilt.push(...text.slice(starts[6]));
      const content = `${rebuilt.join('\n').replace(/\n+$/, '')}\n- ${date}${entry}\n`;
      writeFileSync(`${options.file}.tmp`, content);
      renameSync(`${options.file}.tmp`, options.file);
      touched = [...edited].sort();
    });
  } catch (error) {
    fail(1, error.message);
  }
  if (already) {
    console.log('EDITS=0\nSECTIONS=\nALREADY=yes');
    return;
  }
  if (refused) fail(3, refused);
  console.log(`EDITS=${edits.length}\nSECTIONS=${touched.join(',')}`);
}

const commands = { scan, guard, context };
if (!Object.hasOwn(commands, command ?? '')) fail(2, USAGE);
commands[command]();
