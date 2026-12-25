# API Contract Finalization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lock the v1 API response contracts before generating clients: `NoteSummarySchema` (`body_preview` truncated in PostgreSQL), keyset cursor pagination (`{ items, next_cursor }`) for infinite scroll across all list endpoints, read-only enforcement (`409`) on archived projects except unarchive/delete, `GET /tasks/active` (R7), and in-transaction TOCTOU hardening in `ProjectsService` and `TasksService`.

**Architecture:** All changes are additive or contract-finalizing inside `apps/api` with zero database migrations (required columns `projects.archived_at`, `notes.pinned_at`, and indexes `tasks_active_idx`, `notes_global_recent_idx` already exist in Schema v1). A runtime-agnostic `utils/pagination.ts` handles base64url cursor encode/decode and `limit + 1` slicing; `assertProjectMember` gains `requireUnarchived` to enforce archived read-only consistently after membership (`404`) checks; list endpoints return `{ items, next_cursor }` so mobile/web/desktop implement infinite scroll without page numbers or breaking changes later.

**Tech Stack:** Bun 1.5.0, ElysiaJS 2 RC, Drizzle ORM 1.0 RC, Zod 4, PostgreSQL (Neon), Cloudflare Workers + Bun dual runtime.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R2, R4, R5, R7, R8, R10), [TASK.md](../../TASK.md) (Phase 1 Backend + Waiting On decisions), [AGENTS.md](../../AGENTS.md).

## Global Constraints

- Chat in Bahasa Indonesia; all code, identifiers, commits, PR descriptions, and docs in en-US (`AGENTS.md` rule 34).
- Zero code comments (inline, block, or JSDoc), zero `any`, zero `@ts-ignore`, zero emojis, zero AI attribution (`AGENTS.md` rules 24, 27, 32).
- `apps/api/src/app.ts` and all utilities/modules must stay runtime-agnostic: no Node `Buffer` or Bun-only APIs (`AGENTS.md` rule 11); use `TextEncoder`/`TextDecoder` + `btoa`/`atob` for base64url cursors.
- JSON wire format is `snake_case` via explicit mappers; validation uses Zod 4 (`...Schema`); query booleans use `z.enum(['true', 'false']).optional()` (`AGENTS.md` rules 5, 6).
- Authorization goes through active `project_members` + active `projects` (`deleted_at IS NULL`); foreign resources always answer `404`, never `403` or `409` (`AGENTS.md` rule 3).
- Cross-module access goes through services, not sibling tables (`AGENTS.md` §8).
- After route/schema changes, regenerate `packages/api-spec/openapi.json` via `bun run --cwd apps/api spec` (`AGENTS.md` rule 4).
- Branch: create `feat/api-contract-finalize` from `main` (`e1b5d8a`); never commit directly to `main`.

## Review Focus

1. **Malformed or tampered `cursor` query parameter** (bad base64url, non-JSON, missing/wrong fields, >512 chars): must return `422` (`UnprocessableError`), never `500` or raw SQL error -> Task 1 & Task 2/3/4 route tests.
2. **Foreign archived project mutation (`404` before `409`)**: User B attempting to mutate/move/delete inside User A's archived project must still receive `404`, never leak project existence via `409 ProjectArchivedError` -> Task 1, 2, 3, 4 tests.
3. **`NULLS LAST` keyset pagination boundary**: paginating across the transition from `pinned_at IS NOT NULL` to `pinned_at IS NULL` (in `ProjectsService.list` and `NotesService.listGlobal`/`listByProject`) must neither skip nor duplicate rows -> Task 2 & Task 4 tests + Task 5 live Neon `dev` verification.
4. **Archived project `move` on either source or target**: moving a task or note out of an archived project OR into an archived project must both return `409` without soft-deleting active links -> Task 3 & Task 4 tests.
5. **`NoteSummary` payload safety**: list endpoints (`GET /notes`, `/projects/:projectId/notes`, `/tasks/:taskId/notes`) must return `body_preview` truncated to 240 characters via SQL `left()` and must never include `body_markdown`, while `GET /notes/:noteId` returns full verbatim `body_markdown` -> Task 4 & Task 5 tests.

---

### Task 1: Shared Cursor Pagination Utility and Archived-Project Guard

**Files:**

- Create: `apps/api/src/utils/pagination.ts`
- Modify: `apps/api/src/modules/projects/access.ts`
- Test: `apps/api/tests/utils/pagination.test.ts`
- Test: `apps/api/tests/modules/access.test.ts`

**Interfaces:**

- Consumes: `ConflictError`, `UnprocessableError` from `apps/api/src/utils/errors.ts`
- Produces:
  - `apps/api/src/utils/pagination.ts`:
    - `DEFAULT_PAGE_LIMIT = 30`, `MAX_PAGE_LIMIT = 100`, `MAX_CURSOR_LENGTH = 512`
    - `PaginationQuerySchema` (`{ limit?: number, cursor?: string }`)
    - `paginatedResponseSchema<ItemSchema extends z.ZodTypeAny>(itemSchema: ItemSchema)`
    - `encodeCursor(payload: Record<string, string | number | boolean | null>): string`
    - `decodeCursor<CursorSchema extends z.ZodTypeAny>(raw: string, schema: CursorSchema): z.infer<CursorSchema>`
    - `resolvePageLimit(limit?: number): number`
    - `slicePage<Item>(rows: Item[], limit: number, buildCursor: (lastItem: Item) => string): { items: Item[]; next_cursor: string | null }`
  - `apps/api/src/modules/projects/access.ts`:
    - `ProjectArchivedError extends ConflictError` (`409`, `'Archived project is read-only; unarchive it first'`)
    - `assertProjectMember(db, userId, projectId, options?: { lock?: 'share' | 'update'; requireUnarchived?: boolean }): Promise<ProjectMemberRow>` (where `ProjectMemberRow` includes `archivedAt: Date | null`)

- [x] **Step 1: Create branch `feat/api-contract-finalize` from `main` and write failing tests**

Create `apps/api/tests/utils/pagination.test.ts` testing:

- `encodeCursor` / `decodeCursor` round-trip with UTF-8 strings, booleans, numbers, and `null`.
- `decodeCursor` throws `UnprocessableError` (`422`) on invalid base64url, truncated JSON, extra/invalid field types, and non-object JSON.
- `PaginationQuerySchema` accepts omitted fields, valid `limit` (`1..100`), rejects `limit=0`, `limit=101`, empty `cursor`, and `cursor` > 512 chars.
- `slicePage` returns `{ items, next_cursor: null }` when `rows.length <= limit`, and slices to `limit` with `next_cursor` built from `rows[limit - 1]` when `rows.length === limit + 1`.

Update `apps/api/tests/modules/access.test.ts` testing:

- `assertProjectMember(..., { requireUnarchived: true })` succeeds on active project, throws `ProjectArchivedError` (`409`) on member's archived project, and throws `ProjectNotFoundError` (`404`) on foreign archived project.

- [x] **Step 2: Run tests to verify they fail**

Run: `bun test apps/api/tests/utils/pagination.test.ts apps/api/tests/modules/access.test.ts`
Expected: FAIL (`pagination.ts` missing, `ProjectArchivedError` / `requireUnarchived` missing).

- [x] **Step 3: Implement `apps/api/src/utils/pagination.ts` and update `apps/api/src/modules/projects/access.ts`**

- Implement `encodeCursor`/`decodeCursor` using `TextEncoder`/`TextDecoder` + `btoa`/`atob` with URL-safe `-`/`_` alphabet and no `=` padding (Workers-safe, zero Node `Buffer`).
- Update `assertProjectMember` in `apps/api/src/modules/projects/access.ts` to select `archivedAt: projects.archivedAt` and throw `new ProjectArchivedError()` when `options.requireUnarchived && membership.archivedAt !== null`.
- Update `apps/api/tests/helpers.ts` project fake if needed so `assertProjectMember` returns `archivedAt` cleanly in existing tests.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/utils/pagination.test.ts apps/api/tests/modules/access.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/utils/pagination.ts apps/api/src/modules/projects/access.ts apps/api/tests/utils/pagination.test.ts apps/api/tests/modules/access.test.ts apps/api/tests/helpers.ts
git commit -m "feat(api): add cursor pagination utility and archived project guard"
```

---

### Task 2: Projects API Pagination, Archived Read-Only Policy, and Write TOCTOU Hardening

**Files:**

- Modify: `apps/api/src/modules/projects/model.ts`
- Modify: `apps/api/src/modules/projects/service.ts`
- Modify: `apps/api/src/modules/projects/index.ts`
- Modify: `apps/api/tests/helpers.ts`
- Modify: `apps/api/tests/modules/projects.test.ts`

**Interfaces:**

- Consumes: `PaginationQuerySchema`, `paginatedResponseSchema`, `encodeCursor`, `decodeCursor`, `resolvePageLimit`, `slicePage` from `utils/pagination.ts`; `assertProjectMember`, `ProjectArchivedError` from `modules/projects/access.ts`; `ExpectedVersionQuerySchema`, `DeletedRecordSchema` from `utils/errors.ts`
- Produces:
  - `GET /projects` returning `PaginatedProjectsSchema` (`{ items: Project[], next_cursor: string | null }`) with `?include_archived=&cursor=&limit=`
  - `ProjectsService.list(db, userId, options?: { includeArchived?: boolean; cursor?: string; limit?: number }): Promise<{ items: Project[]; next_cursor: string | null }>`

- [x] **Step 1: Write failing tests in `apps/api/tests/modules/projects.test.ts`**

Add tests for:

- `ProjectsService.list` paginates with `limit=2` across `General` -> pinned -> unpinned (`NULLS LAST` boundary) with `next_cursor`, returning `next_cursor: null` on final page, and throws `UnprocessableError` (`422`) on invalid cursor.
- `ProjectsService.update` rejects rename/icon/pin on an archived project with `ProjectArchivedError` (`409`), allows unarchiving (`{ expected_version, archived: false }`), and still returns `ProjectNotFoundError` (`404`) for a foreign archived project.
- `ProjectsService.remove` allows deleting an archived non-General project (`200`), and locks project/membership inside transaction (TOCTOU test: project deleted before tx returns `404`).
- HTTP `GET /projects?limit=1&cursor=...` returns `{ items, next_cursor }` and `422` on malformed cursor or `limit=0`/`limit=101`; HTTP `PATCH /projects/:id` on archived project returns `409` unless `archived: false`.

- [x] **Step 2: Run projects tests to verify they fail**

Run: `bun test apps/api/tests/modules/projects.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement Projects pagination, archived read-only policy, and TOCTOU hardening**

- `apps/api/src/modules/projects/model.ts`: extend `ListProjectsQuerySchema` with `PaginationQuerySchema.shape`, export `PaginatedProjectsSchema = paginatedResponseSchema(ProjectSchema)`, reuse `ExpectedVersionQuerySchema` and `DeletedRecordSchema`.
- `apps/api/src/modules/projects/service.ts`:
  - `list`: order by `desc(projects.isInbox), sql\`${projects.pinnedAt} DESC NULLS LAST\`, desc(projects.updatedAt), desc(projects.id)`; apply keyset cursor filter `{ is_inbox, pinned_at, updated_at, id }`when`cursor`is provided; fetch`limit + 1`and return`slicePage(...)`.
  - `update`: wrap in `db.transaction`, lock via `requireMemberProject(transaction, userId, projectId, { lock: 'update' })` + `assertProjectMember(transaction, userId, projectId, { lock: 'share' })`, reject `existing.archivedAt !== null && body.archived !== false` with `ProjectArchivedError`, reject `existing.isInbox && body.archived === true` with `ConflictError`.
  - `remove`: wrap in `db.transaction`, lock project + membership inside transaction before soft-deleting project and active memberships (allow deleting archived non-General project).
- `apps/api/src/modules/projects/index.ts`: update `GET /projects` response to `PaginatedProjectsSchema` and pass `cursor`/`limit`.
- Update `apps/api/tests/helpers.ts` project fake to support keyset cursor filtering and `.for(...)` locks.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/modules/projects.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/projects apps/api/tests/helpers.ts apps/api/tests/modules/projects.test.ts
git commit -m "feat(projects): add cursor pagination, archived read-only policy, and write TOCTOU locks"
```

---

### Task 3: Tasks API Pagination, `GET /tasks/active` (R7), Archived Read-Only, and Write TOCTOU Hardening

**Files:**

- Modify: `apps/api/src/modules/tasks/model.ts`
- Modify: `apps/api/src/modules/tasks/service.ts`
- Modify: `apps/api/src/modules/tasks/index.ts`
- Modify: `apps/api/tests/helpers.ts`
- Modify: `apps/api/tests/modules/tasks-model.test.ts`
- Modify: `apps/api/tests/modules/tasks.test.ts`

**Interfaces:**

- Consumes: `PaginationQuerySchema`, `paginatedResponseSchema`, `encodeCursor`, `decodeCursor`, `resolvePageLimit`, `slicePage` from `utils/pagination.ts`; `assertProjectMember`, `ProjectArchivedError` from `modules/projects/access.ts`; `ExpectedVersionQuerySchema`, `DeletedRecordSchema` from `utils/errors.ts`
- Produces:
  - `GET /projects/:projectId/tasks` returning `{ items: Task[], next_cursor: string | null }` with `?status=&parent_id=&include_subtasks=&cursor=&limit=`
  - `GET /tasks/active` returning `{ items: ActiveTask[], next_cursor: string | null }` with `?cursor=&limit=` where `ActiveTaskSchema = TaskSchema.extend({ project_name: z.string(), project_icon: z.string().nullable() })`
  - `TasksService.listActiveByIdsInProject(db, projectId, taskIds, options?: { cursor?: string; limit?: number }): Promise<{ items: Task[]; next_cursor: string | null }>` (consumed by `LinksService.listTasksForNote` in Task 4)

- [x] **Step 1: Write failing tests in `tasks-model.test.ts` and `tasks.test.ts`**

Add tests for:

- `TasksService.list` cursor pagination (`limit=2` across ordered tasks by `position ASC, created_at ASC, id ASC`), `next_cursor: null` on end, `422` on malformed cursor.
- `TasksService.listActive` returns only active `status = 'doing'` tasks across active non-archived member projects (excluding `todo`, `done`, soft-deleted tasks, archived projects, soft-deleted projects, and foreign projects), includes `project_name` and `project_icon`, orders by `updated_at DESC, id DESC`, and paginates with `cursor`/`limit`.
- Archived project read-only enforcement (`ProjectArchivedError` `409`): `create`, `update`, `remove`, `reorder`, `duplicate`, `move` out of archived project (links stay active), and `move` into archived project (links stay active). Foreign archived project still returns `404`. `GET /projects/:projectId/tasks` and `GET /tasks/:taskId` on archived project still return `200`.
- TOCTOU race tests: soft-deleting project before transaction lock in `create`, `update`, `move`, `remove`, `duplicate`, `reorder` returns `404` with zero partial writes.
- HTTP tests covering `GET /tasks/active` (`200`, `401`, `422` invalid cursor, `snake_case` keys) and updated `{ items, next_cursor }` on `GET /projects/:projectId/tasks`.

- [x] **Step 2: Run tasks tests to verify they fail**

Run: `bun test apps/api/tests/modules/tasks-model.test.ts apps/api/tests/modules/tasks.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement Tasks pagination, `GET /tasks/active`, archived read-only, and TOCTOU hardening**

- `apps/api/src/modules/tasks/model.ts`: extend `ListTasksQuerySchema` with `PaginationQuerySchema.shape`, add `ListActiveTasksQuerySchema = PaginationQuerySchema`, `ActiveTaskSchema`, `PaginatedTasksSchema`, `PaginatedActiveTasksSchema`; reuse `ExpectedVersionQuerySchema` and `DeletedRecordSchema`.
- `apps/api/src/modules/tasks/service.ts`:
  - `list`: add `asc(tasks.id)` tie-breaker, keyset cursor `{ position, created_at, id }`, `limit + 1` slicing via `slicePage`.
  - `listActive`: query `tasks` joined with `projectMembers` + `projects` (`eq(tasks.status, 'doing')`, `isNull(tasks.deletedAt)`, `isNull(projectMembers.deletedAt)`, `isNull(projects.deletedAt)`, `isNull(projects.archivedAt)`), ordered by `desc(tasks.updatedAt), desc(tasks.id)`, keyset cursor `{ updated_at, id }`, `slicePage`.
  - `listActiveByIdsInProject`: accept `{ cursor?: string; limit?: number }`, add `asc(tasks.id)` tie-breaker and keyset pagination returning `{ items: Task[], next_cursor: string | null }`.
  - Enforce `assertProjectMember(transaction, userId, projectId, { lock: 'share', requireUnarchived: true })` and in-tx `FOR UPDATE` locking inside `create`, `update`, `remove`, `move` (locking source + target projects in sorted `id` order with `requireUnarchived: true`), `duplicate`, and `reorder`.
- `apps/api/src/modules/tasks/index.ts`: register `GET /tasks/active` before `/tasks/:taskId`; update `GET /projects/:projectId/tasks` response to `PaginatedTasksSchema`.
- Update `apps/api/tests/helpers.ts` tasks fake for keyset cursor filtering, `archivedAt` checks, and `listActive` join projection.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/modules/tasks-model.test.ts apps/api/tests/modules/tasks.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/tasks apps/api/tests/helpers.ts apps/api/tests/modules/tasks-model.test.ts apps/api/tests/modules/tasks.test.ts
git commit -m "feat(tasks): add cursor pagination, active tasks endpoint, archived guard, and TOCTOU locks"
```

---

### Task 4: Notes & Links API `NoteSummarySchema` (`body_preview`), Cursor Pagination, and Archived Read-Only Policy

**Files:**

- Modify: `apps/api/src/modules/notes/model.ts`
- Modify: `apps/api/src/modules/notes/service.ts`
- Modify: `apps/api/src/modules/notes/index.ts`
- Modify: `apps/api/src/modules/links/model.ts`
- Modify: `apps/api/src/modules/links/service.ts`
- Modify: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/tests/notes-links-helpers.ts`
- Modify: `apps/api/tests/modules/notes-model.test.ts`
- Modify: `apps/api/tests/modules/notes.test.ts`
- Modify: `apps/api/tests/modules/links.test.ts`

**Interfaces:**

- Consumes: `PaginationQuerySchema`, `paginatedResponseSchema`, `encodeCursor`, `decodeCursor`, `resolvePageLimit`, `slicePage` from `utils/pagination.ts`; `assertProjectMember`, `ProjectArchivedError` from `modules/projects/access.ts`; `TasksService.listActiveByIdsInProject` from `modules/tasks/service.ts`
- Produces:
  - `NOTE_BODY_PREVIEW_LENGTH = 240`, `NoteSummarySchema`, `PaginatedNoteSummariesSchema`
  - `GET /notes`, `GET /projects/:projectId/notes`, `GET /tasks/:taskId/notes` returning `{ items: NoteSummary[], next_cursor: string | null }` with `?cursor=&limit=`
  - `GET /notes/:noteId/tasks` returning `{ items: Task[], next_cursor: string | null }` with `?cursor=&limit=`
  - `POST /projects/:projectId/notes` and `POST /tasks/:taskId/notes` declaring `409: ErrorResponseSchema` for archived projects

- [x] **Step 1: Write failing tests in `notes-model.test.ts`, `notes.test.ts`, and `links.test.ts`**

Add tests for:

- `NoteSummarySchema` carries `body_preview` (max 240 chars truncated from a 400-char `body_markdown`) and omits `body_markdown` across `GET /notes`, `GET /projects/:projectId/notes`, and `GET /tasks/:taskId/notes`, while `GET /notes/:noteId` returns full verbatim `body_markdown`.
- Cursor pagination across pinned -> unpinned (`NULLS LAST` boundary) in `NotesService.listGlobal`, `NotesService.listByProject`, `LinksService.listNotesForTask`, and `LinksService.listTasksForNote`; `422` on malformed cursor or invalid `limit`.
- Archived project read-only (`409` `ProjectArchivedError`): `NotesService.create`, `update`, `remove`, `move` out of or into archived project (links stay active), `LinksService.create`, `createNoteFromTask`, `remove`. Foreign archived project still returns `404`. Reads on archived project (`GET /projects/:id/notes`, `GET /notes/:id`, `GET /tasks/:id/notes`, `GET /notes/:id/tasks`) still return `200`.

- [x] **Step 2: Run notes and links tests to verify they fail**

Run: `bun test apps/api/tests/modules/notes-model.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement `NoteSummarySchema`, pagination, and archived read-only in `notes` and `links`**

- `apps/api/src/modules/notes/model.ts`: export `NOTE_BODY_PREVIEW_LENGTH = 240`, `NoteSummarySchema`, `PaginatedNoteSummariesSchema`, `ListProjectNotesQuerySchema = PaginationQuerySchema`, extend `ListGlobalNotesQuerySchema` with `PaginationQuerySchema.shape`.
- `apps/api/src/modules/notes/service.ts`:
  - Add `noteSummarySelect` projecting `bodyPreview: sql<string>\`left(${notes.bodyMarkdown}, 240)\``and`toNoteSummary`.
  - Update `listGlobal`, `listByProject`, and `listActiveByIdsInProject` to accept `{ cursor?: string; limit?: number }`, apply keyset cursor `{ pinned_at, updated_at, id }` matching `(pinnedAt DESC NULLS LAST, updatedAt DESC, id DESC)`, and return `slicePage(...)` of `NoteSummary`.
  - Enforce `requireUnarchived: true` inside `create`, `update`, `move` (both source & target), and `remove`.
- `apps/api/src/modules/notes/index.ts`: update list responses to `PaginatedNoteSummariesSchema`, accept pagination query params, add `409: ErrorResponseSchema` to `POST /projects/:projectId/notes`.
- `apps/api/src/modules/links/service.ts` & `index.ts`:
  - Update `listNotesForTask` and `listTasksForNote` to forward `{ cursor, limit }` and return `{ items, next_cursor }`.
  - Enforce `requireUnarchived: true` inside `create`, `createNoteFromTask`, and `remove`.
  - Update `GET /tasks/:taskId/notes` (`PaginatedNoteSummariesSchema`) and `GET /notes/:noteId/tasks` (`PaginatedTasksSchema`) with `PaginationQuerySchema`; add `409: ErrorResponseSchema` to `POST /tasks/:taskId/notes`.
- Update `apps/api/tests/notes-links-helpers.ts` to compute `bodyPreview = note.bodyMarkdown.slice(0, 240)` on summary selects, evaluate keyset cursor filters, and return `archivedAt` in `projectMembers` selects.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/modules/notes-model.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes apps/api/src/modules/links apps/api/tests/notes-links-helpers.ts apps/api/tests/modules/notes-model.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts
git commit -m "feat(notes,links): add NoteSummary body_preview, cursor pagination, and archived guard"
```

---

### Task 5: OpenAPI Spec Export, Live Neon `dev` Verification, Docs Sync, and Full Quality Gates

**Files:**

- Modify: `packages/api-spec/openapi.json`
- Modify: `apps/api/tests/app.test.ts`
- Modify: `PRODUCT.md`
- Modify: `TASK.md`

**Interfaces:**

- Consumes: all finalized routes/schemas from Tasks 1-4
- Produces: up-to-date `packages/api-spec/openapi.json` ready for `packages/api-client-dart` generation; decision log entry in `PRODUCT.md`; updated backlog ticks in `TASK.md`

- [x] **Step 1: Export OpenAPI spec and update `apps/api/tests/app.test.ts`**

Run: `bun run --cwd apps/api spec`
Update `apps/api/tests/app.test.ts` to assert:

- `/tasks/active` exists in `/openapi/json` with `project_name`, `project_icon`, `items`, `next_cursor`.
- All 7 list endpoints (`/projects`, `/projects/{projectId}/tasks`, `/tasks/active`, `/notes`, `/projects/{projectId}/notes`, `/tasks/{taskId}/notes`, `/notes/{noteId}/tasks`) expose `{ items, next_cursor }` and `cursor`/`limit` query parameters.
- Note list schemas expose `body_preview` and do NOT expose `body_markdown`, while `/notes/{noteId}` exposes `body_markdown`.
- Zero embedded `$schema`, zero safe-integer bounds, zero `/api/auth/*` wildcard.

- [x] **Step 2: Run rollback-safe verification on live Neon `dev`**

Run a temporary scratch script via `bun --env-file=.env.local` inside a rolled-back transaction against Neon `dev` verifying:

- Keyset pagination SQL for `ProjectsService.list`, `TasksService.list`, `TasksService.listActive`, and `NotesService.listGlobal`/`listByProject` across pinned -> unpinned (`NULLS LAST`) pages with zero duplicates/skips.
- `left(body_markdown, 240)` truncation on a >500-char note.
- Archived project write guard (`ProjectArchivedError` `409`), unarchive (`200`), and delete (`200`).
- Zero leftover rows after rollback.

- [x] **Step 3: Sync `PRODUCT.md` decision log and `TASK.md`**

- Append a 2026-12-25 entry to `PRODUCT.md` §15 Decision Log recording: `NoteSummarySchema` (`body_preview` 240 chars via DB `left()`), keyset cursor pagination (`{ items, next_cursor }`, default `limit=30`, max `100`) for infinite scroll, and archived projects read-only (`409` except unarchive/delete).
- Tick completed items in `TASK.md` (the 3 Waiting On decisions, `API contract finalization`, `Active tasks endpoint`, `Harden remaining write TOCTOU`, and note live PG verification status).

- [x] **Step 4: Run all quality gates**

Run in order (checking `$LASTEXITCODE` after each):

1. `bun run --cwd apps/api typecheck`
2. `bun run --cwd apps/api test`
3. `bun run lint`
4. `bun run --cwd apps/api build:worker`
5. OpenAPI match check (`OPENAPI MATCH: true`)

Expected: all exit 0, zero failures.

- [x] **Step 5: Commit**

```bash
git add packages/api-spec/openapi.json apps/api/tests/app.test.ts PRODUCT.md TASK.md docs/plans/2026-12-25-api-contract-finalize.md
git commit -m "chore(api): export finalized OpenAPI spec and sync PRODUCT.md and TASK.md"
```
