# Phase 4A Hardening & Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix all confirmed Security Audit findings, Spec compliance bugs/test gaps, and Standards violations surfaced on branch `feat/phase-4a-mcp-write-tools` before merging to `main`.

**Architecture:** Preserve the existing Elysia 2 + Drizzle 1.0 RC + Better Auth + MCP v2 + Flutter architecture while closing six targeted gaps: guard client-only metadata blocking in Better Auth hooks, add DB-backed rate limiting on `POST /agent-keys`, extract `McpIdempotencyService` and run MCP writes + activity logging + idempotency in one DB transaction, bound note/activity payloads and delegate cross-module revert mutations through domain services, enforce `allowedProjectIds` inside mutation transactions, and add missing service/handler tests plus mobile activity enums.

**Tech Stack:** Bun, ElysiaJS 2 RC, Zod 4, Drizzle ORM 1.0 RC, Better Auth (`@better-auth/api-key`), `@modelcontextprotocol/server`, Flutter (Riverpod 3, Dart).

**Spec:** `docs/plans/2026-12-29-phase-4a-mcp-write-tools-agent-safety.md`, `PRODUCT.md`, `AGENTS.md`, and the Phase 4A Standards / Spec / Security Audit review findings on `feat/phase-4a-mcp-write-tools` (`2000746..8f19383`).

## Global Constraints

- **API is the only door to data** (`AGENTS.md` §7 rule 1); MCP tools and HTTP routes share services with no raw Drizzle queries inside `apps/api/src/mcp/*` (`AGENTS.md` §7 rule 12).
- **No cross-module table writes** (`AGENTS.md` §8): `AgentActivityService` must delegate `tasks`, `notes`, and `task_note_links` mutations to `TasksService`, `NotesService`, and `LinksService`.
- **Membership before scope** (`AGENTS.md` §7 rule 3): return `404` for non-member/missing resources before `403` for out-of-scope API keys.
- **Zero code comments** in hand-authored source files, **zero emojis** in UI/docs/commits, **zero AI attribution**, **no single-letter identifiers or lazy abbreviations** (`tx`, `res`, `pid`, `a`, `b`, `c`, `prevBody`, `prevTitle`) across source and test files (`AGENTS.md` §7 rule 26, §9).
- **One app, two runtimes** (`AGENTS.md` §7 rule 11): no Node-only or Bun-only APIs in `apps/api/src/**`; keep Workers bundle green.
- **Contract sync** (`AGENTS.md` §7 rule 4): run `mise run gen` after any OpenAPI schema change and commit updated `packages/api-spec/openapi.json` and `packages/api-client-dart`.
- **Do not apply Drizzle migrations to Neon** in this plan (no new schema migration is needed; existing `rate_limits`, `agent_activity_log`, and `mcp_idempotency_keys` tables suffice).

## Review Focus

1. **Scoped key creation over HTTP vs server-side `auth.api.createApiKey`:** A signed-in human calling `POST /agent-keys` with `project_ids: [uuid]` must succeed (`201`) and persist `metadata.project_ids`, while a direct HTTP `POST /api/auth/api-key/create` containing `metadata` must still be rejected (`400`).
2. **Concurrent duplicate `idempotency_key` replay and conflict:** Two concurrent MCP write calls with the same `idempotency_key` must serialize atomically; identical payloads execute the mutation once and return the cached response, while differing payloads return `409` without mutating data or writing an orphan `agent_activity_log` row.
3. **Oversized note payloads in MCP responses and `GET /agent-activity`:** Calling `create_note` / `append_to_note` on a ~200 KB note must return bounded metadata (not the full 200 KB body), and `GET /agent-activity?limit=100` must truncate `body_markdown` in snapshots while preserving the full `before_snapshot` in Postgres for `revert`.
4. **Malformed cursor & concurrent edits during `revert`:** A malformed `created_at` cursor on `GET /agent-activity` must return `422` (not `500`), reverting `create_task` must lock the parent task `for('update')` before cascading subtasks, and reverting `update_task` / `append_to_note` after a newer edit must reject with `409` instead of silently overwriting human work.
5. **Cross-project scope oracle & TOCTOU:** Passing an out-of-scope `parent_id` to MCP `create_task` with `dry_run: true` must return `403` (not `409`), and moving a task/note/link out of a key's allowed projects concurrently with a mutation must fail with `403` inside the mutation transaction.

---

### Task 1: Fix Scoped API Key Creation, Rate Limiting, and `project_ids` Validation

**Files:**

- Modify: `apps/api/src/utils/auth.ts:80-103`
- Modify: `apps/api/src/modules/agent-keys/model.ts:20-28`
- Modify: `apps/api/src/modules/agent-keys/service.ts:1-171`
- Modify: `apps/api/src/modules/agent-keys/index.ts:38-66`
- Modify: `apps/api/tests/modules/agent-keys.test.ts:1-124`

**Interfaces:**

- Produces:
  - `enforceAgentKeyCreateRateLimit(db: Db, userId: string, now?: Date): Promise<void>` in `apps/api/src/modules/agent-keys/service.ts` (throws `TooManyRequestsError` with `retryAfterSeconds` when user exceeds 5 creates per 60s window using `rateLimits` table)
  - `CreateAgentKeyBodySchema` with `project_ids: z.array(z.uuid()).min(1).max(50).nullable().optional()`
  - `POST /agent-keys` OpenAPI response includes `429: ErrorResponseSchema`

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/agent-keys.test.ts`**

Rename existing `listRes`, `createRes`, `deleteRes`, `badRes` to `listResponse`, `createResponse`, `deleteResponse`, `invalidResponse`, and add tests covering:

1. `CreateAgentKeyBodySchema.safeParse({ name: 'Scoped', scope: 'read_write', project_ids: [] })` fails validation (`success === false`).
2. `createAuth` `hooks.before` rejects `/api-key/create` with `metadata` when `context.request` or `context.headers` is present, and allows server-side calls when both are absent.
3. `AgentKeysService.create` creates a `read_only` unscoped key (`project_ids: null`) and a `read_write` scoped key (`project_ids: [ownedProjectId]`) without throwing `BAD_REQUEST`, and throws `ProjectNotFoundError` (`404`) when `project_ids` contains a foreign project ID.
4. `enforceAgentKeyCreateRateLimit` allows 5 calls within 60 seconds for a user and throws `TooManyRequestsError` with `retryAfterSeconds >= 1` on the 6th call, then resets after the 60-second window expires.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/agent-keys.test.ts`
Expected: FAIL on `project_ids: []`, `enforceAgentKeyCreateRateLimit` missing, and server-side `metadata` hook rejection.

- [ ] **Step 3: Implement fixes across `auth.ts` and `modules/agent-keys/*`**

1. In `apps/api/src/utils/auth.ts`, guard the metadata check in `hooks.before` with `Boolean(context.request || context.headers)`:
```ts
const isClientHttpRequest = Boolean(context.request || context.headers)
if (
	isClientHttpRequest &&
	(context.path === '/api-key/create' || context.path === '/api-key/update') &&
	context.body?.metadata !== undefined
) {
	throw new APIError('BAD_REQUEST', {
		message: 'API key metadata cannot be modified directly',
	})
}
```

2. In `apps/api/src/modules/agent-keys/model.ts`, update `CreateAgentKeyBodySchema.project_ids` to `z.array(z.uuid()).min(1).max(50).nullable().optional()`.
3. In `apps/api/src/modules/agent-keys/service.ts`:
   - Remove the middle-man `parseStoredProjectIds` function and call `parseAllowedProjectIds(row.metadata)` directly in `toAgentKeySummary`.
   - Implement `enforceAgentKeyCreateRateLimit(db: Db, userId: string, now = new Date()): Promise<void>` using `rateLimits` with key `` `agent-keys:create:${userId}` ``, window `60_000` ms, max `5`: upsert/update atomically via `db.insert(rateLimits)...onConflictDoUpdate` (resetting `count = 1` when `nowMs - lastRequest >= 60_000`, else incrementing `count + 1` and preserving `lastRequest`), and throw `new TooManyRequestsError('Rate limit exceeded', retryAfterSeconds)` when returned `count > 5`.
   - Call `await enforceAgentKeyCreateRateLimit(db, actor.userId)` at the start of `AgentKeysService.create`.
4. In `apps/api/src/modules/agent-keys/index.ts`, add `429: ErrorResponseSchema` to the `POST ''` response map.

- [ ] **Step 4: Run tests and typecheck to verify pass**

Run: `bun test apps/api/tests/modules/agent-keys.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/auth.ts apps/api/src/modules/agent-keys/ apps/api/tests/modules/agent-keys.test.ts
git commit -m "fix(api): allow server-side scoped agent keys, enforce rate limit, and reject empty project_ids"
```

---

### Task 2: Extract `McpIdempotencyService`, Bound MCP Note Outputs, and Make MCP Writes Atomic

**Files:**

- Create: `apps/api/src/modules/agent-activity/idempotency-service.ts`
- Modify: `apps/api/src/mcp/write-tools.ts:1-656`
- Modify: `apps/api/tests/mcp/write-tools.test.ts:1-333`

**Interfaces:**

- Produces:
  - `McpIdempotencyService` in `apps/api/src/modules/agent-activity/idempotency-service.ts`:
    - `stableStringify(value: unknown): string`
    - `computeRequestHash(payload: unknown): Promise<string>`
    - `claim(transaction: Db, params: IdempotencyClaimParams): Promise<IdempotencyClaimResult>` where `IdempotencyClaimResult` is `{ status: 'proceed' } | { status: 'replay'; responseJson: Record<string, unknown> }` (throws `ConflictError` on hash mismatch; uses `lte(mcpIdempotencyKeys.expiresAt, now)` rather than raw `sql` date binding; locks existing row `for('update')` inside the transaction so concurrent calls serialize)
    - `complete(transaction: Db, params: IdempotencySaveParams): Promise<void>`
  - Bounded note summary payload from MCP `create_note` and `append_to_note`:
    `{ note: { id, project_id, title, body_preview, body_length, pinned_at, version, updated_at } }` (where `body_preview` is sliced to `NOTE_BODY_PREVIEW_LENGTH` = 200 chars).
  - `afterSnapshot` in `update_task` and `append_to_note` includes `version: updated.version` (used by Task 3 revert conflict check).

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/write-tools.test.ts`**

Rename all single-letter/abbreviated identifiers (`a`, `b`, `c`, `pid`, `res`) to full domain nouns (`firstKey`, `secondKey`, `thirdKey`, `projectId`, `response`), and add tests covering:

1. Handler-level execution through `registerWriteTools` for all 5 tools: `create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`.
2. Handler-level `dry_run: true` for all 5 tools, including `create_task` with an out-of-scope `parent_id` returning `isError: true` with `'API key is not scoped to this project'` (not `'Parent task must belong to the same project'`).
3. Bounded output for `create_note` and `append_to_note`: when the note has a 5,000-char `body_markdown`, the tool response contains `body_preview` (<= 200 chars) and `body_length: 5000`, and does NOT contain `body_markdown`.
4. Atomic execution: `executeIdempotentWrite` runs `claim`, `execute(transaction)` (domain mutation + `recordActivity(transaction, ...)`), and `complete(transaction, ...)` using the same transaction handle; if `recordActivity` throws, `complete` is not called and the error propagates.
5. `McpIdempotencyService.claim` replays cached response on matching hash, throws `ConflictError` on differing hash, and allows overwrite when existing row is expired.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/mcp/write-tools.test.ts`
Expected: FAIL on missing `idempotency-service.ts`, unbounded `body_markdown` in note tool responses, `parent_id` scope oracle, and non-transactional `executeIdempotentWrite`.

- [ ] **Step 3: Create `idempotency-service.ts` and refactor `apps/api/src/mcp/write-tools.ts`**

1. Create `apps/api/src/modules/agent-activity/idempotency-service.ts` with `stableStringify`, `computeRequestHash`, and `McpIdempotencyService` (`claim` + `complete`) using `lte(mcpIdempotencyKeys.expiresAt, now)` and transactional row locking:
   - In `claim(transaction, params)`: attempt `insert(mcpIdempotencyKeys).values({ ..., responseJson: {} }).onConflictDoNothing()`. If inserted, return `{ status: 'proceed' }`. Otherwise select the conflicting row `.for('update')`: if `row.expiresAt <= now`, overwrite it with the new `requestHash`, `expiresAt`, empty `responseJson` and return `{ status: 'proceed' }`; if `row.requestHash !== params.requestHash`, throw `ConflictError('Idempotency key was already used with different arguments')`; else return `{ status: 'replay', responseJson: row.responseJson }`.
   - In `complete(transaction, params)`: update `responseJson` on the claimed row within the same transaction.
2. In `apps/api/src/mcp/write-tools.ts`:
   - Remove direct `drizzle-orm` and `mcpIdempotencyKeys` imports; delegate to `McpIdempotencyService`.
   - Add `withTransaction: <Result>(db: Db, work: (transaction: Db) => Promise<Result>) => Promise<Result>` to `McpWriteServices` (default `(db, work) => db.transaction(work)`) and pass `transaction` into `execute(transaction)` so domain mutation, `recordActivity(transaction, ...)`, and `saveIdempotency(transaction, ...)` share one transaction.
   - Add `assertUnarchivedProject(project: { archived_at: string | null })` helper and use it across all 5 tools.
   - In `create_task` `validateDryRun`: call `assertActorProjectScope(actor, parent.project_id)` immediately after `services.getTask(db, actor.userId, args.parent_id)`.
   - Add `toBoundedNoteOutput(note: Note)` returning `{ id, project_id, title, body_preview: note.body_markdown.slice(0, NOTE_BODY_PREVIEW_LENGTH), body_length: note.body_markdown.length, pinned_at, version, updated_at }` for `create_note` and `append_to_note`.
   - Include `version: updated.version` in `afterSnapshot` for `update_task` and `append_to_note`.
   - Update all 5 tool descriptions to state exact return shapes and key limits (e.g., `body_preview` capped at 200 chars, `title` max 200 chars).

- [ ] **Step 4: Run tests and typecheck to verify pass**

Run: `bun test apps/api/tests/mcp/write-tools.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/agent-activity/idempotency-service.ts apps/api/src/mcp/write-tools.ts apps/api/tests/mcp/write-tools.test.ts
git commit -m "fix(mcp): make writes atomic with idempotency service, bound note outputs, and close parent_id scope oracle"
```

---

### Task 3: Harden `AgentActivityService` — Bounded Snapshots, Service Delegation, Cursor Validation & Revert Safety

**Files:**

- Modify: `apps/api/src/modules/agent-activity/model.ts:1-45`
- Modify: `apps/api/src/modules/agent-activity/service.ts:1-383`
- Modify: `apps/api/src/modules/tasks/service/mutations.ts` (add transaction-level revert helpers)
- Modify: `apps/api/src/modules/tasks/service/index.ts` (export revert helpers on `TasksService`)
- Modify: `apps/api/src/modules/notes/service.ts` (add transaction-level revert helpers on `NotesService`)
- Modify: `apps/api/src/modules/links/service.ts` (add transaction-level revert helper on `LinksService`)
- Modify: `apps/api/tests/modules/agent-activity.test.ts:1-102`

**Interfaces:**

- Produces:
  - `ActivityCursorSchema` in `apps/api/src/modules/agent-activity/model.ts` using `CursorTimestampSchema` for `created_at` and `z.uuid()` for `id`.
  - `sanitizeActivitySnapshot(snapshot: Record<string, unknown> | null): Record<string, unknown> | null` in `apps/api/src/modules/agent-activity/service.ts` (truncates any string field > `NOTE_BODY_PREVIEW_LENGTH` — notably `body_markdown` — when mapping list/response items, without mutating stored DB rows).
  - Domain service transaction helpers (so `AgentActivityService` imports zero foreign tables):
    - `TasksService.softDeleteForRevert(transaction: Db, projectId: string, taskId: string, now: Date): Promise<void>` (locks parent task row `for('update')` before querying subtasks, soft-deletes parent + subtasks + calls `LinksService.softDeleteActiveLinksForTasks`, throws `ConflictError` if parent missing/deleted).
    - `TasksService.restoreSnapshotForRevert(transaction: Db, projectId: string, taskId: string, snapshot: Record<string, unknown>, expectedAfterVersion: number | undefined, now: Date): Promise<void>` (locks task `for('update')`, rejects with `ConflictError` if missing or if `expectedAfterVersion !== undefined && row.version !== expectedAfterVersion`).
    - `NotesService.softDeleteForRevert(transaction: Db, projectId: string, noteId: string, now: Date): Promise<void>` (soft-deletes note + calls `LinksService.softDeleteActiveLinksForNote`, throws `ConflictError` if missing).
    - `NotesService.restoreSnapshotForRevert(transaction: Db, projectId: string, noteId: string, snapshot: { title?: string; body_markdown: string }, expectedAfterVersion: number | undefined, actor: ActorContext, now: Date): Promise<void>` (locks note `for('update')`, rejects with `ConflictError` if missing or if `expectedAfterVersion !== undefined && currentNote.version !== expectedAfterVersion`, inserts `note_revisions`, restores title/body).
    - `LinksService.softDeleteForRevert(transaction: Db, projectId: string, linkId: string, now: Date): Promise<void>` (soft-deletes link in project, throws `ConflictError` if missing).

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/agent-activity.test.ts`**

Rename `res` to `response`, and add tests covering:

1. `ActivityCursorSchema` rejects non-ISO `created_at` strings (so `decodeCursor` throws `UnprocessableError` / `422`).
2. `toAgentActivity` truncates `before_snapshot.body_markdown` longer than `NOTE_BODY_PREVIEW_LENGTH` (200 chars) so `GET /agent-activity` payloads remain bounded.
3. `AgentActivityService.revert` delegates each of the 5 actions (`create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`) to the respective domain service helper, rejects double-revert (`revertedAt !== null`) with `ConflictError` (`409`), and propagates `ConflictError` when `afterSnapshot.version` does not match the current row version.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/agent-activity.test.ts`
Expected: FAIL on missing `ActivityCursorSchema` export, unbounded `body_markdown` in `toAgentActivity`, and missing revert service tests.

- [ ] **Step 3: Implement domain revert helpers and refactor `AgentActivityService`**

1. Add `ActivityCursorSchema` with `CursorTimestampSchema` to `apps/api/src/modules/agent-activity/model.ts`.
2. Add the 5 `*ForRevert` methods to `TasksService`, `NotesService`, and `LinksService` (locking parent task `for('update')` in `TasksService.softDeleteForRevert` before selecting subtasks, and checking `expectedAfterVersion` in `restoreSnapshotForRevert`).
3. Update `apps/api/src/modules/agent-activity/service.ts`:
   - Remove direct imports of `tasks`, `notes`, `taskNoteLinks`, and `insertNoteRevision`.
   - Rename `tx`, `prevBody`, `prevTitle` to `transaction`, `previousBody`, `previousTitle`.
   - Use `sanitizeActivitySnapshot` inside `toAgentActivity` to cap `body_markdown` at `NOTE_BODY_PREVIEW_LENGTH` in API responses while leaving raw DB snapshots intact for `revert`.
   - Delegate all 5 `revert` switch cases to `TasksService`, `NotesService`, and `LinksService` (passing `expectedAfterVersion` read from `entry.afterSnapshot?.version` when it is a positive integer).

- [ ] **Step 4: Run tests and typecheck to verify pass**

Run: `bun test apps/api/tests/modules/agent-activity.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/agent-activity/ apps/api/src/modules/tasks/service/ apps/api/src/modules/notes/service.ts apps/api/src/modules/links/service.ts apps/api/tests/modules/agent-activity.test.ts
git commit -m "fix(api): bound activity snapshots, validate cursor timestamp, and delegate revert to domain services"
```

---

### Task 4: Eliminate `allowedProjectIds` TOCTOU and Deduplicate Scope Filter

**Files:**

- Modify: `apps/api/src/modules/projects/access.ts:1-72`
- Modify: `apps/api/src/modules/projects/service.ts`
- Modify: `apps/api/src/modules/tasks/service/queries.ts`
- Modify: `apps/api/src/modules/tasks/service/mutations.ts`
- Modify: `apps/api/src/modules/tasks/index.ts`
- Modify: `apps/api/src/modules/notes/service.ts`
- Modify: `apps/api/src/modules/notes/index.ts`
- Modify: `apps/api/src/modules/links/service.ts`
- Modify: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`

**Interfaces:**

- Produces:
  - `buildAllowedProjectIdsCondition(projectIdColumn: PgColumn, allowedProjectIds?: string[] | null): SQL | undefined` in `apps/api/src/modules/projects/access.ts`.
  - Optional `allowedProjectIds?: string[] | null` parameter (or `actor.allowedProjectIds` when `actor` is already passed) forwarded to every `assertProjectMember(transaction, ..., { lock: 'share', requireUnarchived: true, allowedProjectIds })` call inside `TasksService`, `NotesService`, and `LinksService` mutation transactions.

- [ ] **Step 1: Write failing tests for `buildAllowedProjectIdsCondition` and in-transaction `allowedProjectIds` enforcement**

Add unit tests in `apps/api/tests/middleware/auth.test.ts` (or `apps/api/tests/modules/notes-append.test.ts`) asserting:

1. `buildAllowedProjectIdsCondition` returns `undefined` for `null`/`undefined`, returns a `false` predicate for `[]`, and returns an `inArray` predicate for non-empty arrays.
2. `assertProjectMember` with `allowedProjectIds` rejects out-of-scope project IDs with `ForbiddenError` (`403`) after confirming membership (`404` if not a member).

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/middleware/auth.test.ts`
Expected: FAIL because `buildAllowedProjectIdsCondition` does not exist yet.

- [ ] **Step 3: Implement shared scope helper and forward `allowedProjectIds` into mutation transactions**

1. Add `buildAllowedProjectIdsCondition(projectIdColumn: PgColumn, allowedProjectIds?: string[] | null): SQL | undefined` in `apps/api/src/modules/projects/access.ts`, and replace the 3 duplicated `allowedProjectIds` blocks in `projects/service.ts`, `notes/service.ts`, and `tasks/service/queries.ts`.
2. Pass `allowedProjectIds: actor.allowedProjectIds` (or optional `options?: { allowedProjectIds?: string[] | null }`) into `assertProjectMember` inside the mutation transactions of:
   - `TasksService`: `create`, `update`, `move`, `remove` (and `reorder` if present).
   - `NotesService`: `create`, `update`, `append`, `move` (check both source and target projects), `remove`.
   - `LinksService`: `create`, `createNoteFromTask`, `remove`.
3. Update route handlers in `tasks/index.ts`, `notes/index.ts`, `links/index.ts`, and `mcp/write-tools.ts` to pass `actor.allowedProjectIds` through (keeping the route-level membership-before-scope check intact for read endpoints).

- [ ] **Step 4: Run API tests and typecheck to verify pass**

Run: `mise run api:test` and `mise run api:typecheck`
Expected: PASS (all existing + new tests pass).

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/ apps/api/src/mcp/write-tools.ts apps/api/tests/middleware/auth.test.ts
git commit -m "fix(api): enforce allowedProjectIds inside mutation transactions and deduplicate scope filter"
```

---

### Task 5: Complete Missing `NotesService.append` Spec Tests

**Files:**

- Modify: `apps/api/tests/modules/notes-append.test.ts:1-33`

**Interfaces:**

- Consumes: `NotesService.append` from `apps/api/src/modules/notes/service.ts`.

- [ ] **Step 1: Write service-level tests in `apps/api/tests/modules/notes-append.test.ts`**

Add tests using a minimal Drizzle transaction mock/stub verifying `NotesService.append`:

1. Appends Markdown with default `\n\n` and custom separator, inserts a `note_revisions` snapshot with `revisionNumber = maxRevision + 1` and actor attribution, and returns `{ note, before: { title, body_markdown } }`.
2. Rejects stale `expected_version` with `ConflictError` (`409`) without inserting a revision or updating the note.
3. Rejects an archived project with `ProjectArchivedError` (`409`).
4. Rejects an out-of-scope `actor.allowedProjectIds` with `ForbiddenError` (`403`).
5. Rejects appended content exceeding `MAX_NOTE_BODY_CHARS` with `UnprocessableError` (`422`).

- [ ] **Step 2: Run tests to verify pass**

Run: `bun test apps/api/tests/modules/notes-append.test.ts`
Expected: PASS.

- [ ] **Step 3: Commit**

```bash
git add apps/api/tests/modules/notes-append.test.ts
git commit -m "test(api): add NotesService.append revision, conflict, archive, and scope tests"
```

---

### Task 6: Mobile `AgentActivity` Enums, Contract Sync, and Full Verification Gates

**Files:**

- Modify: `apps/mobile/lib/features/settings/data/agent_activity_model.dart:1-48`
- Modify: `apps/mobile/lib/features/settings/data/agent_activity_repository.dart:1-114`
- Modify: `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart:1-35`
- Modify: `apps/mobile/test/features/settings/agent_activity_screen_test.dart`
- Regenerate: `packages/api-spec/openapi.json` and `packages/api-client-dart/**` (via `mise run gen`)

**Interfaces:**

- Produces:
  - `enum AgentActivityAction { createTask, updateTask, createNote, appendToNote, linkTaskNote, unknown }` with `static AgentActivityAction fromWire(String raw)` in `agent_activity_model.dart`.
  - `enum AgentActivityEntityType { task, note, link, unknown }` with `static AgentActivityEntityType fromWire(String raw)` in `agent_activity_model.dart`.

- [ ] **Step 1: Update `agent_activity_screen_test.dart` to use typed enums**

Update test fixtures in `apps/mobile/test/features/settings/agent_activity_screen_test.dart` to construct `AgentActivityItem` with `AgentActivityAction` and `AgentActivityEntityType` enums and verify all 5 action labels render via `AppStrings`.

- [ ] **Step 2: Run mobile test to verify it fails**

Run: `flutter test test/features/settings/agent_activity_screen_test.dart` (from `apps/mobile`)
Expected: FAIL because enums do not exist yet.

- [ ] **Step 3: Implement enums in `agent_activity_model.dart`, `agent_activity_repository.dart`, and `agent_activity_screen.dart`**

1. Define `AgentActivityAction` and `AgentActivityEntityType` enums with `fromWire` parsers in `agent_activity_model.dart`, replacing `String entityType` and `String action`.
2. Parse via `AgentActivityEntityType.fromWire(...)` and `AgentActivityAction.fromWire(...)` in `agent_activity_repository.dart`.
3. Update `_formatActionLabel(AgentActivityAction action)` in `agent_activity_screen.dart` to an exhaustive switch over `AgentActivityAction`.

- [ ] **Step 4: Regenerate OpenAPI spec and Dart client**

Run: `mise run gen`
Expected: `packages/api-spec/openapi.json` and `packages/api-client-dart` updated cleanly with `429` on `POST /agent-keys` and `minItems: 1` on `project_ids`.

- [ ] **Step 5: Run all quality gates**

Run in order:

1. `mise run api:typecheck`
2. `mise run api:test`
3. `mise run api:build:worker`
4. `mise run check`
5. `mise run lint`
6. `mise run dart-client:analyze` and `mise run dart-client:test`
7. `mise run mobile:analyze`, `mise run mobile:test`, and `dart format --set-exit-if-changed .` (in `apps/mobile`)
   Expected: Every gate passes with 0 errors and 0 lint issues.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/ packages/api-spec/openapi.json packages/api-client-dart/
git commit -m "refactor(mobile): use typed enums for agent activity and sync OpenAPI contract"
```
