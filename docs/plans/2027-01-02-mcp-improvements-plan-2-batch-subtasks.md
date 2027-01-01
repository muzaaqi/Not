# MCP Improvements Plan 2 (Batch Subtasks on `create_task`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Allow `create_task` on the Not MCP server to optionally create up to 20 subtasks in the same atomic transaction, with idempotency, dry-run validation, and compact subtask responses.

**Architecture:** Extend `CreateTaskInputSchema` and the `create_task` MCP tool handler in `apps/api/src/mcp/write-tools.ts` with an optional `subtasks` array (max 20 items). Reuse `services.createTask` and `services.recordActivity` inside the existing `executeIdempotentWrite` transaction so any failure rolls back the parent task and all subtasks together, push notifications coalesce into one summary, and no database schema migration is required.

**Tech Stack:** Bun, TypeScript (strict), ElysiaJS 2 RC, Zod 4, Drizzle ORM 1.0 RC, `@modelcontextprotocol/server`, `bun test`, Biome.

**Spec:** Discussion & user confirmation for Item 8 (Plan 2): optional `subtasks: [...]` (max 20) on `create_task`, single atomic transaction, `idempotency_key` covering the entire batch, `dry_run` validating all items, compact subtask response (`id`, `version`, `title`). Item 13 (MCP `restore` tool) and Item 7 (global `verbose`) remain deferred.

## Global Constraints

- Zero code comments, zero AI attribution, zero emojis in source code, commits, and docs (`AGENTS.md`).
- Chat in Bahasa Indonesia; all code, identifiers, commit messages, and documentation in English (en-US).
- Wire format is `snake_case`; Zod 4 is the sole validation library in `apps/api`.
- Every agent write is attributed (`created_by = 'agent'`, `agent_activity_log` entry per created record).
- No nested subtasks (subtasks are strictly 1 level deep).
- No database migration, no OpenAPI/Dart client changes, and no mobile changes in this plan.
- Quality gates: `bun run --cwd apps/api typecheck`, `bun test --cwd apps/api`, `bunx biome check .`, `bun run --cwd apps/api build:worker`.

## Review Focus

1. **Nested subtask attempt (`parent_id` + `subtasks` together):** Reject with `ConflictError('Subtasks cannot have nested subtasks')` in both `dry_run: true` and execute paths before inserting anything.
2. **Idempotency payload mismatch on `subtasks`:** Reusing an `idempotency_key` with a different `subtasks` array (or adding/removing a subtask) must fail with `ConflictError` because `subtasks` is included in `requestPayload`.
3. **Mid-batch failure atomicity:** If creating the N-th subtask throws inside the transaction, the entire transaction rolls back (parent task, earlier subtasks, activity logs, and queued realtime/push events are not committed or dispatched).
4. **Max 20 subtask limit and empty array:** More than 20 subtasks must fail schema validation; `subtasks: []` or `subtasks: undefined` must preserve the existing `{ task }` response shape without an empty `subtasks` key.
5. **Archived project & project-scope enforcement:** Project-scoped keys targeting a foreign/out-of-scope project return `Not found`; archived projects fail in both `dry_run` and execute without partial writes.

---

### Task 1: Add optional `subtasks` batch creation to `create_task`

**Files:**

- Modify: `apps/api/src/mcp/write-tools.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Consumes: `services.createTask`, `services.recordActivity`, `executeIdempotentWrite`, `toBoundedTaskOutput`, `ConflictError` in `apps/api/src/mcp/write-tools.ts`.
- Produces:
  - Constant `MAX_BATCH_CREATE_SUBTASKS = 20`.
  - Schema `CreateSubtaskInputSchema = z.object({ title: z.string().trim().min(1).max(200), description: z.string().trim().max(10_000).optional(), status: TaskStatusSchema.optional(), color: NullableCardColorInputSchema })`.
  - `CreateTaskInputSchema` extended with `subtasks: z.array(CreateSubtaskInputSchema).max(MAX_BATCH_CREATE_SUBTASKS).optional()`.
  - Compact subtask output helper `toCompactSubtaskOutput(task: Task): { id: string; version: number; title: string }`.
  - `create_task` execute return: `{ task }` when `subtasks` is omitted/empty; `{ task, subtasks }` when `subtasks` has 1–20 items (each subtask mapped via `args.verbose ? subtask : toCompactSubtaskOutput(subtask)`).
  - `create_task` dry-run preview includes `subtask_count: args.subtasks?.length ?? 0` (and `subtasks` summary when non-empty).

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/write-tools.test.ts`**

Add a `describe('create_task batch subtasks (Plan 2)')` block covering:

1. Creates parent task and 2 subtasks atomically in one transaction, returning compact `{ id, version, title }` for each subtask by default (and full subtask objects when `verbose: true`), recording `create_task` activity for parent and each subtask, and coalescing push notification `count` to `3`.
2. Rejects combining `parent_id` and non-empty `subtasks` in both `dry_run: true` and execute paths with an error (`Subtasks cannot have nested subtasks`).
3. Includes `subtasks` in `requestPayload` so reusing `idempotency_key` with different `subtasks` fails with an error.
4. Returns `subtask_count` in `dry_run: true` preview without calling `createTask`.
5. Leaves response shape as `{ task }` (no `subtasks` key) when `subtasks` is omitted or empty, and rejects >20 subtasks via schema validation.
6. Rolls back without dispatching push notifications when a subtask creation throws mid-batch.

- [ ] **Step 2: Run the new tests to verify they fail**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts`
Expected: FAIL (missing `subtasks` handling / schema).

- [ ] **Step 3: Implement `subtasks` batch support in `apps/api/src/mcp/write-tools.ts`**

- Add `MAX_BATCH_CREATE_SUBTASKS = 20`, `CreateSubtaskInputSchema`, and `toCompactSubtaskOutput(task: Task)`.
- Add `subtasks: z.array(CreateSubtaskInputSchema).max(MAX_BATCH_CREATE_SUBTASKS).optional()` to `CreateTaskInputSchema`.
- Update `create_task` tool description to mention optional `subtasks` (max 20, atomic, compact `{ id, version, title }`).
- Validate `if (args.parent_id && args.subtasks && args.subtasks.length > 0) throw new ConflictError('Subtasks cannot have nested subtasks')` before `executeIdempotentWrite` (covers both `dry_run` and execute).
- Include `subtasks: args.subtasks` in `requestPayload`.
- In `validateDryRun`, include `subtask_count: args.subtasks?.length ?? 0` (and when non-empty, `subtasks: args.subtasks.map((item) => ({ title: item.title, status: item.status ?? 'todo', color: item.color ?? null }))`).
- In `execute`, after creating the parent `task` and recording its activity, loop over `args.subtasks ?? []`, call `services.createTask(transaction, actor.userId, args.project_id, { title, description, status, color, parent_id: task.id }, actor)` and `services.recordActivity(...)` for each subtask.
- Return `{ task: args.verbose ? task : toBoundedTaskOutput(task), ...(createdSubtasks.length > 0 ? { subtasks: createdSubtasks.map((subtask) => (args.verbose ? subtask : toCompactSubtaskOutput(subtask))) } : {}) }`.

- [ ] **Step 4: Run API tests, typecheck, Biome, and worker build**

Run:

```powershell
bun run --cwd apps/api typecheck; if ($LASTEXITCODE -eq 0) { bun test --cwd apps/api }; if ($LASTEXITCODE -eq 0) { bun run --cwd apps/api build:worker }; if ($LASTEXITCODE -eq 0) { bunx biome check . }
```

Expected: All tests PASS, `tsc --noEmit` exit 0, `Built dist/worker.js`, `biome check .` 0 errors.

- [ ] **Step 5: Commit**

```powershell
git add apps/api/src/mcp/write-tools.ts apps/api/tests/mcp/write-tools.test.ts
git commit -m "feat(mcp): support optional atomic subtasks array on create_task"
```

---

### Task 2: Update `SKILL.md` across repo and plugins, then re-verify gates

**Files:**

- Modify: `.agents/skills/not-mcp/SKILL.md`
- Modify: `plugins/not-claude/skills/not-mcp/SKILL.md`
- Modify: `plugins/not-antigravity/skills/not-mcp/SKILL.md`

**Interfaces:**

- Consumes: Final `create_task` `subtasks` contract from Task 1.
- Produces: Synchronized `SKILL.md` documenting batch subtask creation (`subtasks` array, max 20, atomic, compact `{ id, version, title }`, `idempotency_key` & `dry_run` coverage).

- [ ] **Step 1: Update `.agents/skills/not-mcp/SKILL.md` and copy to both plugins**

Document under **Section 3 (Subtasks)** and **Section 4 (Write Hygiene, Limits, and Safety)** that `create_task` accepts an optional `subtasks` array (up to 20 items, only on top-level tasks without `parent_id`), executes in one atomic transaction with `idempotency_key` and `dry_run` support, and returns compact `{ id, version, title }` per subtask by default. Copy identically to `plugins/not-claude/skills/not-mcp/SKILL.md` and `plugins/not-antigravity/skills/not-mcp/SKILL.md`.

- [ ] **Step 2: Run Biome check on all three `SKILL.md` files**

Run: `bunx biome check .agents/skills/not-mcp/SKILL.md plugins/not-claude/skills/not-mcp/SKILL.md plugins/not-antigravity/skills/not-mcp/SKILL.md`
Expected: 0 errors.

- [ ] **Step 3: Commit**

```powershell
git add .agents/skills/not-mcp/SKILL.md plugins/not-claude/skills/not-mcp/SKILL.md plugins/not-antigravity/skills/not-mcp/SKILL.md
git commit -m "docs(mcp): document batch subtasks on create_task in SKILL.md"
```
