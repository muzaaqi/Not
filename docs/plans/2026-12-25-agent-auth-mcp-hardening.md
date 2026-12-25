# Agent Auth and MCP Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve every finding from the Standards, Spec, and Security Audit reviews on `feat/agent-auth-mcp` — closing the `subscriptions/listen` SSE/DB hold vulnerability, blocking `expiresIn: null` and non-`not_` prefix overrides on Better Auth key routes, bounding task descriptions in MCP projections, documenting exact limits on all 5 MCP tools, and cleaning up all duplicated helpers and smells.

**Architecture:** Harden `/mcp` by disabling `tools.listChanged` and setting `maxSubscriptions: 0`, gating `/mcp` on at least one `read` scope, and ordering unauthenticated (`401`) vs disallowed-`Origin` (`403`) checks cleanly without opening DB handles. Add Better Auth `hooks.before` guards for `/api-key/update` and `/api-key/create`. Project task lists/snapshots/subtasks/linked tasks in MCP through a compact UTF-16-safe `description_preview` (`240` chars), extract shared permission constants and `withSecurityHeaders`, flatten `resolveActorStrategy`, remove dead code in `queries.ts`, and deduplicate MCP test helpers.

**Tech Stack:** Bun 1.5.0, ElysiaJS 2 RC, Better Auth 1.7.32 + `@better-auth/api-key` 1.7.32, `@modelcontextprotocol/server` 2.6.0, Zod 4, Drizzle ORM 1.0 RC, Cloudflare Workers + Bun dual runtime.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R8, R9, R10, §10), [TASK.md](../../TASK.md) (Phase 3 Agents), [AGENTS.md](../../AGENTS.md) (§7 rules 5, 6, 11, 12, 14, 15, 16, 27, 32, 34, 40; §8; §9).

## Global Constraints

- Chat in Bahasa Indonesia; all code, identifiers, commits, PR descriptions, and docs in en-US (`AGENTS.md` rule 34).
- Zero code comments, zero `any`, zero `@ts-ignore`, zero emojis, zero AI attribution (`AGENTS.md` rules 24, 27, 32).
- Runtime-agnostic `src/app.ts`, `src/middleware/*`, `src/utils/*`, and `src/mcp/*`: no `node:*`, `bun:*`, `Buffer`, or `process.env` (`AGENTS.md` rule 11).
- Never log or return raw API keys; never expose stack traces or SQL internals in HTTP or MCP tool errors (`AGENTS.md` rules 15, 16).
- Continue on active branch `feat/agent-auth-mcp` (never commit directly to `main`).
- Zero database migrations required.

## Review Focus

1. **Modern `2026-07-28` `POST /mcp` `subscriptions/listen` request from an authenticated client**: must not open an indefinite SSE stream or retain a DB handle (`maxSubscriptions: 0` and `capabilities.tools.listChanged: false`, `releaseCount() === 1`) -> Task 1 test.
2. **Zero-scope agent key (`permissions: {}`) calling `/mcp` (`initialize` or `tools/list`)**: must return `403` with `SECURITY_HEADERS` before constructing `McpServer` -> Task 1 test.
3. **Unauthenticated `POST /mcp` with disallowed `Origin` vs authenticated `POST /mcp` with disallowed `Origin`**: unauthenticated request (no `Authorization` or `Cookie`) returns `401` with `SECURITY_HEADERS` and zero DB handle acquisitions; request carrying credentials with disallowed `Origin` returns `403` with `SECURITY_HEADERS` and zero DB handle acquisitions -> Task 1 test.
4. **Authenticated session owner calling `POST /api/auth/api-key/update` with `expiresIn: null` or `POST /api/auth/api-key/create` with `prefix: 'evil_'`**: both must be rejected (`400`) by Better Auth `hooks.before` so `maxExpiresIn: 365` and the `not_` prefix policy cannot be bypassed -> Task 2 test.
5. **Oversized `Task.description` (`10_000` chars) across `get_project_state`, `list_tasks`, `get_task.subtasks`, and `get_note.linked_tasks`**: must be projected to `description_preview` (`<= 240` chars, UTF-16 surrogate-safe) plus `description_truncated: true` with full `description` omitted, while `get_task.task` retains full `description` -> Task 3 test.

---

### Task 1: Harden `/mcp` Subscriptions, Zero-Scope Gate, Origin Ordering, and Modern CORS Headers

**Files:**

- Modify: `apps/api/src/utils/security-headers.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Modify: `apps/api/src/mcp/server.ts`
- Modify: `apps/api/src/app.ts`
- Create: `apps/api/tests/mcp/helpers.ts`
- Modify: `apps/api/tests/mcp/server.test.ts`

**Interfaces:**

- Consumes: `SECURITY_HEADERS` from `utils/security-headers.ts`, `isOriginAllowed` from `utils/env.ts`
- Produces:
  - `withSecurityHeaders(response: Response): Response` exported from `apps/api/src/utils/security-headers.ts`
  - `PERMISSIONS` shared constant object exported from `apps/api/src/middleware/auth.ts` (`projectsRead`, `projectsWrite`, `tasksRead`, `tasksWrite`, `notesRead`, `notesWrite`, `linksRead`, `linksWrite`, `projectStateRead`)
  - `hasAnyReadPermission(actor: ActorContext): boolean` and `assertActorHasAnyReadPermission(actor: ActorContext): void` exported from `apps/api/src/middleware/auth.ts`
  - Flattened `resolveActorForRequest(headers, options): Promise<(db: Db) => Promise<ActorContext | null>>` and shared `authenticateActor(db, resolve, permissions)` inside `apps/api/src/middleware/auth.ts`
  - `withAuthenticatedStreamingDb` checks `request.signal.aborted` before `acquireDb()` and supports optional `requireAnyRead?: boolean`
  - `createNotMcpHandler(db, actor)` configures `new McpServer(..., { instructions: MCP_TOOL_INSTRUCTIONS, capabilities: { tools: { listChanged: false } } })` and `createMcpHandler(..., { legacy: 'stateless', maxSubscriptions: 0 })`
  - `apps/api/src/app.ts` CORS sets `allowedHeaders: ['Content-Type', 'Authorization', 'MCP-Protocol-Version', 'Mcp-Method', 'Mcp-Name']` and `exposeHeaders: ['set-auth-token', 'Retry-After']`
  - Shared MCP test helpers in `apps/api/tests/mcp/helpers.ts`: `readAllAgent`, `parseMcpBody`, `makeProjectStateFakeDb`, `expectSecurityHeaders`

- [x] **Step 1: Create `apps/api/tests/mcp/helpers.ts` and write failing tests in `apps/api/tests/mcp/server.test.ts`**

Add tests in `server.test.ts` verifying:

- Modern `2026-07-28` `POST /mcp` with `MCP-Protocol-Version: 2026-07-28`, `Mcp-Method: subscriptions/listen`, and modern `_meta` envelope does NOT open a long-lived SSE stream and releases the DB handle (`releaseCount() === 1`).
- Agent actor with `permissions: {}` calling `POST /mcp` (`tools/list`) receives `403` with `SECURITY_HEADERS` and releases the DB handle (`releaseCount() === 1`).
- Unauthenticated `POST /mcp` (no `Authorization` or `Cookie`) with disallowed `Origin` returns `401` with `SECURITY_HEADERS` and `releaseCount() === 0`; authenticated `POST /mcp` with disallowed `Origin` returns `403` with `SECURITY_HEADERS` and `releaseCount() === 0`.
- CORS preflight allows `Mcp-Method` and `Mcp-Name`, and exposes `Retry-After`.

- [x] **Step 2: Run MCP server tests to verify they fail**

Run: `bun test apps/api/tests/mcp/server.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement `/mcp` hardening, `withSecurityHeaders`, flattened auth helpers, and shared `PERMISSIONS`**

- `apps/api/src/utils/security-headers.ts`: export `withSecurityHeaders(response: Response): Response`.
- `apps/api/src/middleware/auth.ts`:
  - Rename `raw` -> `rawPermissions` in `normalizePermissions`.
  - Export `PERMISSIONS`, `hasAnyReadPermission`, and `assertActorHasAnyReadPermission`.
  - Flatten `resolveActorStrategy` to `resolveActorForRequest` returning `Promise<(db: Db) => Promise<ActorContext | null>>` directly (no double-invoked thunk).
  - Extract `authenticateActor(db, resolve, authOptions)` shared by `withAuthenticatedDb` and `withAuthenticatedStreamingDb`.
  - In `withAuthenticatedStreamingDb`: check `if (request.signal.aborted)` before `acquireDb()`, and support `authOptions.requireAnyRead`.
- `apps/api/src/mcp/server.ts`: set `capabilities: { tools: { listChanged: false } }` on `McpServer` and `maxSubscriptions: 0` on `createMcpHandler`.
- `apps/api/src/app.ts`:
  - Import `withSecurityHeaders` from `./utils/security-headers` (delete local duplicate).
  - Update CORS `allowedHeaders` and `exposeHeaders`.
  - In `.all('/mcp', ...)`: if `origin` is present and `!isOriginAllowed(origin, getAllowedOrigins())`, throw `UnauthorizedError` when neither `authorization` nor `cookie` header is present (unless `options.resolveActorOverride` is absent? Check: when `!request.headers.get('authorization') && !request.headers.get('cookie')`, throw `UnauthorizedError`, otherwise throw `ForbiddenError`). Pass `{ requireAnyRead: true }` to `withAuthenticatedStreamingDb`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; bun test apps/api/tests/mcp/server.test.ts apps/api/tests/middleware/auth.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/utils/security-headers.ts apps/api/src/middleware/auth.ts apps/api/src/mcp/server.ts apps/api/src/app.ts apps/api/tests/mcp/helpers.ts apps/api/tests/mcp/server.test.ts
git commit -m "fix(mcp): disable subscriptions, require read scope on /mcp, harden Origin and CORS, and deduplicate auth helpers"
```

---

### Task 2: Enforce `maxExpiresIn` and `not_` Prefix Policy on Better Auth API Key Routes

**Files:**

- Modify: `apps/api/src/utils/auth.ts`
- Create: `apps/api/tests/utils/auth.test.ts`

**Interfaces:**

- Consumes: `createAuthMiddleware`, `APIError` from `better-auth/api`
- Produces:
  - `createAuth(db, config, trustedOrigins)` with `hooks.before` rejecting:
    - `ctx.path === '/api-key/update'` when `ctx.body?.expiresIn === null` (`BAD_REQUEST`: `'API key expiration cannot be removed'`)
    - `ctx.path === '/api-key/create'` when `ctx.body?.prefix !== undefined && ctx.body.prefix !== 'not_'` (`BAD_REQUEST`: `'API key prefix must be not_'`)

- [x] **Step 1: Write failing tests in `apps/api/tests/utils/auth.test.ts`**

Test via `createAuth(dummyDb, dummyAuthConfig, ['http://localhost:3001']).handler(request)`:

- `POST /api/auth/api-key/update` with `{ keyId: 'k1', expiresIn: null }` returns `400` without touching DB.
- `POST /api/auth/api-key/create` with `{ name: 'agent', prefix: 'evil_' }` returns `400` without touching DB.
- `POST /api/auth/api-key/create` with `{ name: 'agent', prefix: 'not_' }` passes the `hooks.before` guard (proceeds to Better Auth session check and returns `401` when unauthenticated, not `400`).

- [x] **Step 2: Run auth tests to verify they fail**

Run: `bun test apps/api/tests/utils/auth.test.ts`
Expected: FAIL.

- [x] **Step 3: Add `hooks.before` in `apps/api/src/utils/auth.ts`**

Import `APIError, createAuthMiddleware` from `better-auth/api` and add `hooks: { before: createAuthMiddleware(async (ctx) => { ... }) }` inside `betterAuth({...})`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; bun test apps/api/tests/utils/auth.test.ts apps/api/tests/app.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/utils/auth.ts apps/api/tests/utils/auth.test.ts
git commit -m "fix(auth): block null expiresIn on api-key update and non-not_ prefix on api-key create"
```

---

### Task 3: Bound Task Descriptions in MCP Projections, Document Tool Limits, and Clean Up Service/Route Smells

**Files:**

- Modify: `apps/api/src/modules/tasks/service/queries.ts`
- Modify: `apps/api/src/modules/projects/index.ts`
- Modify: `apps/api/src/modules/tasks/index.ts`
- Modify: `apps/api/src/modules/notes/index.ts`
- Modify: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/src/mcp/tools.ts`
- Modify: `apps/api/tests/mcp/tools.test.ts`

**Interfaces:**

- Consumes: `PERMISSIONS` from `middleware/auth.ts`, `readAllAgent` and `parseMcpBody` from `tests/mcp/helpers.ts`
- Produces:
  - `MAX_MCP_TASK_DESCRIPTION_PREVIEW_CHARS = 240` exported from `apps/api/src/mcp/tools.ts`
  - Named Zod 4 input schemas in `apps/api/src/mcp/tools.ts`: `GetProjectStateInputSchema`, `ListProjectsInputSchema`, `ListTasksInputSchema`, `GetTaskInputSchema`, `GetNoteInputSchema`
  - Compact MCP task projection (`toMcpTaskSummary`) returning `{ id, project_id, parent_id, title, status, description_preview, description_truncated, position, created_by, created_by_label, created_at, updated_at, version }` (omits full `description`) used in `get_project_state` (`in_progress`, `next_tasks`, `open_subtasks`), `list_tasks`, `get_task.subtasks`, and `get_note.linked_tasks`; `get_task.task` keeps full `description`
  - All 5 MCP tool descriptions state exact return shapes, numeric item/character limits, and required scopes (`AGENTS.md §8`)
  - `toToolErrorResult` logs unexpected non-`HttpError` errors via `console.error('[MCP Tool Unhandled Exception]:', ...)` while returning `'Internal error'`
  - All 4 REST route modules (`projects`, `tasks`, `notes`, `links`) reuse `PERMISSIONS` from `middleware/auth.ts`
  - Unused `countByStatus` export and redundant `includeSubtasks: true` alongside `onlySubtasks: true` removed from `apps/api/src/modules/tasks/service/queries.ts`

- [x] **Step 1: Write failing tests in `apps/api/tests/mcp/tools.test.ts`**

Refactor `tools.test.ts` to import `parseMcpBody` and `readAllAgent` from `./helpers`, rename `args` -> `toolArguments`, and add/update assertions verifying:

- `get_project_state`, `list_tasks`, `get_task.subtasks`, and `get_note.linked_tasks` project a `10_000`-char task `description` into `description_preview` (`<= 240` chars, UTF-16 safe) + `description_truncated: true` and omit `description`, while `get_task.task` retains full `description`.
- All 5 MCP tool descriptions include their numeric item/character limits (`15`, `20`, `10`, `50`, `24,000`, `240`).
- Unexpected non-`HttpError` thrown by a tool service returns `{ isError: true, content: [{ type: 'text', text: 'Internal error' }] }` without leaking the raw error message.

- [x] **Step 2: Run MCP tools tests to verify they fail**

Run: `bun test apps/api/tests/mcp/tools.test.ts`
Expected: FAIL.

- [x] **Step 3: Implement MCP task projection, named schemas, tool limit descriptions, `PERMISSIONS` reuse, and `queries.ts` cleanup**

- Update `apps/api/src/mcp/tools.ts`, `apps/api/src/modules/tasks/service/queries.ts`, and `apps/api/src/modules/{projects,tasks,notes,links}/index.ts`.

- [x] **Step 4: Run tests and typecheck to verify pass**

Run: `bun run --cwd apps/api typecheck; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; bun test apps/api/tests/mcp/tools.test.ts apps/api/tests/modules/projects.test.ts apps/api/tests/modules/tasks.test.ts apps/api/tests/modules/notes.test.ts apps/api/tests/modules/links.test.ts`
Expected: PASS (exit 0).

- [x] **Step 5: Commit**

```bash
git add apps/api/src/modules/tasks/service/queries.ts apps/api/src/modules/projects/index.ts apps/api/src/modules/tasks/index.ts apps/api/src/modules/notes/index.ts apps/api/src/modules/links/index.ts apps/api/src/mcp/tools.ts apps/api/tests/mcp/tools.test.ts
git commit -m "refactor(mcp): bound task descriptions in MCP projections, document tool limits, and deduplicate permissions"
```

---

### Task 4: Sync `TASK.md` Production Notes and Run Full Quality Gates

**Files:**

- Modify: `TASK.md`
- Modify: `docs/plans/2026-12-25-agent-auth-mcp-hardening.md`

**Interfaces:**

- Consumes: all fixes from Tasks 1-3
- Produces: synced `TASK.md` noting `wrangler.jsonc` `NODE_ENV=production` / `observability`, `cf-connecting-ip` proxy trust check, and clean quality gates

- [x] **Step 1: Sync `TASK.md` `Production security config checks`**

Ensure `TASK.md` explicitly records the remaining deployment-only `Needs Validation` checks (`NODE_ENV=production` + `observability` in `wrangler.jsonc`, `cf-connecting-ip` proxy header stripping on Bun/Docker, Hyperdrive ID + `API_CORS_ORIGINS`, legacy `apikeys` backfill).

- [x] **Step 2: Run full quality gates**

Run in order (checking `$LASTEXITCODE` after each):

1. `bun run --cwd apps/api typecheck`
2. `bun run --cwd apps/api test`
3. `bun run lint`
4. `bun run --cwd apps/api build:worker`
5. OpenAPI drift check (`OPENAPI MATCH: True`)

Expected: all exit 0, zero failures.

- [x] **Step 3: Commit**

```bash
git add TASK.md docs/plans/2026-12-25-agent-auth-mcp-hardening.md
git commit -m "chore(mcp): sync TASK.md production checks and finalize hardening plan"
```
