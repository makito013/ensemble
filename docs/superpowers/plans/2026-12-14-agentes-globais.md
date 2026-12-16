# Agentes globais — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every pipeline command runs in any folder without a per-project install; personas, flows, scripts and commands live once in `~/agentes-pipeline`, and only project data stays in `./.agents/`.

**Architecture:** Documents address pipeline files by the fixed global path and project data by the relative `.agents/` path. One script (`agent-local.sh`) is the single resolver for "which persona file do I read here" (global, local full copy, optional adjustment) and for session bootstrap. The installer links commands/skills into each engine's global location; a migration script converts the existing per-project installs.

**Tech Stack:** bash (Git Bash on Windows, macOS, Linux), PowerShell for `install.ps1`, git plumbing (`hash-object`, `cat-file`, `merge-file`), Markdown templates. Tests are `*.test.sh` discovered by `tests/run-all.sh`.

**Spec:** `docs/superpowers/specs/2026-12-14-agentes-globais-design.md`

## Global Constraints

- Global root is `~/agentes-pipeline` (`PIPELINE_HOME`); personas in `agentes/`, scripts in `agentes/scripts/`, commands in `commands/`.
- Project data (closed list): `CONTEXTO.md`, `TEAM.md`, `PIPELINE-STATE.md`, `.pipeline-run/`, `.pipeline-history/`, `DESIGN-STATE.md`, `.design-history/`, `design-system/`, `planos/`, `quadro/`, `.pr-reviews/`, `.aprendizados-candidatos.md`, `.aprendizados-globais-pendentes.md`, `ajustes/`, `.copias-locais.json` — all under `./.agents/`; plus `./.agents-shared/` and `./.agents-backups/`.
- No project data is ever deleted, moved or overwritten.
- A stale local copy never stops a task and never asks a question.
- `/orquestrador-atualizar` is the only thing that touches the network.
- No versioned file of a project is modified (`.gitignore`, `AGENTS.md`): ignore entries go to `.git/info/exclude`.
- Project data is resolved from the current directory only; never climb to a parent folder's `.agents/`.
- Code, identifiers, script output keys and commit messages in English; persona/command prose in Portuguese with correct accents.
- No mention of any AI tool or vendor as author in commits, PR, branch names.
- `commands/*.md` and `.claude/commands/*.md` stay byte-identical; Codex/Cursor dispatchers are generated, never hand-edited; `gemini/skills/` is hand-mirrored.
- `tests/custo.test.sh`: `ORQUESTRADOR.md` ≤ 3000 words. If the pointer to `LOCAL.md` does not fit after trimming, raise the cap to at most 3060 and the combined cap by the same delta, in the same commit, with the reason in the test comment.
- The 9 suites that already fail on Windows (listed in the previous plan, `2026-12-11-agentes-autonomos-fatia-1.md`) are not a criterion; no other suite may fail.

## Review Focus

1. A subagent receives a path with `~` and cannot open it — every dispatched path must be absolute. Test in Task 2 (`resolve` prints absolute paths) and Task 1 (structural test forbids `~/` inside the "prompt de disparo" examples that are meant to be literal).
2. A project nested inside another project (`RD_Station/` and `RD_Station/agents/`): running in the child must not read the parent's `.agents/`. Test in Task 2.
3. CRLF files on Windows: a local copy with CRLF and identical content must not be reported stale nor kept as a full copy by the migration. Tests in Tasks 2 and 5.
4. Project that is not a git repository, or is a git worktree (`.git` is a file): `init` must not fail and must write the exclude entry through `git rev-parse --git-path info/exclude` only when inside a work tree. Test in Task 2.
5. `~/agentes-pipeline` missing or not a git repository: `init`/`resolve` still work for reading (resolve needs no git); `refresh` and the update command fail with a clear message and exit code, never a stack of git errors. Tests in Tasks 2 and 4.

---

### Task 1: Global path convention across the templates

**Files:**
- Create: `scripts/rewrite-pipeline-paths.sh`, `tests/global-paths.test.sh`
- Modify: every `agentes/*.md`, `commands/*.md`, `.claude/commands/*.md` (mirror), `gemini/skills/*/SKILL.md`, `skills/coding-standards/SKILL.md`, `scripts/gen-command-dispatchers.sh` and the regenerated `codex/skills/**`, `cursor/skills/**`
- Modify tests that assert the old paths (grep for `'.agents/` inside `tests/*.test.sh`, `commands/*.test.sh`)

**Interfaces:**
- Produces: `scripts/rewrite-pipeline-paths.sh <file>...` — rewrites in place, idempotent, LF/CRLF preserved. Mapping (the only definition, reused by Task 5):
  - `.agents/<NAME>.md` → `~/agentes-pipeline/agentes/<NAME>.md` for every NAME that exists as `agentes/<NAME>.md` in the global repo (list computed from the repo at run time, not hard-coded) **except** the data names `CONTEXTO.md`, `TEAM.md`, `PIPELINE-STATE.md`, `DESIGN-STATE.md`
  - `.agents/scripts/` → `~/agentes-pipeline/agentes/scripts/`
  - `.claude/commands/<name>.md` → `~/agentes-pipeline/commands/<name>.md` for every `<name>` in `commands/`
  - nothing else changes (`.agents/.pipeline-run/`, `.agents/quadro/`, … stay)
- Produces: `--check` flag: exit 1 and list `file:line` when any mapped pattern is still present.

- [ ] **Step 1: Write `tests/global-paths.test.sh`** — asserts (a) `rewrite-pipeline-paths.sh --check` passes on `agentes/ commands/ .claude/commands/ gemini/skills codex/skills cursor/skills skills/`; (b) on a temp file, `.agents/DEV.md`, `.agents/scripts/board.sh`, `.claude/commands/orquestrador.md` are rewritten and `.agents/CONTEXTO.md`, `.agents/.pipeline-run/00-demanda.md`, `.agents/quadro/tarefas/` are not; (c) running twice gives the same bytes; (d) a CRLF file stays CRLF.
- [ ] **Step 2: Run it** — `bash tests/global-paths.test.sh` → FAIL (script missing).
- [ ] **Step 3: Implement the script**, run it over the directories of (a), then regenerate dispatchers after changing `gen-command-dispatchers.sh` to point at `~/agentes-pipeline/commands/<name>.md`. Keep only content changes in generated files (restore line-ending-only rewrites, as in the previous slice).
- [ ] **Step 4: Fix by hand what the mapping cannot decide**: sentences that use `.agents/PIPELINE.md` as the "is it installed" marker, "Script ausente → instalação antiga: sugira `/init-project --update`" in `commands/orquestrador-quadro.md` and `commands/orquestrador-status.md` (remove the suggestion: the script is global), and the Gemini mentions of `.agents/skills/` as an install location.
- [ ] **Step 5: Update the existing tests that grep the old paths; run `bash tests/run-all.sh`** → only the 9 known failures.
- [ ] **Step 6: Commit** — `refactor: address pipeline files by the global path`.

### Task 2: `agent-local.sh` — bootstrap, resolver, local copies and adjustments

**Files:**
- Create: `agentes/scripts/agent-local.sh`, `tests/agent-local.test.sh`, `agentes/LOCAL.md`
- Modify: `agentes/ORQUESTRADOR.md` (pointer only), `agentes/PIPELINE.md` (on-demand list), `agentes/APRENDIZADOS.md` (project-scope rules go to `.agents/ajustes/<PERSONA>.md`), `agentes/AUTONOMO.md`, every `commands/*.md` that dispatches subagents (+ mirror), `gemini/skills/orquestrador/SKILL.md` and the other Gemini command skills, `tests/custo.test.sh` only if the cap must rise, `tests/engine-parity.test.sh` (`DOC_ONLY += LOCAL`)

**Interfaces:**
- Consumes: global root = directory two levels above the script (`agentes/scripts/` → repo root), resolved with `pwd -P`; overridable by env `AGENTES_PIPELINE_HOME` (used by tests).
- Produces — all run from the project directory, all without network, output is `KEY=value` lines:
  - `init` → creates `./.agents/` if missing; when inside a git work tree and `.agents/` is not ignored, appends `.agents/` to the path given by `git rev-parse --git-path info/exclude`; prints `GLOBAL=<abs>`, `LEGACY=yes|no` (yes when `.agents/.init-manifest.json` exists, or `.agents/PIPELINE.md` exists and is not registered), and one `STALE=<NAME>` per stale registered copy. Exit 0.
  - `resolve <NAME>` (NAME without `.md`, e.g. `TL`) → `PERSONA=<abs>`, `AJUSTE=<abs or empty>`, `ORIGEM=global|local`, `DESATUALIZADA=sim|nao`. Exit 4 when NAME exists neither globally nor as a registered copy.
  - `status` → one line per registered copy and per adjustment: `<NAME> copia em-dia|desatualizada|base-desconhecida` / `<NAME> ajuste`.
  - `copy <NAME>` → copies the global file to `.agents/<NAME>.md`, registers `base` = `git hash-object` of the global file. Exit 5 if the file already exists.
  - `adjust <NAME>` → creates `.agents/ajustes/<NAME>.md` with the standard header (`# Ajustes de <NAME> neste projeto`, `## Regras`, `## Aprendizados`). No-op if it exists.
  - `refresh [<NAME>]` → three-way merge (`git merge-file -p local base global`, base from `git -C <GLOBAL> cat-file -p <blob>`). Clean: writes the copy, updates `base`, prints `REFRESHED=<NAME>`. Already current: `CURRENT=<NAME>`. Conflict, null base or unrecoverable blob: leaves the copy untouched, writes `.agents/<NAME>.md.new` with the current global, prints `CONFLICT=<NAME>`, exit 3 after processing all names.
  - `ensure-ignored <path>` → the exclude logic of `init` for another path (used for `.agents-backups/`).
- Registry: `.agents/.copias-locais.json`, format in the spec; `"base"` written on a single line per entry so bash can read it with grep+sed (same convention as `ai-targets.json`).
- Staleness compares content with CR stripped: `base` blob is computed over the CR-stripped global file, and "current" likewise.
- `LOCAL.md` documents: the two path types, the absolute-path rule, `init` at session start, `resolve` before every dispatch and before the main session reads a flow document, adjustment precedence, the stale warning sentence (exact text from the spec, once per copy per run, never a question), the autonomous variant (free text before `STATUS=`), the legacy one-line notice, and the Antigravity rule (adjustment → stage skill also reads the adjustment file; registered full copy → dispatch by file instead of skill).
- `AUTONOMO.md`: remove "projeto sem `.agents/`" from the `ENTRADA_INSUFICIENTE` row; add the stale-warning placement.

- [ ] **Step 1: Write `tests/agent-local.test.sh`** with a fake global repo (`git init` in a temp dir, `agentes/TL.md`, `agentes/DEV.md`, `AGENTES_PIPELINE_HOME` pointing at it). Assertions: `resolve TL` in an empty project → `ORIGEM=global`, absolute `PERSONA`, empty `AJUSTE`; after `adjust TL` → `AJUSTE` absolute and existing; after `copy TL` → `ORIGEM=local`, `DESATUALIZADA=nao`; commit a change to global `TL.md` → `DESATUALIZADA=sim` and `init` prints `STALE=TL`; `refresh TL` with a non-overlapping local edit → `REFRESHED=TL`, local edit and global change both present, `DESATUALIZADA=nao`; overlapping edit → `CONFLICT=TL`, copy unchanged byte for byte, `.new` equals global, exit 3; `"base": null` → `status` says `base-desconhecida`, `refresh` → conflict path; unregistered `.agents/DEV.md` → `resolve DEV` is `ORIGEM=global` and `init` prints `LEGACY=yes` when `.agents/PIPELINE.md` is also present; CRLF copy of an identical file → `DESATUALIZADA=nao`; nested project (parent has `.agents/TL.md` registered, child has none) → child resolves global; `init` in a non-git folder exits 0 and creates `.agents/`; `init` in a git repo adds `.agents/` to `info/exclude` once (second run adds nothing) and leaves `.gitignore` untouched; `init` in a linked worktree writes to the path `git rev-parse --git-path info/exclude` reports; `resolve NOPE` exits 4; `refresh` with `AGENTES_PIPELINE_HOME` not a git repo exits non-zero with a one-line message containing `git`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement `agent-local.sh`.** Reuse `create_exclusive`-style noclobber writes when updating the registry (parallel cards may run `init` at once).
- [ ] **Step 4: Run** → PASS on Windows; then the same suite in WSL (`wsl -d Ubuntu-20.04`) → PASS.
- [ ] **Step 5: Write `LOCAL.md` and wire the documents** listed above. In `ORQUESTRADOR.md` add one table row to the on-demand table and one sentence in the dispatch mechanics; nothing else.
- [ ] **Step 6: Extend `tests/autonomo.test.sh` and add doc checks to `tests/agent-local.test.sh`**: `LOCAL.md` contains the exact warning sentence, every `commands/*.md` that mentions `Agent`/subagent dispatch mentions `agent-local.sh`, `AUTONOMO.md` no longer contains `projeto sem`.
- [ ] **Step 7: `bash tests/run-all.sh`** → only the 9 known failures. **Commit** — `feat: resolve personas globally with local adjustments and copies`.

### Task 3: Global install for the four engines

**Files:**
- Modify: `install.sh`, `install.ps1`, `install.test.sh` (and the PowerShell test if one exists), `scripts/gen-command-dispatchers.sh` (if not finished in Task 1), `README.md` install section
- Create: `scripts/gen-claude-bridges.sh`, `tests/claude-bridges.test.sh`

**Interfaces:**
- Produces: `scripts/gen-claude-bridges.sh <commands-dir> <dest-commands-dir>` — for each `<name>.md`: try a file symlink to the source; if the link cannot be created or does not resolve, write a bridge: the source frontmatter verbatim, then a body whose first line is `<!-- agentes-pipeline:bridge -->` and which tells the agent to read `~/agentes-pipeline/commands/<name>.md` in full and follow it with `$ARGUMENTS`. Never overwrites a destination that is neither a link into the global repo nor a file carrying the marker: prints `SKIPPED=<name>` and continues. Prints `LINKED=<n> BRIDGED=<n> SKIPPED=<n>`. `--force-bridge` for tests.
- `install.sh` / `install.ps1` add, per run: commands via the script above into `<TARGET>/commands/`; `<TARGET>/skills/coding-standards` link; for `codex`/`cursor` in ai-targets, one directory link per skill of `codex/skills/*` → `~/.codex/skills/`, `cursor/skills/*` → `~/.cursor/skills/`; for `codex`, `agents-md-block.sh apply ~/.codex/AGENTS.md codex/AGENTS-block.md`; for `antigravity`, one directory link per `gemini/skills/*` into the engine's global skills directory.
- Antigravity global directory: verify in the engine's own documentation before coding (this machine has `~/.gemini/antigravity/` and `~/.gemini/config/`; do not guess from folder names). If there is none, the installer prints that Antigravity stays per project and `init-project --ai antigravity` keeps `copy-skills`.

- [ ] **Step 1: Write `tests/claude-bridges.test.sh`**: link mode creates links that resolve; `--force-bridge` writes files with the marker and the same `description:` line as the source; a pre-existing user command with the same name is left byte-identical and reported `SKIPPED`; second run is a no-op; a bridge is replaced by a link when linking becomes possible.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** the script and the installer changes (both shells, same behavior).
- [ ] **Step 4: Extend `install.test.sh`** with a fake `$HOME`: after `install.sh --target <fake>/.claude --ai claude,codex,cursor`, `<fake>/.claude/commands/orquestrador.md` exists, `<fake>/.codex/skills/orquestrador/SKILL.md` exists, `<fake>/.codex/AGENTS.md` has exactly one block, and a second run changes nothing.
- [ ] **Step 5: Run the suites; commit** — `feat(install): install commands and skills globally per engine`.

### Task 4: `/orquestrador-atualizar`

**Files:**
- Create: `scripts/update-global.sh`, `tests/update-global.test.sh`, `commands/orquestrador-atualizar.md`, `.claude/commands/orquestrador-atualizar.md`, `gemini/skills/orquestrador-atualizar/SKILL.md`, generated `codex/skills/orquestrador-atualizar/**`, `cursor/skills/orquestrador-atualizar/SKILL.md`
- Modify: `README.md`, `AGENTS.md` (command list), `tests/engine-parity.test.sh` / `tests/mirror-parity.test.sh` lists if they enumerate commands

**Interfaces:**
- Consumes: `agent-local.sh refresh`, `agent-local.sh status`.
- Produces: `scripts/update-global.sh` → in the global repo: not a git repo → `ERROR=not-a-git-repo`, exit 2; dirty tree → `SKIPPED=dirty`, exit 0; current branch ≠ remote default branch (`git symbolic-ref refs/remotes/origin/HEAD`, fallback `main`) → `SKIPPED=branch <name>`, exit 0; otherwise `git fetch` + `git merge --ff-only`, prints `FROM=<short sha>`, `TO=<short sha>`, `CHANGED=<n>` and one `FILE=<path>` per changed file under `agentes/` or `commands/`, plus `REINSTALL=yes` when a file under `commands/` was added or had its frontmatter changed. Fetch failure → `ERROR=fetch`, exit 2, repo untouched.
- Command body: no argument → run the script, report, then `agent-local.sh status` for the current project and list stale copies; argument `<PERSONA>` or `--todas` → `agent-local.sh refresh`, report each `REFRESHED`/`CURRENT`/`CONFLICT` and, for conflicts, the `.new` path and what to compare. Description for Gemini mirror must contain `prefixo explícito "orquestrador-atualizar`.

- [ ] **Step 1: Write `tests/update-global.test.sh`** with a bare "remote" and a clone in temp dirs: fast-forward case prints `FROM/TO/CHANGED`; dirty clone → `SKIPPED=dirty` and HEAD unchanged; other branch → `SKIPPED=branch`; unreachable remote → exit 2 and HEAD unchanged; new command file upstream → `REINSTALL=yes`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** script, command, mirrors, regenerate dispatchers.
- [ ] **Step 4: Run the suites; commit** — `feat: update command for the global install and local copies`.

### Task 5: Migration of existing installs and the new `init-project`

**Files:**
- Create: `scripts/migrate-project.sh`, `tests/migrate-project.test.sh`
- Modify: `claude/skills/init-project/SKILL.md`, `codex/skills/init-project/**`, `cursor/skills/init-project/**`, `tests/init-project-agents.test.sh`, `scripts/init-manifest-diff.sh` (keep `backup` and `copy-skills`; `install`/`apply`/`generate`/`restore-learnings` are removed together with their tests once nothing references them)

**Interfaces:**
- Consumes: `rewrite-pipeline-paths.sh` (Task 1), `agent-local.sh ensure-ignored` and the registry format (Task 2), `init-manifest-diff.sh backup`.
- Produces: `scripts/migrate-project.sh <project-dir> [--dry-run]`, steps exactly as section 6 of the spec. Output: one line per decision (`REMOVE <path>`, `TO_ADJUST <path>`, `KEEP_LOCAL <path> base=<blob|null>`, `SKIP_TRACKED <path>`) and the totals `REMOVED= TO_ADJUST= KEPT_LOCAL= SKIPPED_TRACKED= BACKUP=`. `--dry-run` prints the same lines and changes nothing (no backup either). Exit 0; exit 2 when the project has both `agentes/PIPELINE.md` and `.agents/PIPELINE.md` (existing ambiguity rule) unless it is the global repo itself; exit 0 with `NOTHING_TO_MIGRATE` when there is no old install.
- Base identification: candidates are every historical blob of `agentes/<NAME>.md` in the global repo (`git log --format=%H -- <path>` → `<commit>:<path>`), compared CR-stripped. Identical to any → remove. Otherwise pick the candidate with the fewest differing lines; if the local file is that candidate plus pure additions → adjustment with the added lines; else keep as copy with that blob as `base`, or `null` when the closest candidate differs in more than half of its lines.
- "Tracked" means `git ls-files --error-unmatch <path>` succeeds in the project's repository.
- The global repo itself (`<project-dir>` resolves to the global root): only `.agents/` is migrated; `.claude/commands/` is the versioned mirror and is never removed.
- `init-project` SKILL: becomes "migrate or nothing". Runs `migrate-project.sh --dry-run`, shows the summary, runs it for real, reports. No old install → says `/orquestrador` already works. `--ai <list>` keeps the per-project adapters only on explicit request.

- [ ] **Step 1: Write `tests/migrate-project.test.sh`** building a fake global repo with two commits of `agentes/TL.md` and a fake project with: `TL.md` equal to the old commit (CRLF) → removed; `DEV.md` = current + 2 appended lines → `ajustes/DEV.md` holds exactly those lines, copy removed; `QA.md` with a modified line → kept, registered, internal `.agents/scripts/` path rewritten; `CONTEXTO.md`, `quadro/`, `PIPELINE-STATE.md`, `planos/x.md` byte-identical afterwards; `.claude/commands/orquestrador.md` untracked → removed; a tracked `.claude/commands/orquestrador-pr.md` → still there and listed `SKIP_TRACKED`; a user command `.claude/commands/mine.md` → untouched; `AGENTS.md` and `.gitignore` byte-identical; backup directory contains the removed files; `--dry-run` leaves the tree byte-identical (compare a recursive checksum before/after); second real run prints `NOTHING_TO_MIGRATE`; Gemini skill with a local `## Aprendizados` line → line present in `ajustes/<PERSONA>.md`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Rewrite the `init-project` skill and its mirrors/tests.**
- [ ] **Step 5: `bash tests/run-all.sh`** → only known failures (some of the 9 belong to scripts removed here; update the known list in this plan's final note). **Commit** — `feat: migrate per-project installs to the global layout`.

### Task 6: Documentation and whole-branch verification

**Files:**
- Modify: `README.md`, `AGENTS.md`, `codex/AGENTS-block.md`, `gemini/README.md`

- [ ] **Step 1: Rewrite the install/usage/update sections** for the new model (global, no per-project install, adjustment × full copy, `/orquestrador-atualizar`, migration, what stays per project). Keep the counts the tests assert in sync.
- [ ] **Step 2: Full suite on Windows and in WSL**; `rewrite-pipeline-paths.sh --check`; `gen-command-dispatchers.sh` check mode; mirror parity.
- [ ] **Step 3: Independent review of the whole branch** (fresh reviewer, given the spec and the diff, not the conclusions). Fix what is confirmed.
- [ ] **Step 4: Commit, push, open the PR** against `main` (stacked on PR #9: say so in the description; no tool attribution).

### Task 7: Roll out on this machine (execution, not code)

- [ ] **Step 1:** Run the installer for the four Claude profiles (`~/.claude`, `~/.claude-podesubir`, `~/.claude-podesubir-2`, `~/.claude-work`) with the current ai-targets; record `LINKED/BRIDGED/SKIPPED` per profile.
- [ ] **Step 2:** `migrate-project.sh --dry-run` over the 30 installs found under `D:/projetos` (list in the conversation log of 2026-12-11); read every `KEEP_LOCAL` and `SKIP_TRACKED` line before going on.
- [ ] **Step 3:** Run the migration for real, project by project; after each, `agent-local.sh init` and `resolve ORQUESTRADOR` must succeed and `git status` must show no new change in tracked files.
- [ ] **Step 4:** Report to the user: per project, what was removed, what became an adjustment, what stayed as a full copy, and the leftovers they may remove by hand (`AGENTS.md` block, `.gitignore` entries).
