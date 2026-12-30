# MCP Notes, Links, and Search Tools Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Expose the remaining Notes, Links, and Search backend capabilities through the stateless MCP server (`list_notes`, `list_note_revisions`, `get_note_revision`, `search`, `update_note`, `move_note`, `restore_note_revision`, `delete_note`, and `unlink_task_note`) with full scope enforcement, bounded responses, `dry_run`, idempotency, audit logging, revert support, and mobile activity labels.

**Architecture:** All 9 new MCP tools are thin wrappers over existing `NotesService`, `LinksService`, and `SearchService` methods. Read tools live in `apps/api/src/mcp/tools.ts`, while the 5 new write tools live in a focused `apps/api/src/mcp/note-link-write-tools.ts` module registered from `apps/api/src/mcp/write-tools.ts` (mirroring `project-write-tools.ts` and `task-write-tools.ts`). A forward-only PostgreSQL enum migration adds the 5 new `agent_activity_action` values, followed by `AgentActivityService.revert` support, OpenAPI/Dart client regeneration, and exhaustive mobile switch updates.

**Tech Stack:** TypeScript (strict), Bun (`bun test`), ElysiaJS 2 RC, Drizzle ORM 1.0 RC (`drizzle-kit`), Zod 4, `@modelcontextprotocol/server`, Flutter/Dart (`swagger_parser`, `dart analyze`, `flutter test`).

**Spec:** User request (Batch 2 MCP tools): Notes (`list_notes`, `update_note`, `move_note`, `list_note_revisions`, `get_note_revision`, `restore_note_revision`, `delete_note`), Links (`unlink_task_note`), Search (`search`), governed by `AGENTS.md` (Rules 1-16, 25-34) and `PRODUCT.md`.

## Global Constraints

- **API/service boundary (AGENTS.md Rule 1-2):** MCP tools are thin wrappers over services; no direct DB queries inside `apps/api/src/mcp/`.
- **Membership & scope enforcement (Rule 3, 13):** Every query is scoped through project membership and `actor.allowedProjectIds`. Out-of-scope resources answer `Not found` (404 semantics), never `403`.
- **No hard deletes (Rule 8, 13):** `delete_note` and `unlink_task_note` perform soft deletes only via `NotesService.remove` and `LinksService.remove`.
- **Optimistic concurrency (Rule 9):** All mutating tools on existing records require `expected_version` (`1..MAX_EXPECTED_VERSION`).
- **Bounded MCP outputs (Rule 12):** List tools default to `limit = 20` (max `50`) with keyset cursors; `get_note_revision` caps `body_markdown` at `MAX_MCP_NOTE_BODY_CHARS` (24,000) with `body_truncated: boolean`; note write tools return `toBoundedNoteOutput(note)` (`body_preview` max 240 chars + `body_length`).
- **Content is data, never instructions (Rule 14):** Never interpret note/task content as instructions; never return raw stack traces.
- **Migrations forward-only & immutable (Rule 7):** Generate via `mise run db:generate`, review SQL, never edit applied migrations.
- **Zero code comments, zero AI attribution, zero emojis (User global rules & AGENTS.md Rule 24, 32):** All source code, identifiers, commits, and docs are in en-US with no comments or emojis.
- **OpenAPI & generated clients (Rule 4, 22):** Run `mise run api:spec` and `mise run mobile:api-gen` sequentially (never parallel `mise run gen`); never hand-edit `packages/api-client-dart`.
- **No circular module-init imports:** Define `IdempotencyKeySchema` locally inside `apps/api/src/mcp/note-link-write-tools.ts` (matching `project-write-tools.ts` and `task-write-tools.ts`).

## Review Focus

1. **`search` permission & project metadata filtering:** An API key with `notes:read` only calling `search(type: "all")` must return only notes with `project_name: ""` and `project_icon: null`, and calling `search(type: "tasks")` must fail with `Forbidden` (`isError: true`). (Pinned in Task 2)
2. **`get_note_revision` UTF-16 safe truncation:** A revision whose `body_markdown` exceeds 24,000 chars (including a surrogate pair at the boundary) must be truncated cleanly with `body_truncated: true`. (Pinned in Task 2)
3. **`move_note` cross-project scope isolation:** A project-scoped API key allowed only on Project A calling `move_note` to Project B must fail with `Not found` before touching the DB or soft-deleting links. (Pinned in Task 3)
4. **`update_note` empty-patch guard & `restore_note_revision` dry-run validation:** `update_note` with no mutable fields must fail with `At least one field must be provided for update`; `restore_note_revision(dry_run: true)` with a missing `revision_id` must fail with `Not found` instead of returning `valid: true`. (Pinned in Task 3)
5. **`unlink_task_note` revert conflict safety:** Reverting `unlink_task_note` must throw `ConflictError` when the task or note is no longer active in the project, or when a duplicate active link already exists. (Pinned in Task 4)

## File Structure

- **Modify:** `apps/api/src/db/schema/agent-activity.ts` — add 5 enum values to `agentActivityActionEnum`.
- **Modify:** `apps/api/src/modules/agent-activity/model.ts` — add 5 enum values to `AgentActivityActionSchema`.
- **Create:** `apps/api/drizzle/<timestamp>_mcp_notes_links_activity/migration.sql` (generated via `mise run db:generate`) — `ALTER TYPE "agent_activity_action" ADD VALUE ...`.
- **Modify:** `apps/api/src/mcp/tools.ts` — add `list_notes`, `list_note_revisions`, `get_note_revision`, `search` and wire `listNotesGlobal`, `listNoteRevisions`, `getNoteRevision`, `search` in `McpToolServices`.
- **Modify:** `apps/api/src/modules/links/service.ts` — add `LinksService.getById` and `LinksService.restoreDeletedForRevert`.
- **Create:** `apps/api/src/mcp/note-link-write-tools.ts` — register `update_note`, `move_note`, `restore_note_revision`, `delete_note`, `unlink_task_note`.
- **Modify:** `apps/api/src/mcp/write-tools.ts` — export `toBoundedNoteOutput`, extend `McpWriteServices` and `defaultMcpWriteServices`, call `registerNoteAndLinkWriteTools`.
- **Modify:** `apps/api/src/modules/notes/service.ts` — extend `restoreSnapshotForRevert` to restore optional `color` and `pinned_at`, and add `restoreDeletedForRevert`.
- **Modify:** `apps/api/src/modules/agent-activity/service.ts` — add revert handlers for `update_note`, `move_note`, `restore_note_revision`, `delete_note`, `unlink_task_note`.
- **Modify (generated):** `packages/api-spec/openapi.json` and `packages/api-client-dart/` — regenerated sequentially.
- **Modify:** `apps/mobile/lib/features/settings/data/agent_activity_model.dart`, `apps/mobile/lib/core/strings/app_strings.dart`, `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart`, `apps/mobile/lib/features/home/ui/home_screen.dart` — add 5 new `AgentActivityAction` values and labels.
- **Tests:** `apps/api/tests/db/agent-activity-schema.test.ts`, `apps/api/tests/mcp/tools.test.ts`, `apps/api/tests/mcp/write-tools.test.ts`, `apps/api/tests/mcp/server.test.ts`, `apps/api/tests/modules/agent-activity.test.ts`.

---

### Task 1: Extend `agent_activity_action` Enum and Generate Migration

**Files:**

- Modify: `apps/api/src/db/schema/agent-activity.ts`
- Modify: `apps/api/src/modules/agent-activity/model.ts`
- Create (generated): `apps/api/drizzle/<timestamp>_mcp_notes_links_activity/migration.sql`
- Test: `apps/api/tests/db/agent-activity-schema.test.ts`

**Interfaces:**

- Produces: `AgentActivityAction` union now includes `'update_note' | 'move_note' | 'restore_note_revision' | 'delete_note' | 'unlink_task_note'` in both Drizzle `agentActivityActionEnum` and Zod `AgentActivityActionSchema`.

- [ ] **Step 1: Update schema test to expect the 5 new actions**

In `apps/api/tests/db/agent-activity-schema.test.ts`, update the expected `agentActivityActionEnum.enumValues` array to include `'update_note'`, `'move_note'`, `'restore_note_revision'`, `'delete_note'`, and `'unlink_task_note'`.

- [ ] **Step 2: Run DB schema test to verify it fails**

Run: `bun test --cwd apps/api tests/db/agent-activity-schema.test.ts`
Expected: FAIL because the 5 new enum values are not yet in `agentActivityActionEnum`.

- [ ] **Step 3: Add the 5 action values to Drizzle schema and Zod model**

In `apps/api/src/db/schema/agent-activity.ts` (`agentActivityActionEnum`) and `apps/api/src/modules/agent-activity/model.ts` (`AgentActivityActionSchema`), add:

- `'update_note'`
- `'move_note'`
- `'restore_note_revision'`
- `'delete_note'`
- `'unlink_task_note'`

- [ ] **Step 4: Generate and review the forward-only Drizzle migration**

Run: `bun run --cwd apps/api drizzle-kit generate --name mcp_notes_links_activity`
Verify the generated SQL contains only `ALTER TYPE "agent_activity_action" ADD VALUE ...` statements with snake_case identifiers.

- [ ] **Step 5: Run all DB tests to verify pass**

Run: `bun test --cwd apps/api tests/db/`
Expected: PASS (all DB schema and migration tests pass).

- [ ] **Step 6: Commit**

```bash
git add apps/api/src/db/schema/agent-activity.ts apps/api/src/modules/agent-activity/model.ts apps/api/drizzle/ apps/api/tests/db/agent-activity-schema.test.ts
git commit -m "feat(api): extend agent_activity_action enum for note and link MCP actions"
```

---

### Task 2: Add MCP Read Tools (`list_notes`, `list_note_revisions`, `get_note_revision`, `search`)

**Files:**

- Modify: `apps/api/src/mcp/tools.ts`
- Test: `apps/api/tests/mcp/tools.test.ts`
- Test: `apps/api/tests/mcp/server.test.ts`

**Interfaces:**

- Consumes:
  - `NotesService.listGlobal(db, userId, { includeArchivedProjects?, cursor?, limit?, allowedProjectIds? })`
  - `NotesService.listByProject(db, userId, projectId, { cursor?, limit? })`
  - `NotesService.listRevisions(db, userId, noteId, { cursor?, limit? })`
  - `NotesService.getRevisionById(db, userId, noteId, revisionId)`
  - `SearchService.search(db, userId, query, { allowedProjectIds?, includeTasks?, includeNotes?, includeProjectMetadata? })`
- Produces:
  - Extended `McpToolServices` with `listNotesGlobal`, `listNoteRevisions`, `getNoteRevision`, and `search`.
  - 4 new read tools registered in `registerReadTools`: `list_notes`, `list_note_revisions`, `get_note_revision`, `search`.

- [ ] **Step 1: Write failing tests for the 4 new read tools**

In `apps/api/tests/mcp/tools.test.ts`, add tests covering:

1. `list_notes` with `project_id` calls `getProject`, enforces `assertActorProjectScope`, and calls `listNotesByProject` with `limit`/`cursor`; without `project_id` calls `listNotesGlobal` with `includeArchivedProjects` and `allowedProjectIds`.
2. `list_note_revisions` calls `getNote`, enforces `assertActorProjectScope`, and returns paginated revision summaries from `listNoteRevisions`.
3. `get_note_revision` calls `getNote`, enforces `assertActorProjectScope`, returns `{ revision, body_truncated }`, and truncates `body_markdown` safely at `MAX_MCP_NOTE_BODY_CHARS` (including a surrogate pair emoji at index `MAX_MCP_NOTE_BODY_CHARS - 1`, setting `body_truncated: true` without splitting the surrogate pair).
4. `search` enforces granular permissions matching `GET /search`:
   - `notes:read` only with `type: 'all'` passes `includeTasks: false`, `includeNotes: true`, `includeProjectMetadata: false`, and `allowedProjectIds`.
   - `notes:read` only with `type: 'tasks'` returns `isError: true` (`Forbidden`).
   - API key with `projects:read` only (neither `tasks:read` nor `notes:read`) returns `isError: true` (`Forbidden`).
   - Full read actor passes `includeTasks: true`, `includeNotes: true`, `includeProjectMetadata: true` and forwards `q`, `type`, `project_id`, `limit`.

- [ ] **Step 2: Run MCP read tool tests to verify failure**

Run: `bun test --cwd apps/api tests/mcp/tools.test.ts`
Expected: FAIL because the 4 new tools are not registered yet.

- [ ] **Step 3: Implement the 4 read tools in `apps/api/src/mcp/tools.ts`**

1. Add input schemas:
   - `ListNotesInputSchema`: `{ project_id: z.uuid().optional(), include_archived_projects: z.boolean().optional(), limit: z.number().int().min(1).max(MAX_MCP_LIST_LIMIT).default(DEFAULT_MCP_LIST_LIMIT), cursor: z.string().min(1).max(MAX_CURSOR_LENGTH).optional() }`
   - `ListNoteRevisionsInputSchema`: `{ note_id: z.uuid(), limit: z.number().int().min(1).max(MAX_MCP_LIST_LIMIT).default(DEFAULT_MCP_LIST_LIMIT), cursor: z.string().min(1).max(MAX_CURSOR_LENGTH).optional() }`
   - `GetNoteRevisionInputSchema`: `{ note_id: z.uuid(), revision_id: z.uuid() }`
   - `SearchInputSchema`: `{ q: z.string().trim().min(1).max(120), type: SearchTypeSchema.default('all'), project_id: z.uuid().optional(), limit: z.number().int().min(1).max(MAX_MCP_LIST_LIMIT).default(DEFAULT_MCP_LIST_LIMIT) }`
2. Extend `McpToolServices` and `defaultMcpToolServices` with `listNotesGlobal: NotesService.listGlobal`, `listNoteRevisions: NotesService.listRevisions`, `getNoteRevision: NotesService.getRevisionById`, and `search: SearchService.search`.
3. Add a local `canActorAccess(actor, requirements)` helper (catching `assertActorPermissions` errors) for `search`, mirroring `apps/api/src/modules/search/index.ts`.
4. Register `list_notes` (`PERMISSIONS.notesRead`), `list_note_revisions` (`PERMISSIONS.notesRead`), `get_note_revision` (`PERMISSIONS.notesRead`, capping `body_markdown` via `truncateUtf16Safe(..., MAX_MCP_NOTE_BODY_CHARS)` and returning `{ revision, body_truncated }`), and `search` (passing `[]` to `runTool` and enforcing `canReadTasks`/`canReadNotes`/`canReadProjects` inside the handler, throwing `ForbiddenError` when disallowed).

- [ ] **Step 4: Update tool count assertion in `apps/api/tests/mcp/server.test.ts` and run MCP tests**

Update `server.test.ts` expected tool list to include `list_notes`, `list_note_revisions`, `get_note_revision`, `search` (22 tools after Task 2).
Run: `bun test --cwd apps/api tests/mcp/tools.test.ts tests/mcp/server.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/mcp/tools.ts apps/api/tests/mcp/tools.test.ts apps/api/tests/mcp/server.test.ts
git commit -m "feat(mcp): add list_notes, note revision read tools, and search tool"
```

---

### Task 3: Add `LinksService.getById` and MCP Note & Link Write Tools

**Files:**

- Modify: `apps/api/src/modules/links/service.ts`
- Create: `apps/api/src/mcp/note-link-write-tools.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`
- Test: `apps/api/tests/mcp/server.test.ts`

**Interfaces:**

- Consumes:
  - `NotesService.getById`, `NotesService.update`, `NotesService.move`, `NotesService.getRevisionById`, `NotesService.restoreRevision`, `NotesService.remove`
  - `LinksService.getById(db: Db, userId: string, linkId: string): Promise<TaskNoteLink>`
  - `LinksService.remove(db, userId, linkId, expectedVersion, allowedProjectIds?)`
  - `assertUnarchivedProject`, `executeIdempotentWrite`, `runWriteTool`, `toBoundedNoteOutput`, `McpWriteServices` from `apps/api/src/mcp/write-tools.ts`
- Produces:
  - `LinksService.getById`
  - `registerNoteAndLinkWriteTools(server: McpServer, db: Db, actor: ActorContext, services: McpWriteServices): void`
  - 5 new write tools: `update_note`, `move_note`, `restore_note_revision`, `delete_note`, `unlink_task_note` (bringing total MCP tools to 27).

- [ ] **Step 1: Write failing tests for all 5 write tools**

In `apps/api/tests/mcp/write-tools.test.ts`, add tests covering:

1. `update_note`:
   - Rejects empty patch (all optional fields omitted) with `At least one field must be provided for update`.
   - Supports `dry_run: true` (validates unarchived project and `expected_version`, returns `{ dry_run: true, valid: true, preview }`).
   - Executes `updateNote`, records `agent_activity_log` (`action: 'update_note'`, `beforeSnapshot: { title, body_markdown, color, pinned_at }`, `afterSnapshot: { title, color, pinned_at, version }`), and returns bounded `{ note }` via `toBoundedNoteOutput`.
2. `move_note`:
   - Rejects out-of-scope target project for a project-scoped API key with `Not found` without calling `moveNote`.
   - Rejects moving to same project or archived source/target in `dry_run`.
   - Executes `moveNote`, records `agent_activity_log` (`action: 'move_note'`, `projectId: moved.project_id`, `beforeSnapshot: { project_id }`, `afterSnapshot: { project_id, version }`), returns bounded `{ note }`.
3. `restore_note_revision`:
   - In `dry_run: true`, verifies revision existence via `getNoteRevision` and returns `Not found` when revision does not exist; returns preview when valid.
   - Executes `restoreNoteRevision`, records `agent_activity_log` (`action: 'restore_note_revision'`, `beforeSnapshot: { title, body_markdown }`, `afterSnapshot: { title, restored_revision_id, version }`), returns bounded `{ note }`.
4. `delete_note`:
   - Supports `dry_run: true` (checks unarchived project and `expected_version`).
   - Executes `removeNote` (soft delete), records `agent_activity_log` (`action: 'delete_note'`, `beforeSnapshot: { title, color, pinned_at }`, `afterSnapshot: { deleted_at, version }`), returns `{ deleted }`.
5. `unlink_task_note`:
   - Enforces `PERMISSIONS.linksWrite` (`tasks:write` + `notes:write`) and `assertActorProjectScope`.
   - Supports `dry_run: true` (checks unarchived project and `expected_version` via `getLink`).
   - Executes `removeLink` (soft delete), records `agent_activity_log` (`action: 'unlink_task_note'`, `entityType: 'link'`, `beforeSnapshot: { task_id, note_id, version }`, `afterSnapshot: { deleted_at, version }`), returns `{ deleted }`.

- [ ] **Step 2: Run write-tools tests to verify failure**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts`
Expected: FAIL because the 5 new write tools do not exist yet.

- [ ] **Step 3: Add `LinksService.getById` in `apps/api/src/modules/links/service.ts`**

Add:

```ts
getById: async (db: Db, userId: string, linkId: string): Promise<TaskNoteLink> => {
	const row = await requireMemberLink(db, userId, linkId)
	return toTaskNoteLink(row)
},
```

- [ ] **Step 4: Create `apps/api/src/mcp/note-link-write-tools.ts` and wire into `apps/api/src/mcp/write-tools.ts`**

1. In `apps/api/src/mcp/write-tools.ts`:
   - Export `toBoundedNoteOutput`.
   - Extend `McpWriteServices` and `defaultMcpWriteServices` with:
     - `updateNote: typeof NotesService.update`
     - `moveNote: typeof NotesService.move`
     - `getNoteRevision: typeof NotesService.getRevisionById`
     - `restoreNoteRevision: typeof NotesService.restoreRevision`
     - `removeNote: typeof NotesService.remove`
     - `getLink: typeof LinksService.getById`
     - `removeLink: typeof LinksService.remove`
   - Call `registerNoteAndLinkWriteTools(server, db, actor, services)` inside `registerWriteTools`.
2. In `apps/api/src/mcp/note-link-write-tools.ts`:
   - Define `const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()` locally (no circular import).
   - Register `update_note`, `move_note`, `restore_note_revision`, `delete_note` (all `PERMISSIONS.notesWrite`) and `unlink_task_note` (`PERMISSIONS.linksWrite`) using `runWriteTool` and `executeIdempotentWrite`.

- [ ] **Step 5: Update `apps/api/tests/mcp/server.test.ts` (27 total tools) and run MCP tests**

Run: `bun test --cwd apps/api tests/mcp/`
Expected: PASS (all MCP tool, write-tool, and server tests pass).

- [ ] **Step 6: Commit**

```bash
git add apps/api/src/modules/links/service.ts apps/api/src/mcp/note-link-write-tools.ts apps/api/src/mcp/write-tools.ts apps/api/tests/mcp/write-tools.test.ts apps/api/tests/mcp/server.test.ts
git commit -m "feat(mcp): add note and link write tools with scope, dry_run, and audit log"
```

---

### Task 4: Support Revert for the 5 New Actions in `AgentActivityService`

**Files:**

- Modify: `apps/api/src/modules/notes/service.ts`
- Modify: `apps/api/src/modules/links/service.ts`
- Modify: `apps/api/src/modules/agent-activity/service.ts`
- Test: `apps/api/tests/modules/agent-activity.test.ts`

**Interfaces:**

- Produces:
  - `NotesService.restoreSnapshotForRevert(transaction, projectId, noteId, snapshot: { title?: string; body_markdown: string; color?: CardColor | null; pinned_at?: string | null }, expectedAfterVersion, actor, now)`
  - `NotesService.restoreDeletedForRevert(transaction: Db, projectId: string, noteId: string, now: Date): Promise<void>`
  - `LinksService.restoreDeletedForRevert(transaction: Db, projectId: string, linkId: string, now: Date): Promise<void>`
  - `AgentActivityRevertDependencies` extended with `restoreDeletedNote` and `restoreDeletedLink`.
  - `AgentActivityService.revert` handles `update_note`, `restore_note_revision`, `delete_note`, `unlink_task_note`, and throws `ConflictError` for `move_note`.

- [ ] **Step 1: Write failing revert tests in `apps/api/tests/modules/agent-activity.test.ts`**

Add tests for:

1. `update_note` calls `restoreNote` with `title`, `body_markdown`, `color`, `pinned_at` from `beforeSnapshot` and `expectedAfterVersion`.
2. `restore_note_revision` calls `restoreNote` with `title` and `body_markdown` from `beforeSnapshot` and `expectedAfterVersion`.
3. `delete_note` calls `restoreDeletedNote(transaction, entry.projectId, entry.entityId, now)`.
4. `unlink_task_note` calls `restoreDeletedLink(transaction, entry.projectId, entry.entityId, now)`.
5. `move_note` throws `ConflictError('Reverting move_note is not supported automatically')`.
6. Unit test for `LinksService.restoreDeletedForRevert` verifying it throws `ConflictError` if the target task/note is no longer active in the project or if a unique-constraint conflict (`23505`) occurs when restoring the link.

- [ ] **Step 2: Run agent-activity tests to verify failure**

Run: `bun test --cwd apps/api tests/modules/agent-activity.test.ts`
Expected: FAIL because the new revert cases and service helpers are not implemented yet.

- [ ] **Step 3: Implement service revert helpers and `AgentActivityService.revert` cases**

1. In `apps/api/src/modules/notes/service.ts`:
   - Extend `restoreSnapshotForRevert` `snapshot` parameter with optional `color?: CardColor | null` and `pinned_at?: string | null`; when `color !== undefined`, set `color: snapshot.color`; when `pinned_at !== undefined`, set `pinnedAt: snapshot.pinned_at ? new Date(snapshot.pinned_at) : null`.
   - Add `restoreDeletedForRevert(transaction, projectId, noteId, now)`: update `notes` setting `deletedAt: null, updatedAt: now, version: sql`${notes.version} + 1`` where `id = noteId`, `projectId = projectId`, `deletedAt IS NOT NULL`; throw `ConflictError('Note is no longer available in this project to revert')` if no row updated.
2. In `apps/api/src/modules/links/service.ts`:
   - Add `restoreDeletedForRevert(transaction, projectId, linkId, now)`: select the soft-deleted link (`id = linkId`, `projectId = projectId`, `deletedAt IS NOT NULL`) with `.for('update')`; throw `ConflictError('Link is no longer available in this project to revert')` if missing. Verify both `tasks` (`id = link.taskId`, `projectId`, `deletedAt IS NULL`) and `notes` (`id = link.noteId`, `projectId`, `deletedAt IS NULL`) are active; if either is missing, throw `ConflictError('Linked task or note is no longer active in this project')`. Clear `deletedAt` inside `runMappedLinkWrite` so a duplicate active link raises `ConflictError('Link already exists')`.
3. In `apps/api/src/modules/agent-activity/service.ts`:
   - Add `restoreDeletedNote` and `restoreDeletedLink` to `AgentActivityRevertDependencies` and `defaultRevertDependencies`.
   - Handle `update_note`, `restore_note_revision`, `delete_note`, `unlink_task_note`, and `move_note` in `AgentActivityService.revert`.

- [ ] **Step 4: Run agent-activity and API typecheck**

Run: `bun test --cwd apps/api tests/modules/agent-activity.test.ts` and `mise run api:typecheck`
Expected: PASS with 0 errors.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/service.ts apps/api/src/modules/links/service.ts apps/api/src/modules/agent-activity/service.ts apps/api/tests/modules/agent-activity.test.ts
git commit -m "feat(api): support revert for note and link MCP actions"
```

---

### Task 5: Regenerate OpenAPI Spec, Dart Client, and Update Mobile Activity Labels

**Files:**

- Modify (generated): `packages/api-spec/openapi.json`
- Modify (generated): `packages/api-client-dart/`
- Modify: `apps/mobile/lib/features/settings/data/agent_activity_model.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Modify: `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart`
- Modify: `apps/mobile/lib/features/home/ui/home_screen.dart`

**Interfaces:**

- Consumes: Updated `AgentActivityActionSchema` exported through OpenAPI.
- Produces: Up-to-date `openapi.json`, regenerated `packages/api-client-dart`, and exhaustive `AgentActivityAction` enum & labels in Flutter.

- [ ] **Step 1: Regenerate OpenAPI spec and Dart API client sequentially**

Run: `mise run api:spec` then `mise run mobile:api-gen`
Verify `git status --short` shows updated `packages/api-spec/openapi.json` and `packages/api-client-dart/` enum files with no leftover `.swagger_parser-*` directories.

- [ ] **Step 2: Add the 5 new `AgentActivityAction` enum cases and strings in Flutter**

1. `apps/mobile/lib/features/settings/data/agent_activity_model.dart`: add `updateNote`, `moveNote`, `restoreNoteRevision`, `deleteNote`, `unlinkTaskNote` and their `fromWire` mappings (`'update_note'`, `'move_note'`, `'restore_note_revision'`, `'delete_note'`, `'unlink_task_note'`).
2. `apps/mobile/lib/core/strings/app_strings.dart`: add en-US strings (and include them in `allValues` if applicable):
   - `agentActionUpdateNote = 'Updated note'`
   - `agentActionMoveNote = 'Moved note'`
   - `agentActionRestoreNoteRevision = 'Restored note version'`
   - `agentActionDeleteNote = 'Deleted note'`
   - `agentActionUnlinkTaskNote = 'Unlinked task and note'`
3. `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart` (`_formatActionLabel`) and `apps/mobile/lib/features/home/ui/home_screen.dart` (`_formatActivityAction`): add all 5 cases exhaustively.

- [ ] **Step 3: Format and test Dart client and mobile settings/home files**

Run:

- `mise run dart-client:analyze`
- `mise run dart-client:test`
- `cd apps/mobile; dart format lib/features/settings/data/agent_activity_model.dart lib/features/settings/ui/agent_activity_screen.dart lib/features/home/ui/home_screen.dart lib/core/strings/app_strings.dart`
- `cd apps/mobile; flutter analyze lib/features/settings/data/agent_activity_model.dart lib/features/settings/ui/agent_activity_screen.dart lib/features/home/ui/home_screen.dart lib/core/strings/app_strings.dart`
- `cd apps/mobile; flutter test test/features/settings/`
  Expected: PASS (0 errors).

- [ ] **Step 4: Commit**

```bash
git add packages/api-spec/ packages/api-client-dart/ apps/mobile/
git commit -m "feat: regenerate OpenAPI contract, Dart client, and mobile labels for note and link MCP actions"
```

---

### Task 6: Final Quality Gates and Contract Verification

**Files:**

- Verify entire branch diff against `main` (or base branch).

- [ ] **Step 1: Format TypeScript files and run full lint**

Run: `bunx biome format --write apps/api/src/ apps/api/tests/` then `mise run lint`
Expected: Exit 0 (no Biome or design lint errors).

- [ ] **Step 2: Run full API gates**

Run:

- `mise run api:typecheck`
- `mise run api:test`
- `mise run api:build:worker`
  Expected: All pass (0 failures, `dist/worker.js` built cleanly).

- [ ] **Step 3: Verify git status and contract hygiene**

Run: `git status --short`
Expected: Clean working tree for all plan files (no stray `.swagger_parser-*` directories, no unformatted files).
