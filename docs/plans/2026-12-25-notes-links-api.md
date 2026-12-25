# Notes and Links API Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the Notes API (global recent list, per-project list, CRUD, pin, cross-project move, soft delete) and bidirectional Task-Note Links API (backlinks both ways, link/unlink, atomic create-note-from-task) in `apps/api` using the existing schema and triggers, then export the updated OpenAPI spec.

**Architecture:** Add `apps/api/src/modules/notes/{model,service,index}.ts` and `apps/api/src/modules/links/{model,service,index}.ts` mirroring the `projects` and `tasks` modules: Zod 4 schemas in `model.ts`, HTTP-free services in `service.ts`, shared `withAuthenticatedDb` from `middleware/auth.ts`, membership checks through `project_members` joined with active `projects`, and atomic `expected_version` optimistic concurrency (`409`). No database migration is required because `notes`, `task_note_links`, `enforce_no_active_links_on_move`, and `FOR SHARE` `enforce_task_note_link_same_project` are already applied on Neon `dev`.

**Tech Stack:** Bun 1.5.0, ElysiaJS 2 RC, Drizzle ORM 1.0 RC, Zod 4, `@elysia/openapi`, `bun test`, Biome.

**Spec:** `PRODUCT.md` (R4, R5, R6, R8, R10, Section 5, Section 9), `AGENTS.md` (Section 6, Section 7 rules 2-11, 26-34), `TASK.md` (Phase 2: Notes API, Link table API).

## Out of Scope

- `note_revisions` API and restore UI (tracked in Phase 4 `TASK.md`).
- Note/task counts embedded in `TaskSchema` (follow-up once mobile board consumes linked counts).
- Global fuzzy search (`pg_trgm`, tracked in Phase 4).

## Global Constraints

- Zero code comments in source files unless explicitly requested.
- Wire JSON is `snake_case`; Drizzle properties are `camelCase`; never return raw Drizzle rows.
- One validation library in `apps/api`: Zod 4 in `model.ts` (`...Schema` + `z.infer`), avoiding `.transform()` on OpenAPI-exposed schemas (`toOpenApiSchema` uses `{ io: 'output' }`).
- Preserve `body_markdown` verbatim (do NOT `.trim()` Markdown content — `PRODUCT.md` Section 9: switching modes never changes content).
- Every route declares full request and response schemas (including `409` wherever `ConflictError` can be thrown); regenerate `packages/api-spec/openapi.json` via `mise run api:spec`.
- Authorization goes through `project_members` joined with active `projects` (`deleted_at IS NULL`); foreign or soft-deleted resources answer `404`, never `403` or `409`.
- Soft delete only (`deleted_at timestamptz`); no hard `DELETE`.
- Updates and deletes require `expected_version` (`1..MAX_EXPECTED_VERSION`); mismatch answers `409`.
- All timestamps are UTC (`timestamptz` in DB, ISO 8601 strings on the wire).
- `src/app.ts` remains runtime-agnostic.
- Zero AI attribution in commits; commit messages and technical artifacts in English (en-US).
- Follow the full workflow strictly: plan approval -> execute -> independent review -> `/code-review` + `/security-audit` -> fix pass -> PR & merge.

## Review Focus

1. **No existence leak on foreign note, task, link, or target project:** User B calling any `notes` or `links` endpoint on User A's resource (even with stale `expected_version`), or User A calling `POST /links` with User B's `note_id`/`task_id` or `move` with User B's `target_project_id` -> must return `404`, never `403` or `409`.
2. **Cross-project and duplicate link rejection:** Calling `POST /links` where `task` and `note` belong to different projects (both owned by User A) -> must return `409`; creating a duplicate active link -> must catch PostgreSQL `23505` outside the aborted transaction and return `409`, never `500`.
3. **Markdown whitespace preservation:** Creating or updating a note with leading spaces, fenced `mermaid` blocks, or trailing newlines in `body_markdown` must store and return the exact unmodified string.
4. **Move note with active links:** `POST /notes/:noteId/move` must lock the note `FOR UPDATE`, verify `expected_version`, and soft-delete active `task_note_links` for `noteId` BEFORE updating `notes.project_id` (so `enforce_no_active_links_on_move` passes). Stale version must roll back without losing links.
5. **Atomic create-note-from-task (R5):** `POST /tasks/:taskId/notes` must lock the task `FOR SHARE`, create the note in `task.project_id`, and create the active `task_note_links` row in a single transaction; if the task is soft-deleted concurrently, it must return `404` and leave no orphan note.

---

### Task 1: Notes Zod Schemas

**Files:**

- Create: `apps/api/src/modules/notes/model.ts`
- Create: `apps/api/tests/modules/notes-model.test.ts`

**Interfaces:**

- Consumes: `MAX_EXPECTED_VERSION`, `ErrorResponseSchema` from `../../utils/errors`
- Produces (`apps/api/src/modules/notes/model.ts`):
  - `NoteSchema`: `{ id, project_id, title, body_markdown, pinned_at, created_by, created_by_label, created_at, updated_at, version }`
  - `ProjectNotesParamsSchema`: `{ projectId: z.uuid() }`
  - `NoteParamsSchema`: `{ noteId: z.uuid() }`
  - `ListGlobalNotesQuerySchema`: `{ include_archived_projects?: z.enum(['true', 'false']) }`
  - `CreateNoteBodySchema`: `{ title: trimmed 1..200, body_markdown?: z.string().max(200_000), pinned?: z.boolean() }`
  - `UpdateNoteBodySchema`: `{ expected_version: int 1..MAX_EXPECTED_VERSION, title?: trimmed 1..200, body_markdown?: z.string().max(200_000), pinned?: z.boolean() }` with `.refine(...)` requiring at least one mutable field
  - `MoveNoteBodySchema`: `{ expected_version: int 1..MAX_EXPECTED_VERSION, target_project_id: z.uuid() }`
  - `DeleteNoteQuerySchema`: `{ expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION) }`
  - `DeletedNoteSchema`: `{ id: z.uuid(), deleted_at: z.iso.datetime(), version: z.number().int() }`
  - Inferred types for each schema

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/notes-model.test.ts`**

Verify:

- `CreateNoteBodySchema` trims `title`, rejects whitespace `title`, preserves leading/trailing whitespace and newlines in `body_markdown` (Review Focus #3), rejects `body_markdown` > `200_000` chars.
- `UpdateNoteBodySchema` rejects missing/0/`2_147_483_647` `expected_version`, rejects no-op patch, preserves `body_markdown` verbatim.
- `MoveNoteBodySchema` and `DeleteNoteQuerySchema` enforce UUID and `expected_version` bounds.
- `ListGlobalNotesQuerySchema` accepts `'true'`, `'false'`, omitted, and rejects `'yes'`.

- [ ] **Step 2: Run test to verify failure**

Run: `bun run --cwd apps/api test tests/modules/notes-model.test.ts`
Expected: FAIL (module not found).

- [ ] **Step 3: Implement `apps/api/src/modules/notes/model.ts`**

Keep `title` trimmed (`1..200`), `body_markdown` untrimmed (`max 200_000`), and `include_archived_projects` as `z.enum(['true', 'false']).optional()` (no `.transform()`).

- [ ] **Step 4: Run typecheck and tests**

Run: `bun run --cwd apps/api typecheck && bun run --cwd apps/api test tests/modules/notes-model.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/model.ts apps/api/tests/modules/notes-model.test.ts
git commit -m "feat(notes): add note Zod schemas"
```

---

### Task 2: Notes Service (`listGlobal`, `listByProject`, `getById`, `create`, `update`, `move`, `remove`)

**Files:**

- Create: `apps/api/src/modules/notes/service.ts`
- Create: `apps/api/tests/notes-links-helpers.ts`
- Create: `apps/api/tests/modules/notes.test.ts`

**Interfaces:**

- Consumes: `assertProjectMember` (`modules/projects/access.ts`), `ConflictError`, `HttpError` (`utils/errors.ts`), schemas/types from `modules/notes/model.ts`
- Produces (`apps/api/src/modules/notes/service.ts`):
  - `export class NoteNotFoundError extends HttpError` (`404`)
  - `export const noteSelect` and `export function toNote(row: NoteWireRow): Note` (reused by `links/service.ts`)
  - `NotesService.listGlobal(db: Db, userId: string, options?: { includeArchivedProjects?: boolean }): Promise<Note[]>` (limit `100`, ordered `pinned_at DESC NULLS LAST, updated_at DESC`)
  - `NotesService.listByProject(db: Db, userId: string, projectId: string): Promise<Note[]>` (limit `200`, ordered `pinned_at DESC NULLS LAST, updated_at DESC`)
  - `NotesService.getById(db: Db, userId: string, noteId: string): Promise<Note>`
  - `NotesService.create(db: Db, projectId: string, body: CreateNoteBody, actor: ActorContext): Promise<Note>`
  - `NotesService.update(db: Db, userId: string, noteId: string, body: UpdateNoteBody): Promise<Note>` (preserves existing `pinnedAt` when repeated `pinned: true` is sent)
  - `NotesService.move(db: Db, userId: string, noteId: string, body: MoveNoteBody): Promise<Note>`
  - `NotesService.remove(db: Db, userId: string, noteId: string, expectedVersion: number): Promise<DeletedNote>`

- [ ] **Step 1: Create `apps/api/tests/notes-links-helpers.ts` and write failing tests in `apps/api/tests/modules/notes.test.ts`**

Keep the new in-memory fake isolated in `apps/api/tests/notes-links-helpers.ts` (avoiding further growth of `tests/helpers.ts`). Simulate `projects`, `projectMembers`, `tasks`, `notes`, `taskNoteLinks`, `.for('share' | 'update')`, transaction snapshot/rollback, `enforce_no_active_links_on_move` on `notes.project_id`, and unique violation `23505` on active `(task_id, note_id)` links.

Test cases:

- `toNote` maps `snake_case` with ISO timestamps.
- `listGlobal` hides notes from archived and soft-deleted projects by default, includes archived when `includeArchivedProjects: true`, orders pinned then recent, never leaks foreign notes.
- `listByProject` returns `404` for foreign/deleted project, orders pinned then recent.
- `getById` returns `404` for foreign user or soft-deleted project.
- `create` preserves `body_markdown` verbatim, sets `pinned_at` when `pinned: true`, attributes `actor`, returns `404` for foreign project.
- `update` enforces membership before version check (`404` even with stale `expected_version`), returns `409` on stale version, preserves `pinned_at` on repeated `pinned: true`, preserves `body_markdown` verbatim.
- `move` locks note `FOR UPDATE`, cleans active `task_note_links` before updating `notes.project_id`, increments `version`, rejects foreign note or foreign `target_project_id` with `404`, rejects same project or stale version with `409` without losing links (Review Focus #1, #4).
- `remove` atomically soft-deletes note and active `task_note_links`, returns `404` for foreign note and `409` for stale version.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun run --cwd apps/api test tests/modules/notes.test.ts`
Expected: FAIL (module not found).

- [ ] **Step 3: Implement `apps/api/src/modules/notes/service.ts`**

Use `assertProjectMember(db, actor.userId, projectId)` in `create` (no redundant `userId` parameter). Keep `requireMemberNote` as a single join across `notes`, `projectMembers`, and `projects` (`deleted_at IS NULL` on all three). In `move`, lock note `FOR UPDATE`, re-check `version`, soft-delete active `task_note_links` for `noteId`, then update `notes.projectId`.

- [ ] **Step 4: Run typecheck and tests**

Run: `bun run --cwd apps/api typecheck && bun run --cwd apps/api test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/service.ts apps/api/tests/notes-links-helpers.ts apps/api/tests/modules/notes.test.ts
git commit -m "feat(notes): implement notes service CRUD, pin, move, and soft delete"
```

---

### Task 3: Links Zod Schemas and Service

**Files:**

- Create: `apps/api/src/modules/links/model.ts`
- Create: `apps/api/src/modules/links/service.ts`
- Create: `apps/api/tests/modules/links.test.ts`

**Interfaces:**

- Consumes: `toNote`, `noteSelect`, `NoteNotFoundError`, `CreateNoteBodySchema` (`modules/notes/{model,service}.ts`), `toTask`, `taskSelect`, `TaskNotFoundError` (`modules/tasks/service.ts`), `ConflictError`, `HttpError`, `MAX_EXPECTED_VERSION`, `ErrorResponseSchema` (`utils/errors.ts`)
- Produces:
  - `apps/api/src/modules/links/model.ts`:
    - `TaskNoteLinkSchema`: `{ id, project_id, task_id, note_id, created_by, created_by_label, created_at, updated_at, version }`
    - `CreateLinkBodySchema`: `{ task_id: z.uuid(), note_id: z.uuid() }`
    - `CreateNoteFromTaskBodySchema`: same shape as `CreateNoteBodySchema`
    - `NoteFromTaskResultSchema`: `{ note: NoteSchema, link: TaskNoteLinkSchema }`
    - `LinkParamsSchema`: `{ linkId: z.uuid() }`
    - `DeleteLinkQuerySchema`: `{ expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION) }`
    - `DeletedLinkSchema`: `{ id: z.uuid(), deleted_at: z.iso.datetime(), version: z.number().int() }`
  - `apps/api/src/modules/links/service.ts`:
    - `export class LinkNotFoundError extends HttpError` (`404`)
    - `export function toTaskNoteLink(row: TaskNoteLinkWireRow): TaskNoteLink`
    - `LinksService.listNotesForTask(db: Db, userId: string, taskId: string): Promise<Note[]>` (limit `200`)
    - `LinksService.listTasksForNote(db: Db, userId: string, noteId: string): Promise<Task[]>` (limit `200`)
    - `LinksService.create(db: Db, body: CreateLinkBody, actor: ActorContext): Promise<TaskNoteLink>`
    - `LinksService.createNoteFromTask(db: Db, taskId: string, body: CreateNoteFromTaskBody, actor: ActorContext): Promise<NoteFromTaskResult>`
    - `LinksService.remove(db: Db, userId: string, linkId: string, expectedVersion: number): Promise<DeletedLink>`

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/links.test.ts`**

Test cases:

- `listNotesForTask` and `listTasksForNote` return active linked entities only (excluding soft-deleted links/notes/tasks), return `404` for foreign user or deleted parent project.
- `create` links task and note in the same project with `actor` attribution; returns `404` if either task or note belongs to another user or is deleted (Review Focus #1); returns `409` if task and note belong to different projects owned by the same user (Review Focus #2); catches `23505` outside the aborted transaction and returns `409` on duplicate active link (Review Focus #2).
- `createNoteFromTask` locks task `FOR SHARE`, creates note in `task.projectId` and links both in one transaction, attributes both to `actor`, returns `404` and inserts no note if task is missing/foreign/soft-deleted (Review Focus #5).
- `remove` verifies membership (`404` even with stale `expected_version`), atomically soft-deletes link (`409` on stale version).

- [ ] **Step 2: Run tests to verify failure**

Run: `bun run --cwd apps/api test tests/modules/links.test.ts`
Expected: FAIL (module not found).

- [ ] **Step 3: Implement `apps/api/src/modules/links/model.ts` and `apps/api/src/modules/links/service.ts`**

Check PostgreSQL error code `'23505'` (walking `error.cause` like `inbox.ts`) **outside** `db.transaction` in `LinksService.create` so PG never leaves an aborted transaction (`25P02`). Reuse `toNote`/`noteSelect` and `toTask`/`taskSelect` directly from their services.

- [ ] **Step 4: Run typecheck and tests**

Run: `bun run --cwd apps/api typecheck && bun run --cwd apps/api test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/links/model.ts apps/api/src/modules/links/service.ts apps/api/tests/modules/links.test.ts
git commit -m "feat(links): implement task-note links schemas and service"
```

---

### Task 4: Mount Routes, Full HTTP Tests, OpenAPI Export, `TASK.md`, and Quality Gates

**Files:**

- Create: `apps/api/src/modules/notes/index.ts`
- Create: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/src/app.ts`
- Modify: `apps/api/tests/modules/notes.test.ts`
- Modify: `apps/api/tests/modules/links.test.ts`
- Modify: `apps/api/tests/app.test.ts`
- Modify: `packages/api-spec/openapi.json` (generated via `bun run --cwd apps/api spec`)
- Modify: `TASK.md`

**Interfaces:**

- Routes in `apps/api/src/modules/notes/index.ts`:
  - `GET /notes` (`query: ListGlobalNotesQuerySchema`, `200`, `401`, `422`)
  - `GET /projects/:projectId/notes` (`params: ProjectNotesParamsSchema`, `200`, `401`, `404`, `422`)
  - `POST /projects/:projectId/notes` (`params`, `body: CreateNoteBodySchema`, `201`, `401`, `404`, `422`)
  - `GET /notes/:noteId` (`params: NoteParamsSchema`, `200`, `401`, `404`, `422`)
  - `PATCH /notes/:noteId` (`params`, `body: UpdateNoteBodySchema`, `200`, `401`, `404`, `409`, `422`)
  - `DELETE /notes/:noteId` (`params`, `query: DeleteNoteQuerySchema`, `200`, `401`, `404`, `409`, `422`)
  - `POST /notes/:noteId/move` (`params`, `body: MoveNoteBodySchema`, `200`, `401`, `404`, `409`, `422`)
- Routes in `apps/api/src/modules/links/index.ts`:
  - `GET /tasks/:taskId/notes` (`params: TaskParamsSchema`, `200`, `401`, `404`, `422`)
  - `POST /tasks/:taskId/notes` (`params: TaskParamsSchema`, `body: CreateNoteFromTaskBodySchema`, `201`, `401`, `404`, `422`)
  - `GET /notes/:noteId/tasks` (`params: NoteParamsSchema`, `200`, `401`, `404`, `422`)
  - `POST /links` (`body: CreateLinkBodySchema`, `201`, `401`, `404`, `409`, `422`)
  - `DELETE /links/:linkId` (`params: LinkParamsSchema`, `query: DeleteLinkQuerySchema`, `200`, `401`, `404`, `409`, `422`)

- [ ] **Step 1: Write failing HTTP route tests and OpenAPI assertions**

Cover every single one of the 12 routes for:

- `401` unauthenticated
- `404` foreign user
- `422` invalid UUID / whitespace title / empty patch
- `409` conflict paths (`PATCH`/`DELETE`/`move` note, `POST /links` cross-project/duplicate, `DELETE /links/:linkId` stale version)
- `snake_case` response keys (no `camelCase` keys)
- DB handle release (`acquired === released`)
- OpenAPI path & `409` response assertions in `apps/api/tests/app.test.ts`

- [ ] **Step 2: Run tests to verify failure**

Run: `bun run --cwd apps/api test tests/modules/notes.test.ts tests/modules/links.test.ts tests/app.test.ts`
Expected: FAIL (`404` on unmounted routes).

- [ ] **Step 3: Create `notes/index.ts`, `links/index.ts`, and mount both in `apps/api/src/app.ts`**

Reuse `withAuthenticatedDb` from `../../middleware/auth` on every route.

- [ ] **Step 4: Regenerate OpenAPI spec and update `TASK.md`**

Run: `bun run --cwd apps/api spec`
Update `TASK.md`: mark `Notes API` and `Link table API` done with date and summary.

- [ ] **Step 5: Run all quality gates**

1. `bun run lint`
2. `bun run --cwd apps/api typecheck && bun run --cwd apps/web typecheck && bun run --cwd apps/desktop typecheck && bun run --cwd packages/ui typecheck`
3. `bun run --cwd apps/api test`
4. `bun run --cwd apps/api build:worker`
5. Verify `packages/api-spec/openapi.json` matches live `/openapi/json` with zero warnings and zero `camelCase` leakage.

- [ ] **Step 6: Commit**

```bash
git add apps/api/src/modules/notes/index.ts apps/api/src/modules/links/index.ts apps/api/src/app.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts apps/api/tests/app.test.ts packages/api-spec/openapi.json TASK.md
git commit -m "feat(api): mount notes and links routes and update OpenAPI spec"
```
