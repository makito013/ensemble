#!/usr/bin/env node
// pr-feedback.mjs — what is still pending on a GitHub pull request: open review
// threads, review summaries, general comments and failed checks, each marked
// with who asked. Read-only. Deterministic, no LLM. Needs an authenticated gh.
//
// Usage: node pr-feedback.mjs <number> --out <file.json> [--repo <owner/name>]
//        node pr-feedback.mjs --from <graphql-response.json> --out <file.json>
//
// items[].trust: yes = owner, member or collaborator of the repository;
//   bot = suggestion to evaluate; no = third party, list it and never act on
//   it; ci = failed check.
// Replies written by the pipeline carry a hidden marker, because they usually
// come from the same account that reviews:
//   in a thread:      <!-- ajustar-pr -->
//   general comment:  <!-- ajustar-pr: <id>,<id> -->  (items it answers)
// Answered items leave the list; a thread comes back when somebody writes
// after the reply.
//
// Exit codes: 0 ok; 1 PR not found or gh failed; 2 usage.
import { readFileSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';

const fail = (code, message) => {
  console.error(`pr-feedback: ${message}`);
  process.exit(code);
};

const args = process.argv.slice(2);
const options = {};
let number = '';
while (args.length) {
  const arg = args.shift();
  if (['--out', '--repo', '--from'].includes(arg)) options[arg.slice(2)] = args.shift();
  else if (!number) number = arg;
  else fail(2, `unexpected argument: ${arg}`);
}
if (!options.out || (!options.from && !/^[1-9]\d*$/.test(number))) {
  fail(2, 'usage: pr-feedback.mjs <number> --out <file.json> [--repo <owner/name>]');
}

const PERSON = 'author { login __typename } authorAssociation body';
const QUERY = `query($owner: String!, $name: String!, $number: Int!) {
  viewer { login }
  repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    number url state isDraft headRefName baseRefName headRefOid isCrossRepository mergeable
    reviewThreads(first: 100) { pageInfo { hasNextPage } nodes {
      isResolved isOutdated path line originalLine
      comments(first: 100) { nodes { databaseId ${PERSON} } } } }
    reviews(last: 100) { nodes { databaseId state ${PERSON} } }
    comments(last: 100) { nodes { databaseId ${PERSON} } }
    commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
      __typename
      ... on CheckRun { name status conclusion detailsUrl }
      ... on StatusContext { context state targetUrl } } } } } } }
  } }
}`;

function gh(ghArgs) {
  const result = spawnSync('gh', ghArgs, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  if (result.error) fail(1, `cannot run gh: ${result.error.message}`);
  if (result.status !== 0 && !result.stdout.trim().startsWith('{')) fail(1, result.stderr.trim());
  return result.stdout;
}

function fetchPullRequest() {
  const repo = options.repo
    ?? gh(['repo', 'view', '--json', 'nameWithOwner', '--jq', '.nameWithOwner']).trim();
  const [owner, name] = repo.split('/');
  if (!owner || !name) fail(2, `invalid repository: ${repo}`);
  return gh(['api', 'graphql', '-f', `query=${QUERY}`, '-f', `owner=${owner}`, '-f', `name=${name}`,
    '-F', `number=${number}`]);
}

const response = JSON.parse(options.from ? readFileSync(options.from, 'utf8') : fetchPullRequest());
const pr = response.data?.repository?.pullRequest;
if (!pr) fail(1, response.errors?.map((e) => e.message).join('; ') || 'pull request not found');

const viewer = response.data.viewer?.login;
const MARKER = /<!-- ajustar-pr(?:: *([\d, ]+))? *-->/g;
const loginOf = (entry) => entry.author?.login ?? '(deleted)';
// Only markers written by our own account count: nobody else can hide an item.
const markersOf = (entry) => (loginOf(entry) === viewer ? [...(entry.body ?? '').matchAll(MARKER)] : []);
const trustOf = (entry) => {
  if (entry.author?.__typename === 'Bot') return 'bot';
  return ['OWNER', 'MEMBER', 'COLLABORATOR'].includes(entry.authorAssociation) ? 'yes' : 'no';
};

const items = [];
for (const thread of pr.reviewThreads.nodes) {
  const comments = thread.comments.nodes;
  if (thread.isResolved || !comments.length || markersOf(comments.at(-1)).length) continue;
  // Everything said since our last reply; a request from the repository wins
  // over whatever a bot or a third party wrote around it.
  const open = comments.slice(comments.findLastIndex((c) => markersOf(c).length) + 1);
  const request = ['yes', 'bot', 'no'].map((t) => open.findLast((c) => trustOf(c) === t)).find(Boolean);
  items.push({
    kind: 'thread', id: request.databaseId, replyTo: comments[0].databaseId, trust: trustOf(request),
    author: loginOf(request), path: thread.path, line: thread.line ?? thread.originalLine ?? null,
    outdated: thread.isOutdated, body: request.body,
    conversation: comments.map((c) => ({ author: loginOf(c), trust: trustOf(c), body: c.body })),
  });
}

const answered = new Set(pr.comments.nodes
  .flatMap((c) => markersOf(c).flatMap((m) => (m[1] ?? '').split(',')))
  .map((id) => Number(id.trim())).filter(Boolean));
const general = [
  ...pr.reviews.nodes.map((r) => ({ ...r, kind: 'review' })),
  ...pr.comments.nodes.map((c) => ({ ...c, kind: 'comment' })),
];
for (const entry of general) {
  if (!entry.body?.trim() || markersOf(entry).length || answered.has(entry.databaseId)) continue;
  items.push({
    kind: entry.kind, id: entry.databaseId, trust: trustOf(entry), author: loginOf(entry),
    ...(entry.state && { state: entry.state }), body: entry.body,
  });
}

const checks = pr.commits.nodes[0]?.commit.statusCheckRollup?.contexts.nodes ?? [];
const FAILED = ['FAILURE', 'ERROR', 'TIMED_OUT', 'CANCELLED', 'ACTION_REQUIRED', 'STARTUP_FAILURE'];
for (const check of checks) {
  const result = check.conclusion ?? check.state;
  if (!FAILED.includes(result)) continue;
  items.push({
    kind: 'check', id: check.name ?? check.context, trust: 'ci', state: result,
    url: check.detailsUrl ?? check.targetUrl,
  });
}
const pending = checks.filter((c) => (c.status ? c.status !== 'COMPLETED' : ['PENDING', 'EXPECTED'].includes(c.state)));

const { reviewThreads, reviews, comments, commits, ...info } = pr;
writeFileSync(options.out, `${JSON.stringify({ pr: info, items }, null, 2)}\n`);
const countOf = (trust) => items.filter((i) => i.trust === trust).length;
console.log([
  `PR=${pr.number}`, `URL=${pr.url}`, `STATE=${pr.state}`, `HEAD=${pr.headRefName}`,
  `BASE=${pr.baseRefName}`, `FORK=${pr.isCrossRepository ? 'yes' : 'no'}`, `MERGEABLE=${pr.mergeable}`,
  `TRUSTED=${countOf('yes')}`, `BOT=${countOf('bot')}`, `EXTERNAL=${countOf('no')}`,
  `CHECKS_FAILED=${countOf('ci')}`, `CHECKS_PENDING=${pending.length}`,
  `TRUNCATED=${reviewThreads.pageInfo?.hasNextPage ? 'yes' : 'no'}`,
].join('\n'));
