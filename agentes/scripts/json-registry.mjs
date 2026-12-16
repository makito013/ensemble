// json-registry.mjs — small JSON file shared by runs that may be simultaneous.
// Used by log-digest.mjs and council.mjs. Throws Error with a clear message.
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, renameSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export function readRegistry(file) {
  if (!file || !existsSync(file)) return {};
  let data = null;
  try {
    data = JSON.parse(readFileSync(file, 'utf8'));
  } catch { /* reported below */ }
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error(`invalid registry ${file}: fix or remove it`);
  return data;
}

// Reads, lets `change` edit the object, and replaces the file. One writer at a
// time; a write takes milliseconds, so a lock older than 5s was left by a dead run.
export function updateRegistry(file, change) {
  mkdirSync(dirname(file), { recursive: true });
  const lock = `${file}.lock`;
  const deadline = Date.now() + 20000;
  for (;;) {
    try {
      closeSync(openSync(lock, 'wx'));
      break;
    } catch {
      if (Date.now() > deadline) throw new Error(`cannot lock ${file}`);
      try {
        if (Date.now() - statSync(lock).mtimeMs > 5000) unlinkSync(lock);
      } catch { /* released meanwhile */ }
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50 + Math.random() * 50);
    }
  }
  try {
    const data = readRegistry(file);
    change(data);
    writeFileSync(`${file}.tmp`, `${JSON.stringify(data, null, 2)}\n`);
    renameSync(`${file}.tmp`, file);
  } finally {
    unlinkSync(lock);
  }
}
