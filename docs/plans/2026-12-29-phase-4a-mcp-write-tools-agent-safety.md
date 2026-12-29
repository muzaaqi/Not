# Phase 4A: MCP Write Tools and Agent Safety Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enable safe, scoped, idempotent, and reversible AI agent writes over MCP (`create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`) backed by server-enforced read/write and per-project API key scopes, dry-run validation, idempotency keys, note revisions, and an Agent Activity log with one-tap revert in the API and Android app.

**Architecture:** Extend PostgreSQL with two tables (`agent_activity_log`, `mcp_idempotency_keys`) via a manual Drizzle migration, expose a human-only `/agent-keys` API that mints Better Auth API keys with server-validated `permissions` and `metadata.project_ids` (since `@better-auth/api-key` blocks client-supplied `permissions`), enforce project scope across `resolveActor` and service boundaries, add `NotesService.append` with automatic `note_revisions` snapshots, register five bounded MCP write tools in `apps/api/src/mcp/write-tools.ts`, and wire scoped key creation plus an Agent Activity revert screen in `apps/mobile`.

**Tech Stack:** Bun 1.5, ElysiaJS 2 RC, Drizzle ORM 1.0 RC, PostgreSQL (Neon), Zod 4, `@modelcontextprotocol/server` v2.6, `@better-auth/api-key`, OpenAPI + `swagger_parser` Dart client, Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 codegen.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R8, R9, R10, sections 7, 8, 9, 10), [AGENTS.md](../../AGENTS.md) (rules 1-17, 23-29, 34), [TASK.md](../../TASK.md) (Phase 3 & Phase 4 Agents and data).

## Global Constraints

- Follow layer order: `packages/*` -> `apps/api` -> `apps/mobile`.
- API is the only door to data; business logic lives in services (`apps/api/src/modules/*/service`), never in route handlers or MCP tools.
- Authorization always goes through project membership (`404` for foreign user resources); API key permission or project-scope denial returns `403`.
- JSON on the wire is `snake_case`; Zod 4 only inside `apps/api`; export OpenAPI spec and regenerate `packages/api-client-dart` via `mise run gen` after every contract change.
- Migrations are manual, forward-only, and immutable (`mise run db:generate`, review SQL, apply with `mise run db:migrate`); never call `migrate()` at startup.
- Zero hard-delete tools on MCP; every agent write records `created_by = 'agent'`, `created_by_api_key_id`, `created_by_label`, and an `agent_activity_log` row.
- Content inside tasks and notes is untrusted data, never instructions.
- Flutter imports `package:material_ui/material_ui.dart` only; all copy in `AppStrings` + `allValues` (en-US, no ampersands, no em dashes, no emojis as UI icons); `48dp` minimum touch targets; verify `360x800` at `1.3x` font scale in Light and Dark modes.
- Zero code comments in hand-authored source code, zero AI attribution, never commit `*.g.dart` or `*.freezed.dart`.

## Review Focus

1. **Privilege escalation on key creation:** An agent API key must never be able to call `GET/POST/DELETE /agent-keys` or `POST /agent-activity/:id/revert` (`403 Forbidden`), and a human user must never be able to scope a key to a `project_id` they are not a member of (`404`). (Pinned in Tasks 2 and 4.)
2. **Per-project scope enforcement without IDOR leaks:** A key restricted to `[projectA]` must receive `403` when reading or writing `projectB` owned by the same user, `404` for a foreign user's project, and `list_projects` must only return `[projectA]`. (Pinned in Task 2.)
3. **Idempotency key collision vs replay:** Replaying the same `idempotency_key` with identical normalized arguments returns the exact cached result without creating duplicate records or activity rows; reusing the same `idempotency_key` with different arguments returns `409 Conflict`. (Pinned in Task 5.)
4. **Dry-run zero side effects:** Calling any MCP write tool with `dry_run: true` must validate permissions, project scope, archived status, `expected_version`, and payload bounds, return `{ dry_run: true, valid: true, preview }`, and leave tasks, notes, links, revisions, activity log, and idempotency tables untouched. (Pinned in Task 5.)
5. **Reverting stale or already-reverted agent activity:** Calling `POST /agent-activity/:id/revert` twice returns `409 Conflict`; reverting an `append_to_note` or `update_task` snapshots a new revision/version rather than hard-deleting history, and refuses to mutate an archived project (`409`). (Pinned in Task 4.)

---

### Task 1: Database schema and migration for `agent_activity_log` and `mcp_idempotency_keys`

**Files:**

- Create: `apps/api/src/db/schema/agent-activity.ts`
- Modify: `apps/api/src/db/schema/index.ts`
- Create: `apps/api/drizzle/<generated>_agent_activity_and_idempotency.sql` (via `mise run db:generate`)
- Test: `apps/api/tests/db/agent-activity-schema.test.ts`

**Interfaces:**

- Consumes: `users` (`db/schema/auth.ts`), `projects` (`db/schema/projects.ts`)
- Produces:
  - `agentActivityActionEnum` (`create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`)
  - `agentActivityEntityEnum` (`task`, `note`, `link`)
  - `agentActivityLog` Drizzle table (`id`, `userId`, `apiKeyId`, `apiKeyLabel`, `projectId`, `entityType`, `entityId`, `action`, `beforeSnapshot`, `afterSnapshot`, `revertedAt`, `createdAt`)
  - `mcpIdempotencyKeys` Drizzle table (`id`, `userId`, `apiKeyId`, `idempotencyKey`, `toolName`, `requestHash`, `responseJson`, `createdAt`, `expiresAt`) with unique index `mcp_idempotency_unique_idx` on `(userId, apiKeyId, toolName, idempotencyKey)`

- [ ] **Step 1: Write the failing schema test**

Create `apps/api/tests/db/agent-activity-schema.test.ts` asserting exported table names (`agent_activity_log`, `mcp_idempotency_keys`), column names (`before_snapshot`, `after_snapshot`, `reverted_at`, `idempotency_key`, `request_hash`, `response_json`, `expires_at`), and enum values.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/db/agent-activity-schema.test.ts`
Expected: FAIL (`Cannot find module '../../src/db/schema/agent-activity'`).

- [ ] **Step 3: Implement `apps/api/src/db/schema/agent-activity.ts`, export from `index.ts`, and generate Drizzle migration**

Define both tables using `snakeCase.table(...)`, `jsonb()` for snapshots/responses, `timestamp({ withTimezone: true })` for UTC times, composite indexes `(userId, createdAt, id)` for keyset pagination and `(userId, apiKeyId, toolName, idempotencyKey)` unique index for idempotency. Run `mise run db:generate` and review the generated SQL.

- [ ] **Step 4: Run test and typecheck to verify pass**

Run: `bun test apps/api/tests/db/agent-activity-schema.test.ts; mise run api:typecheck`
Expected: PASS, 0 type errors.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/db/schema/agent-activity.ts apps/api/src/db/schema/index.ts apps/api/drizzle/ apps/api/tests/db/agent-activity-schema.test.ts
git commit -m "feat(api): add agent_activity_log and mcp_idempotency_keys schema"
```

---

### Task 2: Scoped API keys (read/write, per-project) and `/agent-keys` module

**Files:**

- Modify: `apps/api/src/utils/auth.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Modify: `apps/api/src/modules/projects/access.ts`
- Modify: `apps/api/src/modules/projects/service.ts`
- Modify: `apps/api/src/app.ts`
- Create: `apps/api/src/modules/agent-keys/model.ts`
- Create: `apps/api/src/modules/agent-keys/service.ts`
- Create: `apps/api/src/modules/agent-keys/index.ts`
- Test: `apps/api/tests/modules/agent-keys.test.ts`
- Modify: `apps/api/tests/middleware/auth.test.ts`

**Interfaces:**

- Consumes: `createAuth`, `assertProjectMember`, `withAuthenticatedDb`, `apikeys` table
- Produces:
  - `ActorContext.allowedProjectIds?: string[] | null` (`null`/omitted = all projects; non-empty `string[]` = restricted to listed project UUIDs)
  - `assertActorProjectScope(actor: ActorContext, projectId: string): void` (throws `ForbiddenError` when `allowedProjectIds` is non-null and excludes `projectId`)
  - `assertHumanActor(actor: ActorContext): void` (throws `ForbiddenError` when `actor.kind !== 'human'`)
  - `hasAnyPermission(actor: ActorContext): boolean` (allows `/mcp` entry for read or write scoped keys)
  - `AgentKeysService` (`list`, `create`, `revoke`) and `agentKeysModule` mounted at `/agent-keys`:
    - `GET /agent-keys` -> `{ items: AgentKeySummary[] }`
    - `POST /agent-keys` (`{ name, scope: 'read_only' | 'read_write', project_ids?: string[] | null, expires_in_days?: number }`) -> `201` `{ api_key: AgentKeySummary, key: string }`
    - `DELETE /agent-keys/:keyId` -> `{ deleted: true, id: string }`

- [ ] **Step 1: Write failing tests for project-scoped `ActorContext` and `/agent-keys` endpoints**

Add tests in `apps/api/tests/middleware/auth.test.ts` (parsing `metadata.project_ids`, `assertActorProjectScope`, `assertHumanActor`) and create `apps/api/tests/modules/agent-keys.test.ts` testing:

- creating a `read_only` key (default) and a `read_write` key scoped to owned `project_ids`
- rejecting foreign `project_ids` with `404`
- rejecting agent API keys calling `GET/POST/DELETE /agent-keys` with `403`
- enforcing `allowedProjectIds` on `ProjectsService.list` and `assertProjectMember` (`403` for own excluded project, `404` for foreign project)

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun test apps/api/tests/middleware/auth.test.ts apps/api/tests/modules/agent-keys.test.ts`
Expected: FAIL (`agent-keys` module and `assertActorProjectScope` do not exist).

- [ ] **Step 3: Implement `enableMetadata: true`, project scope checks, and `modules/agent-keys/`**

- In `apps/api/src/utils/auth.ts`, add `enableMetadata: true` inside `apiKey({ ... })`.
- In `apps/api/src/middleware/auth.ts`, parse `metadata?.project_ids` (array of valid UUID strings) onto `ActorContext.allowedProjectIds`, add `assertActorProjectScope` and `assertHumanActor`, and add `hasAnyPermission` for `/mcp` entry.
- In `apps/api/src/modules/projects/access.ts` and `service.ts`, accept optional `allowedProjectIds` so membership is checked first (`404` for foreign projects) and then project scope (`403` for excluded owned projects), and `ProjectsService.list` filters by `inArray(projects.id, allowedProjectIds)` when set.
- Create `modules/agent-keys/{model,service,index}.ts` using Better Auth server-side `auth.api.createApiKey({ body: { userId, name, prefix: 'not_', expiresIn, permissions, metadata } })`, validating every `project_id` via `assertProjectMember`, and mount `agentKeysModule` in `apps/api/src/app.ts`.
- Run `mise run gen` to update `packages/api-spec/openapi.json` and `packages/api-client-dart`.

- [ ] **Step 4: Run tests and contract check to verify pass**

Run: `bun test apps/api/tests/middleware/auth.test.ts apps/api/tests/modules/agent-keys.test.ts; mise run api:typecheck`
Expected: PASS, 0 type errors.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/ apps/api/tests/ packages/api-spec/ packages/api-client-dart/
git commit -m "feat(api): add scoped /agent-keys endpoints and per-project actor scope"
```

---

### Task 3: Note revisions on edit and `NotesService.append`

**Files:**

- Modify: `apps/api/src/modules/notes/model.ts`
- Modify: `apps/api/src/modules/notes/service.ts`
- Test: `apps/api/tests/modules/notes-append.test.ts`

**Interfaces:**

- Consumes: `noteRevisions` (`db/schema/revisions.ts`), `NotesService` (`modules/notes/service.ts`), `ActorContext`
- Produces:
  - `AppendNoteBodySchema` (`{ expected_version, content: z.string().min(1).max(100_000), separator?: z.string().max(16) }`)
  - `NotesService.append(db: Db, userId: string, noteId: string, body: AppendNoteBody, actor: ActorContext): Promise<{ note: Note; before: { title: string; body_markdown: string } }>`
  - Automatic `note_revisions` snapshot helper `insertNoteRevision(tx, existingNote, actor)` invoked atomically on content-changing `NotesService.update` and `NotesService.append`

- [ ] **Step 1: Write failing tests for `NotesService.append` and revision snapshots**

Create `apps/api/tests/modules/notes-append.test.ts`:

- appends Markdown content with default `\n\n` separator (or no leading separator if body is empty), increments `version`, and inserts a `note_revisions` snapshot of the previous body
- rejects stale `expected_version` with `409 Conflict`
- rejects combined length exceeding `200_000` chars with `422 UnprocessableError`
- rejects archived project with `409 ProjectArchivedError`

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/notes-append.test.ts`
Expected: FAIL (`NotesService.append` does not exist).

- [ ] **Step 3: Implement revision snapshot helper and `NotesService.append`**

Inside the note row `FOR UPDATE` transaction, snapshot the pre-update `title` and `bodyMarkdown` into `note_revisions` (`revisionNumber = COALESCE(MAX(revision_number), 0) + 1`), validate combined length `<= 200_000`, update `bodyMarkdown`, `updatedAt`, and `version + 1`, and return both updated `note` and `before` snapshot.

- [ ] **Step 4: Run tests to verify they pass**

Run: `bun test apps/api/tests/modules/notes-append.test.ts apps/api/tests/modules/notes.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/ apps/api/tests/modules/notes-append.test.ts
git commit -m "feat(api): snapshot note_revisions and add NotesService.append"
```

---

### Task 4: Agent Activity log and one-tap revert API (`/agent-activity`)

**Files:**

- Create: `apps/api/src/modules/agent-activity/model.ts`
- Create: `apps/api/src/modules/agent-activity/service.ts`
- Create: `apps/api/src/modules/agent-activity/index.ts`
- Modify: `apps/api/src/app.ts`
- Test: `apps/api/tests/modules/agent-activity.test.ts`

**Interfaces:**

- Consumes: `agentActivityLog`, `tasks`, `notes`, `taskNoteLinks`, `noteRevisions`, `assertProjectMember`, `assertHumanActor`
- Produces:
  - `AgentActivityService`:
    - `record(tx: Db, input: RecordAgentActivityInput): Promise<AgentActivity>`
    - `list(db: Db, userId: string, options?: { projectId?: string; limit?: number; cursor?: string }): Promise<PaginatedAgentActivity>`
    - `revert(db: Db, userId: string, activityId: string, actor: ActorContext): Promise<AgentActivity>`
  - `agentActivityModule` mounted at `/agent-activity`:
    - `GET /agent-activity` (query: `project_id?`, `limit?`, `cursor?`) -> `PaginatedAgentActivitySchema`
    - `POST /agent-activity/:activityId/revert` (human-only) -> `AgentActivitySchema`

- [ ] **Step 1: Write failing tests for `AgentActivityService` and `/agent-activity` routes**

Create `apps/api/tests/modules/agent-activity.test.ts`:

- lists agent activity with keyset pagination scoped to `actor.userId` and optional `project_id`
- reverts `create_task` (soft-deletes task), `update_task` (restores `before_snapshot` and bumps `version`), `create_note` (soft-deletes note and links), `append_to_note` (restores `before_snapshot` and writes revision), and `link_task_note` (soft-deletes link)
- rejects double revert with `409 Conflict`
- rejects revert on archived project with `409 ProjectArchivedError`
- rejects agent API keys calling `POST /agent-activity/:id/revert` with `403 Forbidden`

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/agent-activity.test.ts`
Expected: FAIL (`agent-activity` module does not exist).

- [ ] **Step 3: Implement `modules/agent-activity/`, mount in `app.ts`, and run `mise run gen`**

Implement transactional revert locking the activity row `FOR UPDATE`, verifying `revertedAt === null`, checking `assertProjectMember(..., { lock: 'share', requireUnarchived: true })`, applying the inverse state transition, and setting `revertedAt = now`. Run `mise run gen`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `bun test apps/api/tests/modules/agent-activity.test.ts; mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/agent-activity/ apps/api/src/app.ts apps/api/tests/modules/agent-activity.test.ts packages/api-spec/ packages/api-client-dart/
git commit -m "feat(api): add /agent-activity log and transactional revert endpoint"
```

---

### Task 5: MCP write tools with idempotency keys and `dry_run`

**Files:**

- Create: `apps/api/src/mcp/write-tools.ts`
- Modify: `apps/api/src/mcp/tools.ts`
- Modify: `apps/api/src/mcp/server.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`
- Modify: `apps/api/tests/mcp/server.test.ts`

**Interfaces:**

- Consumes: `TasksService`, `NotesService`, `LinksService`, `AgentActivityService`, `mcpIdempotencyKeys`, `assertActorPermissions`, `assertActorProjectScope`, `PERMISSIONS`
- Produces:
  - `registerWriteTools(server: McpServer, db: Db, actor: ActorContext, services?: McpWriteServices): void`
  - MCP tools: `create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`
  - Shared `executeIdempotentWrite({ db, actor, toolName, idempotencyKey, requestPayload, dryRun, validateDryRun, execute })` helper (SHA-256 request hash via Web Crypto `crypto.subtle.digest`, 24h TTL, `409` on key/payload mismatch)

- [ ] **Step 1: Write failing MCP write tool tests**

Create `apps/api/tests/mcp/write-tools.test.ts` covering:

- all 5 tools (`create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`) succeed with `read_write` scope and record `created_by = 'agent'` + `agent_activity_log`
- read-only key is rejected (`isError: true`, `'Forbidden'`) on every write tool
- project-scoped key is rejected (`Forbidden`) when targeting an excluded project
- `dry_run: true` validates inputs/versions/scope and returns `{ dry_run: true, valid: true, preview }` with zero DB writes
- `idempotency_key` replay with identical input returns cached payload without re-executing; same key with different input returns `isError: true` (`Conflict`)
- `server.test.ts` confirms all 10 tools (5 read + 5 write) are listed and zero delete tools exist

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun test apps/api/tests/mcp/write-tools.test.ts apps/api/tests/mcp/server.test.ts`
Expected: FAIL (`write-tools.ts` does not exist).

- [ ] **Step 3: Implement `apps/api/src/mcp/write-tools.ts` and register in `server.ts`**

- Enforce `assertActorPermissions` and `assertActorProjectScope` on both read tools (`tools.ts`) and write tools (`write-tools.ts`).
- Use Web Crypto `crypto.subtle.digest('SHA-256', ...)` for runtime-agnostic (Bun + Cloudflare Workers) canonical request hashing.
- Update `MCP_TOOL_INSTRUCTIONS` in `tools.ts` to document read + scoped write tools while keeping the strict untrusted-data framing.

- [ ] **Step 4: Run all API tests and Worker build**

Run: `bun test apps/api/tests/mcp/; mise run api:test; mise run api:build:worker`
Expected: PASS, Worker bundle builds cleanly.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/mcp/ apps/api/tests/mcp/
git commit -m "feat(api): add MCP write tools with dry_run, idempotency, and activity logging"
```

---

### Task 6: Mobile Settings scoped key UI and Agent Activity screen with one-tap revert

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Modify: `apps/mobile/lib/core/router/app_routes.dart`
- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Modify: `apps/mobile/lib/features/settings/data/api_key_model.dart`
- Modify: `apps/mobile/lib/features/settings/data/api_keys_repository.dart`
- Create: `apps/mobile/lib/features/settings/data/agent_activity_model.dart`
- Create: `apps/mobile/lib/features/settings/data/agent_activity_repository.dart`
- Modify: `apps/mobile/lib/features/settings/providers/settings_providers.dart`
- Modify: `apps/mobile/lib/features/settings/ui/settings_screen.dart`
- Create: `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart`
- Modify: `apps/mobile/test/features/settings/api_keys_repository_test.dart`
- Modify: `apps/mobile/test/features/settings/settings_screen_test.dart`
- Create: `apps/mobile/test/features/settings/agent_activity_screen_test.dart`

**Interfaces:**

- Consumes: `/agent-keys` and `/agent-activity` endpoints via `dioProvider` (or generated `apiClientProvider`), `projectsStreamProvider`, `NotSegmentedControl`, `NotBadge`, `NotButton`, `NotCard`, `NotEmptyState`, `showNotBottomSheet`
- Produces:
  - `ApiKeyScope` enum (`readOnly`, `readWrite`) and `projectIds` on `ApiKeySummary` + `createKey`
  - `AgentActivityItem`, `AgentActivityRepository` (`list`, `revert`), `agentActivityProvider`, `AgentActivityController`
  - Root-level route `/settings/agent-activity` (`AppRoutes.agentActivity`) rendering `AgentActivityScreen`

- [ ] **Step 1: Write failing mobile repository and widget tests**

- Update `api_keys_repository_test.dart` for `/agent-keys` with `scope` (`read_only` / `read_write`) and `project_ids`.
- Create `agent_activity_screen_test.dart` testing:
  - loading, empty, error with `Retry`, and populated agent activity list with agent badge
  - tapping `Revert` opens confirmation dialog, calls `revert(id)`, and updates row to `Reverted`
  - renders cleanly at `360x800` at `1.3x` font scale in Light and Dark modes without overflow

- [ ] **Step 2: Run tests to verify they fail**

Run: `Push-Location apps/mobile; flutter test test/features/settings/; Pop-Location`
Expected: FAIL (`agent_activity_screen.dart` does not exist).

- [ ] **Step 3: Implement scoped key controls, `AgentActivityScreen`, route, and strings**

- Update `_CreateApiKeySheetBody` in `settings_screen.dart` with:
  - `NotSegmentedControl<ApiKeyScope>` (`Read only` default, `Read and write`)
  - Project scope selector (`All projects` default or multi-select active projects)
- Display scope badge (`Read only` / `Read and write`) and project count badge on each `_ApiKeyRow`.
- Add `Agent activity` navigation row in `SettingsScreen` pushing `AppRoutes.agentActivity`.
- Build `AgentActivityScreen` with pull-to-refresh, `NotBadge(variant: NotBadgeVariant.agent)`, human-readable action summary, timestamp, and one-tap `Revert` action with confirmation dialog (`useRootNavigator: true`).
- Add all new strings to `AppStrings` and `AppStrings.allValues` (zero ampersands, zero em dashes, zero emojis).
- Run `mise run mobile:gen`.

- [ ] **Step 4: Run mobile tests, format, and analyzer**

Run: `Push-Location apps/mobile; dart format --output=none --set-exit-if-changed lib test; flutter analyze; flutter test test/features/settings/ test/core/strings/app_strings_test.dart test/core/router/app_router_test.dart; Pop-Location`
Expected: `0 changed`, `No issues found!`, all tests pass.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/ apps/mobile/test/
git commit -m "feat(mobile): add scoped API key creation and Agent Activity revert screen"
```

---

### Task 7: Agent usage guide, `TASK.md` updates, and full repository quality gates

**Files:**

- Create: `docs/guides/mcp-agents.md`
- Modify: `TASK.md`

**Interfaces:**

- Produces: concise MCP agent guide (`docs/guides/mcp-agents.md`) covering connection URL (`https://api.not.muzone.my.id/mcp`), scoped key creation, read/write tools, `dry_run`, `idempotency_key`, and untrusted-data hygiene; updated `TASK.md`.

- [ ] **Step 1: Write `docs/guides/mcp-agents.md` and tick completed Phase 4A items in `TASK.md`**

- Document every MCP tool, required scope, pagination/truncation limits, `dry_run`, `idempotency_key`, and how to revert agent edits in Settings -> Agent activity.
- Tick `MCP write tools`, `Scoped keys`, `Idempotency keys and dry-run for bulk writes`, `Agent activity log with one-tap revert`, and `Tool descriptions and a short usage guide for agents` in `TASK.md` with date.

- [ ] **Step 2: Run full repository quality gates**

Run:

```powershell
mise run check
mise run dart-client:analyze
mise run dart-client:test
Push-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
Pop-Location
```

Expected: all gates green, zero stale OpenAPI/Dart client diff, zero analyzer issues, all tests passing.

- [ ] **Step 3: Commit**

```bash
git add docs/guides/mcp-agents.md TASK.md
git commit -m "docs: add MCP agent usage guide and update TASK.md for Phase 4A"
```
