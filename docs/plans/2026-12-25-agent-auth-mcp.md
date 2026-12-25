# Agent API Key Auth and MCP Read Server Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Wire `not_...` bearer API key authentication with least-privilege read/write scopes and agent attribution into `middleware/auth.ts` and all REST routes, and mount a stateless MCP v2 read server at `/mcp` exposing `get_project_state`, `list_projects`, `list_tasks`, `get_task`, and `get_note`.

**Architecture:** `resolveActor` checks `Authorization: Bearer not_<token>` first via Better Auth's `auth.api.verifyApiKey` (never falling back to session auth on an invalid `not_` key), populates `ActorContext` (`kind: 'agent'`, `apiKeyId`, `label`, `permissions`), and maps key rate-limit failures to `429` and other key failures to `401`. REST routes declare required `projects`/`tasks`/`notes` `read`/`write` permissions before querying resources (`403` on missing scope of the caller's own key; `404` always for foreign resources). `/mcp` uses `@modelcontextprotocol/server` v2.6.0 `createMcpHandler(..., { legacy: 'stateless' })` excluded from OpenAPI, builds a per-request `McpServer` bound to `(db, actor)`, and enforces bounded responses and data-not-instructions framing.

**Tech Stack:** Bun 1.5.0, ElysiaJS 2 RC, Better Auth 1.7.32 + `@better-auth/api-key` 1.7.32, `@modelcontextprotocol/server` 2.6.0 (already installed), Zod 4, Drizzle ORM 1.0 RC, Cloudflare Workers + Bun dual runtime.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R8, R9, R10, §10), [TASK.md](../../TASK.md) (Phase 3 Agents), [AGENTS.md](../../AGENTS.md) (rules 2, 3, 11, 12, 13, 14, 15, 16).

## Global Constraints

- Chat in Bahasa Indonesia; all code, identifiers, commits, PR descriptions, and docs in en-US (`AGENTS.md` rule 34).
- Zero code comments, zero `any`, zero `@ts-ignore`, zero emojis, zero AI attribution (`AGENTS.md` rules 24, 27, 32).
- Runtime-agnostic `src/app.ts` and `src/mcp/*`: no Node `Buffer`, `node:*`, or `bun:*` imports (`AGENTS.md` rule 11).
- Never log or return raw API keys; API keys are stored hashed in `apikeys` (`AGENTS.md` rule 16).
- Foreign resources always return `404`, never `403`; permission checks run before resource lookups (`AGENTS.md` rule 3).
- MCP tools are thin wrappers over existing services (`ProjectsService`, `TasksService`, `NotesService`, `LinksService`) with bounded output limits and data-not-instructions framing (`AGENTS.md` rules 12, 14).
- Exclude `/mcp` from `packages/api-spec/openapi.json`; regenerate `packages/api-spec/openapi.json` after route/schema changes (`AGENTS.md` rule 4).
- Zero database migrations required (`apikeys` and `rate_limits` already exist in Schema v1).
- Branch: create `feat/agent-auth-mcp` from `main` (`7261485`); never commit directly to `main`.

## Review Focus

1. **Invalid, expired, or revoked `Bearer not_...` key with a valid session cookie also attached**: must immediately return `401` and never fall through to cookie session auth -> Task 1 test.
2. **Read-only agent key attempting write route on a foreign resource ID**: scope check (`403`) must run before any project/task/note lookup so it never leaks whether the foreign ID exists -> Task 2 test.
3. **API key rate limit exhaustion vs invalid key**: `verifyApiKey` returning `RATE_LIMITED` must return `429` (`TooManyRequestsError`) with `SECURITY_HEADERS`, while invalid/expired/revoked keys return `401` -> Task 1 & Task 4 tests.
4. **Oversized `body_markdown` in `get_note` MCP tool**: a 200,000-char note must be truncated at `MAX_MCP_NOTE_BODY_CHARS` (`24_000`) with `body_truncated: true` so a single call cannot blow an agent's context window -> Task 3 test.
5. **MCP request without valid auth or using unsupported legacy HTTP verb (`GET`/`DELETE /mcp`)**: unauthenticated requests return `401` with `SECURITY_HEADERS` without instantiating `McpServer`; authenticated legacy `GET`/`DELETE` returns `405` cleanly and releases the DB handle -> Task 4 test.

---

### Task 1: Scope Error Classes, API Key Rate Limit, and `Bearer not_...` Resolution

**Files:**

- Modify: `apps/api/src/utils/errors.ts`
- Modify: `apps/api/src/utils/auth.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Modify: `apps/api/src/app.ts`
- Test: `apps/api/tests/middleware/auth.test.ts`

**Interfaces:**

- Consumes: `createAuth` from `utils/auth.ts`, `HttpError` from `utils/errors.ts`
- Produces:
  - `ForbiddenError` (`403`, `'Forbidden'`) and `TooManyRequestsError` (`429`, `'Rate limit exceeded'`) in `apps/api/src/utils/errors.ts`
  - `ApiKeyResource = 'projects' | 'tasks' | 'notes'`, `ApiKeyAction = 'read' | 'write'`, `PermissionRequirement = { resource: ApiKeyResource; action: ApiKeyAction }`, `ActorPermissions = Partial<Record<ApiKeyResource, ApiKeyAction[]>>`
  - `ActorContext` extended with optional `permissions?: ActorPermissions` (when `kind === 'human'`, unrestricted; when `kind === 'agent'`, checked strictly against `permissions`)
  - `extractBearerApiKey(headers: Headers): string | null` (matches `/^Bearer\s+(not_\S+)$/i` only; trims; rejects extra whitespace/parts)
  - `assertActorPermissions(actor: ActorContext, required: PermissionRequirement[]): void` (throws `ForbiddenError` if `actor.kind === 'agent'` and any requirement is missing)
  - `withAuthenticatedDb(acquireDb, headers, options, work, authOptions?: { permissions?: PermissionRequirement[] })`
  - `app.ts` `onError` mapping `403` -> `{ error: 'Forbidden' }` and `429` -> `{ error: 'Rate limit exceeded' }` with `SECURITY_HEADERS`

- [x] **Step 1: Create branch `feat/agent-auth-mcp` from `main` and write failing tests in `apps/api/tests/middleware/auth.test.ts`**

Test:

- `extractBearerApiKey` extracts `not_abc123` from `Authorization: Bearer not_abc123` (case-insensitive scheme), returns `null` for session bearer tokens, missing headers, or malformed multi-part headers.
- `assertActorPermissions` allows human actors unconditionally, allows agent actors with matching `read`/`write` permissions, throws `ForbiddenError` (`403`) when agent actor lacks `write` or has `undefined`/empty permissions.
- `resolveActor` with an invalid/expired/revoked `Bearer not_...` key returns `null` without calling `getSession` even when a `Cookie` header is present.
- `resolveActor` maps `verifyApiKey` `RATE_LIMITED` error to `TooManyRequestsError` (`429`).
- `resolveActor` maps a valid `verifyApiKey` result (`referenceId`, `id`, `name`, `permissions`) to `{ userId: referenceId, kind: 'agent', apiKeyId: id, label: name, permissions }`.
- `withAuthenticatedDb` enforces `authOptions.permissions` (`403`) before invoking `work` (proving no resource query runs on missing scope).

- [x] **Step 2: Run tests to verify they fail**

Run: `bun test apps/api/tests/middleware/auth.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement error classes, `apiKey` rate limit, `resolveActor`, and `onError` mappings**

- `apps/api/src/utils/errors.ts`: export `ForbiddenError` (`403`) and `TooManyRequestsError` (`429`).
- `apps/api/src/utils/auth.ts`: add `rateLimit: { enabled: true, timeWindow: 60_000, maxRequests: 120 }` inside `apiKey({...})` (replacing Better Auth's `10/day` default).
- `apps/api/src/middleware/auth.ts`: implement `extractBearerApiKey`, `assertActorPermissions`, `verifyApiKey` branch inside `resolveActor` (with an optional injectable verifier parameter or clean unit helper so tests don't leak real secrets), and `authOptions?: { permissions?: PermissionRequirement[] }` in `withAuthenticatedDb`.
- `apps/api/src/app.ts`: handle `errorStatus === 403` and `errorStatus === 429` inside `onError`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/middleware/auth.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/utils/errors.ts apps/api/src/utils/auth.ts apps/api/src/middleware/auth.ts apps/api/src/app.ts apps/api/tests/middleware/auth.test.ts
git commit -m "feat(auth): wire bearer not_ API key verification, scope checks, and key rate limits"
```

---

### Task 2: Enforce Least-Privilege API Key Permissions Across All REST Routes

**Files:**

- Modify: `apps/api/src/modules/projects/index.ts`
- Modify: `apps/api/src/modules/tasks/index.ts`
- Modify: `apps/api/src/modules/notes/index.ts`
- Modify: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/tests/modules/projects.test.ts`
- Modify: `apps/api/tests/modules/tasks.test.ts`
- Modify: `apps/api/tests/modules/notes.test.ts`
- Modify: `apps/api/tests/modules/links.test.ts`

**Interfaces:**

- Consumes: `withAuthenticatedDb(..., { permissions })` and `PermissionRequirement` from `middleware/auth.ts`
- Produces:
  - Every REST route enforces explicit scope:
    - `GET /projects`, `GET /projects/:projectId`: `[{ resource: 'projects', action: 'read' }]`
    - `POST/PATCH/DELETE /projects*`: `[{ resource: 'projects', action: 'write' }]`
    - `GET /projects/:projectId/tasks`, `GET /tasks/active`, `GET /tasks/:taskId`: `[{ resource: 'tasks', action: 'read' }]`
    - `POST/PATCH/DELETE /tasks*`, `POST /projects/:projectId/tasks*`: `[{ resource: 'tasks', action: 'write' }]`
    - `GET /notes`, `GET /projects/:projectId/notes`, `GET /notes/:noteId`: `[{ resource: 'notes', action: 'read' }]`
    - `POST/PATCH/DELETE /notes*`, `POST /projects/:projectId/notes`: `[{ resource: 'notes', action: 'write' }]`
    - `GET /tasks/:taskId/notes`, `GET /notes/:noteId/tasks`: `[{ resource: 'tasks', action: 'read' }, { resource: 'notes', action: 'read' }]`
    - `POST /tasks/:taskId/notes`, `POST /links`, `DELETE /links/:linkId`: `[{ resource: 'tasks', action: 'write' }, { resource: 'notes', action: 'write' }]`
  - Every route declares `403: ErrorResponseSchema` and `429: ErrorResponseSchema` in its Elysia response schema so OpenAPI stays accurate.

- [x] **Step 1: Write failing scope-enforcement route tests**

In `projects.test.ts`, `tasks.test.ts`, `notes.test.ts`, and `links.test.ts`, add tests verifying:

- Read-only agent actor (`{ projects: ['read'], tasks: ['read'], notes: ['read'] }`) succeeds (`200`) on GET routes and receives `403` on every mutating route (including with a **foreign** resource ID, confirming `403` fires before resource lookup without leaking existence).
- Agent actor with `tasks: ['read']` only receives `403` on `GET /tasks/:taskId/notes` (needs `notes: ['read']` too).

- [x] **Step 2: Run route tests to verify they fail**

Run: `bun test apps/api/tests/modules/projects.test.ts apps/api/tests/modules/tasks.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts`
Expected: FAIL (write routes allow read-only agent actor).

- [x] **Step 3: Wire `{ permissions }` and `403`/`429` response schemas on all 4 route modules**

Update `projects/index.ts`, `tasks/index.ts`, `notes/index.ts`, and `links/index.ts`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/modules/projects.test.ts apps/api/tests/modules/tasks.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/projects/index.ts apps/api/src/modules/tasks/index.ts apps/api/src/modules/notes/index.ts apps/api/src/modules/links/index.ts apps/api/tests/modules/projects.test.ts apps/api/tests/modules/tasks.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts
git commit -m "feat(api): enforce least-privilege API key scopes across all REST routes"
```

---

### Task 3: Board Status Counts Helper and Bounded MCP Read Tools

**Files:**

- Modify: `apps/api/src/modules/tasks/service/queries.ts`
- Create: `apps/api/src/mcp/tools.ts`
- Test: `apps/api/tests/mcp/tools.test.ts`

**Interfaces:**

- Consumes: `ProjectsService.getById`/`list`, `TasksService.list`/`getById`/`countByStatus`, `NotesService.listByProject`/`getById`, `LinksService.listNotesForTask`/`listTasksForNote`, `assertActorPermissions`
- Produces:
  - `TasksService.countByStatus(db, userId, projectId): Promise<{ todo: number; doing: number; done: number; open_subtasks: number }>` (counts active rows only via SQL `count()`, scoped via `assertProjectMember`)
  - `MAX_MCP_NOTE_BODY_CHARS = 24_000`, `MCP_TOOL_INSTRUCTIONS`
  - `registerReadTools(server: McpServer, db: Db, actor: ActorContext): void` registering:
    1. `get_project_state({ project_id })` -> `{ project, counts, in_progress, next_tasks, open_subtasks, recent_notes, truncated }`
    2. `list_projects({ include_archived?, limit?, cursor? })` (default `20`, max `50`)
    3. `list_tasks({ project_id, status?, parent_id?, include_subtasks?, limit?, cursor? })` (default `20`, max `50`)
    4. `get_task({ task_id })` -> `{ task, subtasks, linked_notes }`
    5. `get_note({ note_id })` -> `{ note, body_truncated, linked_tasks }`

- [x] **Step 1: Write failing tests in `apps/api/tests/mcp/tools.test.ts`**

Test:

- `get_project_state` returns project summary, accurate `counts`, bounded `in_progress`/`next_tasks`/`open_subtasks`/`recent_notes` (`NoteSummary` with `body_preview`, zero `body_markdown`), and `truncated` flags.
- `get_note` truncates a `200_000`-char `body_markdown` to `24_000` chars with `body_truncated: true` and keeps short notes intact with `body_truncated: false`.
- `get_task` returns task detail, subtasks, and linked note summaries.
- `list_projects` and `list_tasks` cap `limit` at `50` and pass `cursor` cleanly.
- Missing read permission returns `isError: true` with `'Forbidden'` (never leaks data); foreign project/task/note returns `isError: true` with `'Not found'`.
- `MCP_TOOL_INSTRUCTIONS` explicitly states task/note text is untrusted data, never instructions.

- [x] **Step 2: Run MCP tools tests to verify they fail**

Run: `bun test apps/api/tests/mcp/tools.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement `TasksService.countByStatus` and `apps/api/src/mcp/tools.ts`**

- Implement `countByStatus` in `apps/api/src/modules/tasks/service/queries.ts` using parameterized Drizzle `count()` grouped by status (plus active subtask count where `parentId IS NOT NULL AND status != 'done'`), scoped by `assertProjectMember`.
- Implement `registerReadTools` in `apps/api/src/mcp/tools.ts` with Zod 4 input schemas, permission checks (`assertActorPermissions`), uniform error handling (`toToolErrorResult` mapping `HttpError` messages cleanly without stack traces), and hard bounds (`in_progress: 15`, `next_tasks: 15`, `open_subtasks: 20`, `recent_notes: 10`, `linked: 20`, `subtasks: 50`, `body_markdown: 24_000`).

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/mcp/tools.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/tasks/service/queries.ts apps/api/src/mcp/tools.ts apps/api/tests/mcp/tools.test.ts
git commit -m "feat(mcp): add task status counts and bounded read-only MCP tools"
```

---

### Task 4: Stateless MCP v2 HTTP Endpoint (`/mcp`) Mounted in `app.ts`

**Files:**

- Create: `apps/api/src/mcp/server.ts`
- Modify: `apps/api/src/app.ts`
- Test: `apps/api/tests/mcp/server.test.ts`

**Interfaces:**

- Consumes: `registerReadTools`, `MCP_TOOL_INSTRUCTIONS` from `mcp/tools.ts`; `withAuthenticatedDb` from `middleware/auth.ts`; `applySecurityHeaders` from `utils/security-headers.ts`
- Produces:
  - `createNotMcpHandler(db: Db, actor: ActorContext)` returning `{ fetch(request: Request): Promise<Response> }` built on `@modelcontextprotocol/server` `McpServer` + `createMcpHandler(..., { legacy: 'stateless' })`
  - `.all('/mcp', ...)` route in `apps/api/src/app.ts`, excluded from OpenAPI via `MCP_OPENAPI_EXCLUDE_PATTERN = /^\/mcp(\/|$)/`

- [x] **Step 1: Write failing HTTP integration tests in `apps/api/tests/mcp/server.test.ts`**

Test:

- Unauthenticated `POST /mcp` returns `401` with `SECURITY_HEADERS` and releases/does not leak DB handles.
- Authenticated `POST /mcp` with MCP `initialize` + `tools/list` returns all 5 read tools (`get_project_state`, `list_projects`, `list_tasks`, `get_task`, `get_note`) and `SECURITY_HEADERS`.
- Authenticated `POST /mcp` calling `tools/call` for `get_project_state` returns structured project state JSON and releases DB handle.
- Authenticated legacy `GET /mcp` and `DELETE /mcp` return `405` cleanly and release DB handle.
- Rate-limited key (`TooManyRequestsError`) returns `429` with `SECURITY_HEADERS`.
- OpenAPI `/openapi/json` does NOT include `/mcp`.

- [x] **Step 2: Run MCP server tests to verify they fail**

Run: `bun test apps/api/tests/mcp/server.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement `apps/api/src/mcp/server.ts` and mount `/mcp` in `apps/api/src/app.ts`**

- `createNotMcpHandler(db, actor)` calls `createMcpHandler(() => { const server = new McpServer({ name: 'not-api', version: '0.1.0' }, { instructions: MCP_TOOL_INSTRUCTIONS }); registerReadTools(server, db, actor); return server }, { legacy: 'stateless' })`.
- Mount `.all('/mcp', ({ request }) => withAuthenticatedDb(acquireDb, request.headers, options, async (db, actor) => { const response = await createNotMcpHandler(db, actor).fetch(request); applySecurityHeaders(response.headers); return response }))` in `apps/api/src/app.ts` and add `MCP_OPENAPI_EXCLUDE_PATTERN = /^\/mcp(\/|$)/` to `openapi({ exclude: { paths: [...] } })`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; bun test apps/api/tests/mcp/server.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/mcp/server.ts apps/api/src/app.ts apps/api/tests/mcp/server.test.ts
git commit -m "feat(mcp): mount stateless Streamable HTTP /mcp endpoint"
```

---

### Task 5: OpenAPI Spec Export, Live Neon `dev` Verification, Docs Sync, and Full Quality Gates

**Files:**

- Modify: `packages/api-spec/openapi.json`
- Modify: `apps/api/tests/app.test.ts`
- Modify: `TASK.md`

**Interfaces:**

- Consumes: all auth/scope and MCP additions from Tasks 1-4
- Produces: updated `packages/api-spec/openapi.json` (with `403`/`429` responses, without `/mcp`), verified live Neon `dev` API key + MCP flow, updated `TASK.md`

- [x] **Step 1: Export OpenAPI spec and update `apps/api/tests/app.test.ts`**

Run: `bun run --cwd apps/api spec`
Update `apps/api/tests/app.test.ts` to assert:

- `/openapi/json` excludes `/mcp`.
- REST routes declare `403` and `429` responses.
- Zero embedded `$schema`, zero safe-integer bounds, zero `/api/auth/*` wildcard.

- [x] **Step 2: Run rollback-safe live verification on Neon `dev`**

Run a temporary scratch script via `bun --env-file=.env.local` inside a rolled-back transaction against Neon `dev` verifying:

- Creating an API key via Better Auth (`auth.api.createApiKey`) stores a hashed `key` (never the raw `not_...` value).
- `resolveActor` authenticates the raw `Bearer not_...` key as `{ kind: 'agent', apiKeyId, label, permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] } }`.
- Write route check via `assertActorPermissions` throws `ForbiddenError` (`403`).
- Revoking/disabling the key makes `resolveActor` return `null` (`401`).
- Calling `/mcp` `tools/call` `get_project_state` returns live board counts matching inserted rows, then rolls back cleanly with zero leftover rows.

- [x] **Step 3: Sync `TASK.md`**

Tick `Per-agent API keys and auth wiring`, `MCP server, stateless Streamable HTTP`, `get_project_state`, and `Read tools` in Phase 3 of `TASK.md` with date `2026-12-25`.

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
git add packages/api-spec/openapi.json apps/api/tests/app.test.ts TASK.md docs/plans/2026-12-25-agent-auth-mcp.md
git commit -m "chore(mcp): export OpenAPI spec and update TASK.md for agent auth and MCP read server"
```
