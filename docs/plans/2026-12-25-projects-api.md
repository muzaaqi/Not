# Optimistic Concurrency and Projects API Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement optimistic concurrency (`expected_version` -> `409`) and complete Projects CRUD (`list` with archive filter and deterministic ordering, `PATCH` rename/icon/pin/archive, and `DELETE` soft delete protecting `General`) in `apps/api`, then export the updated OpenAPI spec.

**Architecture:** Extract shared HTTP domain errors (`HttpError`, `ConflictError`, `ErrorResponseSchema`) into `apps/api/src/utils/errors.ts` and shared `withAuthenticatedDb` into `apps/api/src/middleware/auth.ts` so `projects` (and upcoming `tasks`/`notes` modules) share one auth and error contract. Enforce optimistic concurrency atomically in SQL (`WHERE id = $1 AND deleted_at IS NULL AND version = $2`) after membership verification so foreign projects always return `404` and concurrent stale writes always return `409`.

**Tech Stack:** Bun 1.5.0, ElysiaJS 2 RC, Drizzle ORM 1.0 RC, Zod 4, `@elysia/openapi`, `bun test`, Biome.

**Spec:** `PRODUCT.md` (R2, R8, R10, Section 5), `AGENTS.md` (Section 6, Section 7 rules 2-11, 26-34), `TASK.md` (Phase 1 Backend: Optimistic concurrency, Projects API).

## Scope Note

The quoted Phase 1 backlog covers three independent backend deliverables plus parallel mobile/infra work. Per `writing-plans` scope rules, this plan focuses on **Plan 1 (`feat/projects-api`): Optimistic Concurrency + Complete Projects API**. Follow-up plans will cover:

1. **Plan 2 (`feat/tasks-api`):** Tasks CRUD, status transitions, 2-level subtasks, move project, duplicate, and gap-based reorder (`position` step 1024).
2. **Plan 3 (`feat/api-client-dart`):** Generated Dart client in `packages/api-client-dart` once `projects` and `tasks` contracts are committed.

## Global Constraints

- Zero code comments in source files unless explicitly requested.
- Wire JSON is `snake_case`; Drizzle properties are `camelCase`; never return raw Drizzle rows.
- One validation library in `apps/api`: Zod 4 in `model.ts` (`...Schema` + `z.infer`).
- Every route declares request and response schemas; regenerate `packages/api-spec/openapi.json` via `mise run api:spec`.
- Authorization goes through `project_members`; foreign or soft-deleted resources answer `404`, never `403` or `409`.
- Soft delete only (`deleted_at timestamptz`); no hard `DELETE`.
- Updates require `expected_version` (integer >= 1) and increment `version` atomically; mismatch answers `409`.
- All timestamps are UTC (`timestamptz` in DB, ISO 8601 strings on the wire).
- `src/app.ts` remains runtime-agnostic (no Node-only or Bun-only APIs).
- Zero AI attribution in commits; commit messages and technical artifacts in English (en-US).

## Review Focus

1. **No existence leak on stale version for foreign project:** User B sends `PATCH /projects/:id` or `DELETE /projects/:id` with a stale `expected_version` for User A's project -> must return `404` (membership check before version check), never `409`.
2. **General project protection:** Attempting `DELETE /projects/:generalId` or `PATCH /projects/:generalId` with `{ archived: true, expected_version }` -> must return `409` and leave `General` active and unarchived.
3. **No-op or whitespace-only patch rejection:** Sending `PATCH /projects/:id` with only `{ expected_version: 1 }` (no mutable fields) or `{ name: "   ", expected_version: 1 }` -> must return `422` without incrementing `version`.
4. **Archived project visibility (R2):** Archived projects are omitted from default `GET /projects`, included when `GET /projects?include_archived=true`, and still returned by direct link `GET /projects/:id`.
5. **Concurrent write race:** Two callers send `PATCH` or `DELETE` with the same `expected_version`; the atomic `WHERE version = $expectedVersion` predicate ensures the loser receives `409` instead of silently overwriting.

---

### Task 1: Shared HTTP Errors and `withAuthenticatedDb` Helper

**Files:**

- Create: `apps/api/src/utils/errors.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Modify: `apps/api/src/modules/projects/access.ts`
- Modify: `apps/api/src/modules/projects/model.ts`
- Modify: `apps/api/src/app.ts`
- Test: `apps/api/tests/app.test.ts`

**Interfaces:**

- Produces (`apps/api/src/utils/errors.ts`):
  - `export class HttpError extends Error { readonly status: number; constructor(status: number, message: string, name: string) }`
  - `export class ConflictError extends HttpError { constructor(message?: string) }` (status `409`, default `'Conflict'`)
  - `export const ErrorResponseSchema = z.object({ error: z.string() })`
- Produces (`apps/api/src/middleware/auth.ts`):
  - `export async function withAuthenticatedDb<Result>(acquireDb: DbProvider, headers: Headers, options: AuthProviderOptions, work: (db: Db, actor: ActorContext) => Promise<Result>): Promise<Result>`

- [ ] **Step 1: Write the failing test in `apps/api/tests/app.test.ts`**

Add a test asserting that throwing `ConflictError('Version conflict')` inside a route handler returns status `409`, JSON `{ error: 'Version conflict' }`, and `SECURITY_HEADERS`.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun run --cwd apps/api test tests/app.test.ts`
Expected: FAIL (`ConflictError` not found or generic `{ error: 'Conflict' }` returned).

- [ ] **Step 3: Implement shared error primitives and `withAuthenticatedDb`**

- Create `apps/api/src/utils/errors.ts` exporting `HttpError`, `ConflictError`, and `ErrorResponseSchema`.
- Update `apps/api/src/middleware/auth.ts` to import `HttpError` from `../utils/errors`, keep `UnauthorizedError extends HttpError`, and export `withAuthenticatedDb`.
- Update `apps/api/src/modules/projects/access.ts` to import `HttpError` from `../../utils/errors`.
- Update `apps/api/src/modules/projects/model.ts` to re-export or import `ErrorResponseSchema` from `../../utils/errors`.
- Update `apps/api/src/app.ts` `onError`: when `errorStatus === 409`, return `{ error: error instanceof ConflictError ? error.message : 'Conflict' }` with `set.status = 409`.

- [ ] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck` and `bun run --cwd apps/api test`
Expected: exit 0, all tests pass.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/errors.ts apps/api/src/middleware/auth.ts apps/api/src/modules/projects/access.ts apps/api/src/modules/projects/model.ts apps/api/src/app.ts apps/api/tests/app.test.ts
git commit -m "refactor(api): extract shared HTTP errors and authenticated DB helper"
```

---

### Task 2: Projects Request and Response Schemas

**Files:**

- Modify: `apps/api/src/modules/projects/model.ts`
- Create: `apps/api/tests/modules/projects-model.test.ts`

**Interfaces:**

- Produces (`apps/api/src/modules/projects/model.ts`):
  - `ListProjectsQuerySchema`: `{ include_archived: z.enum(['true', 'false']).transform((v) => v === 'true').optional() }` (with OpenAPI-safe input type)
  - `UpdateProjectBodySchema`: `{ expected_version: z.number().int().min(1), name?: trimmed 1..120, icon?: trimmed 1..32 | null, pinned?: boolean, archived?: boolean }` with `.refine(...)` requiring at least one of `name`, `icon`, `pinned`, or `archived` to be defined
  - `DeleteProjectQuerySchema`: `{ expected_version: z.coerce.number().int().min(1) }`
  - `DeletedProjectSchema`: `{ id: z.uuid(), deleted_at: z.iso.datetime(), version: z.number().int() }`
  - Inferred types: `ListProjectsQuery`, `UpdateProjectBody`, `DeleteProjectQuery`, `DeletedProject`

- [ ] **Step 1: Write the failing schema tests in `apps/api/tests/modules/projects-model.test.ts`**

Test cases:

- `UpdateProjectBodySchema` accepts valid `rename`, `icon` (string or `null`), `pinned`, and `archived` payloads with `expected_version >= 1`.
- `UpdateProjectBodySchema` rejects missing `expected_version`, `expected_version: 0`, empty object with only `expected_version`, and whitespace-only `name` or `icon`.
- `DeleteProjectQuerySchema` coerces `'3'` -> `3` and rejects `'0'`, `'-1'`, `'abc'`.
- `ListProjectsQuerySchema` defaults/parses `'true'` -> `true`, `'false'` -> `false`, and rejects `'invalid'`.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun run --cwd apps/api test tests/modules/projects-model.test.ts`
Expected: FAIL (missing exports).

- [ ] **Step 3: Implement schemas in `apps/api/src/modules/projects/model.ts`**

Keep all Zod schemas compatible with `toOpenApiSchema` (no `z.void()`, no unrepresentable transforms on output schemas; verify OpenAPI cleanliness test stays green).

- [ ] **Step 4: Run tests to verify pass**

Run: `bun run --cwd apps/api test tests/modules/projects-model.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/projects/model.ts apps/api/tests/modules/projects-model.test.ts
git commit -m "feat(projects): add update, delete, and list query Zod schemas"
```

---

### Task 3: Projects Service (`list` Archive Filter & Ordering, `update`, `remove`)

**Files:**

- Modify: `apps/api/src/modules/projects/service.ts`
- Modify: `apps/api/tests/helpers.ts`
- Modify: `apps/api/tests/modules/projects.test.ts`

**Interfaces:**

- Consumes: `ConflictError`, `ProjectNotFoundError`, `UpdateProjectBody`, `DeletedProject`
- Produces (`apps/api/src/modules/projects/service.ts`):
  - `ProjectsService.list(db: Db, userId: string, options?: { includeArchived?: boolean }): Promise<Project[]>`
  - `ProjectsService.getById(db: Db, userId: string, projectId: string): Promise<Project>` (returns archived projects by direct link)
  - `ProjectsService.create(db: Db, body: CreateProjectBody, actor: ActorContext): Promise<Project>`
  - `ProjectsService.update(db: Db, userId: string, projectId: string, body: UpdateProjectBody): Promise<Project>`
  - `ProjectsService.remove(db: Db, userId: string, projectId: string, expectedVersion: number): Promise<DeletedProject>`

- [ ] **Step 1: Extend `fakeProvider` in `apps/api/tests/helpers.ts` and write failing service tests**

Update `fakeProvider` so its in-memory rows support:

- `archivedAt` filtering when `includeArchived` is false vs true, and ordering (`isInbox DESC`, `pinnedAt DESC NULLS LAST`, `updatedAt DESC`).
- `db.update(table).set(values).where(condition).returning(...)` honoring `id`, `deletedAt IS NULL`, `isInbox`, and `version = expectedVersion` checks so concurrent/stale updates return `[]` while valid updates mutate and return the updated row.

Add unit tests in `apps/api/tests/modules/projects.test.ts` for:

- `list` hides archived projects by default, includes them when `includeArchived: true`, and orders `General` first, then pinned, then most recently updated.
- `getById` still returns an archived project for a member.
- `update` renames, updates `icon` (including clearing to `null`), pins (`pinned_at` ISO string), unpins (`pinned_at: null`), archives (`archived_at` ISO string), unarchives (`archived_at: null`), and increments `version`.
- `update` throws `ProjectNotFoundError` (`404`) when called by a non-member even with a stale `expected_version` (Review Focus #1).
- `update` throws `ConflictError` (`409`) on stale `expected_version` (Review Focus #5) and when attempting `{ archived: true }` on `General` (Review Focus #2).
- `remove` soft-deletes project and active `project_members` inside a transaction, increments `version`, and returns `{ id, deleted_at, version }`.
- `remove` throws `ProjectNotFoundError` (`404`) for foreign project even with stale `expected_version` (Review Focus #1), `ConflictError` (`409`) for `General` (Review Focus #2), and `ConflictError` (`409`) on stale `expected_version` (Review Focus #5).

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun run --cwd apps/api test tests/modules/projects.test.ts`
Expected: FAIL (`ProjectsService.update` / `ProjectsService.remove` undefined).

- [ ] **Step 3: Implement `list` options, `update`, and `remove` in `apps/api/src/modules/projects/service.ts`**

Implementation rules:

- `list`: add `isNull(projects.archivedAt)` when `!options?.includeArchived`, and `.orderBy(desc(projects.isInbox), sql`${projects.pinnedAt} DESC NULLS LAST`, desc(projects.updatedAt))`.
- `update`:
  1. Check membership and `isInbox` in one query (`innerJoin(projectMembers, ...)` where `userId`, `projectId`, `projectMembers.deletedAt IS NULL`, `projects.deletedAt IS NULL`); throw `ProjectNotFoundError` if missing.
  2. If `existing.isInbox && body.archived === true`, throw `new ConflictError('Cannot archive the General project')`.
  3. Build patch fields (`name`, `icon`, `pinnedAt`, `archivedAt`, `updatedAt: now`, `version: sql`${projects.version} + 1``).
  4. Execute atomic `db.update(projects).set(patch).where(and(eq(projects.id, projectId), isNull(projects.deletedAt), eq(projects.version, body.expected_version))).returning(projectSelect)`.
  5. If `!updated`, throw `new ConflictError('Version conflict')`.
- `remove`:
  1. Check membership and `isInbox` in one query; throw `ProjectNotFoundError` if missing.
  2. If `existing.isInbox`, throw `new ConflictError('Cannot delete the General project')`.
  3. Inside `db.transaction`:
     - Atomic `transaction.update(projects).set({ deletedAt: now, updatedAt: now, version: sql`${projects.version} + 1` }).where(and(eq(projects.id, projectId), isNull(projects.deletedAt), eq(projects.isInbox, false), eq(projects.version, expectedVersion))).returning({ id: projects.id, deletedAt: projects.deletedAt, version: projects.version })`.
     - If `!deleted || !deleted.deletedAt`, throw `new ConflictError('Version conflict')`.
     - Soft-delete active `project_members` for `projectId` (`deletedAt: now, updatedAt: now, version: sql`${projectMembers.version} + 1``).
     - Return `{ id: deleted.id, deleted_at: deleted.deletedAt.toISOString(), version: deleted.version }`.

- [ ] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck` and `bun run --cwd apps/api test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/projects/service.ts apps/api/tests/helpers.ts apps/api/tests/modules/projects.test.ts
git commit -m "feat(projects): implement optimistic concurrency, update, and soft delete"
```

---

### Task 4: Projects Routes, OpenAPI Export, Quality Gates, and `TASK.md`

**Files:**

- Modify: `apps/api/src/modules/projects/index.ts`
- Modify: `apps/api/tests/modules/projects.test.ts`
- Modify: `packages/api-spec/openapi.json` (generated via `mise run api:spec`)
- Modify: `TASK.md`

**Interfaces:**

- HTTP routes in `apps/api/src/modules/projects/index.ts`:
  - `GET /projects` (`query: ListProjectsQuerySchema`, responses `200`, `401`, `422`)
  - `GET /projects/:projectId` (`params: ProjectParamsSchema`, responses `200`, `401`, `404`, `422`)
  - `POST /projects` (`body: CreateProjectBodySchema`, responses `201`, `401`, `422`)
  - `PATCH /projects/:projectId` (`params: ProjectParamsSchema`, `body: UpdateProjectBodySchema`, responses `200`, `401`, `404`, `409`, `422`)
  - `DELETE /projects/:projectId` (`params: ProjectParamsSchema`, `query: DeleteProjectQuerySchema`, responses `200`, `401`, `404`, `409`, `422`)

- [ ] **Step 1: Write failing route integration tests in `apps/api/tests/modules/projects.test.ts`**

Test HTTP status codes, JSON shapes, and DB handle release for:

- `GET /projects` (default hides archived) and `GET /projects?include_archived=true` (returns archived).
- `PATCH /projects/:projectId` -> `200` on valid update, `422` on empty patch or whitespace name (Review Focus #3), `404` on foreign project even with stale `expected_version` (Review Focus #1), `409` on stale `expected_version` (Review Focus #5) and archiving `General` (Review Focus #2).
- `DELETE /projects/:projectId?expected_version=...` -> `200` with `{ id, deleted_at, version }`, `422` when `expected_version` missing/invalid, `404` on foreign project, `409` on `General` or stale `expected_version`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun run --cwd apps/api test tests/modules/projects.test.ts`
Expected: FAIL (404 on `PATCH` / `DELETE`).

- [ ] **Step 3: Wire routes in `apps/api/src/modules/projects/index.ts`**

Replace local `withAuthenticatedDb` with the shared helper from `../../middleware/auth`, add `query: ListProjectsQuerySchema` to `GET /projects`, and add `PATCH /:projectId` and `DELETE /:projectId` with full response schemas.

- [ ] **Step 4: Regenerate OpenAPI spec and update `TASK.md`**

Run: `bun run --cwd apps/api spec`
Update `TASK.md`: mark `Optimistic concurrency` and `Projects API` as done with date and brief summary.

- [ ] **Step 5: Run all quality gates**

Run:

1. `bun run lint`
2. `bun run --cwd apps/api typecheck && bun run --cwd apps/web typecheck && bun run --cwd apps/desktop typecheck && bun run --cwd packages/ui typecheck`
3. `bun run --cwd apps/api test`
4. `bun run --cwd apps/api build:worker`
5. Verify `packages/api-spec/openapi.json` has zero drift against live `/openapi/json` and contains `patch` and `delete` under `/projects/{projectId}` with `409` responses.

- [ ] **Step 6: Commit**

```bash
git add apps/api/src/modules/projects/index.ts apps/api/tests/modules/projects.test.ts packages/api-spec/openapi.json TASK.md
git commit -m "feat(projects): expose patch and delete routes and update OpenAPI spec"
```
