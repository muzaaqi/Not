# MCP Server Improvements (Plan 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver the agreed Plan 1 MCP server and mobile improvements: separate `is_context` from `pinned_at` (with mobile `Context` badge and divider), report affected counts on deletes, include `current_version` on version conflicts, add `version` to search results, bound `create_task`/`update_task` MCP responses with optional `verbose`, exclude duplicated `context_note` from `recent_notes`, support `task_id` on `create_note`, default `duplicate_task` to `todo` with `copied_subtask_count`, and make `SKILL.md` standalone.

**Architecture:** All domain logic lives in `apps/api/src/modules/*/service*` and is shared across HTTP routes and thin MCP wrappers (`apps/api/src/mcp/*`). A single forward-only Drizzle migration adds `notes.is_context` with a partial unique index and backfills the latest pinned note per project. OpenAPI and the committed Dart client regenerate via `mise run gen`, followed by a Drift v3 schema bump and UI update in `apps/mobile`.

**Tech Stack:** ElysiaJS 2 RC, Drizzle ORM 1.0 RC + PostgreSQL (Neon), Zod 4, `@modelcontextprotocol/server`, Bun (`bun test`), Cloudflare Workers, Flutter + Drift + Riverpod 3 + Freezed 3.

**Spec:** Agreed Plan 1 from the black-box MCP evaluation discussion (Items 1, 2, 3, 4, 5, 6, 9, 11, 12; Items 7, 8, 13 deferred to Plan 2 / later; Item 10 cancelled). Governed by `AGENTS.md` (Rules 1-15, 18-34).

## Global Constraints

- **No regressions on passing guarantees:** cross-user access returns `Not found`, `reorder_tasks` stays atomic, idempotency key mismatch stays rejected, move/duplicate/delete continue handling subtasks and links safely.
- **One context note per project (`is_context`):** partial unique index `WHERE is_context AND deleted_at IS NULL`; setting `is_context: true` auto-switches from any prior context note in the same project within one transaction; `pinned_at` stays multi-pin for human UI ordering.
- **Moving a context note across projects:** `move_note` clears `is_context = false` on the moved note so it never silently overwrites or collides with the destination project's context note.
- **Both human and agent (`notes:write`) can toggle `is_context`:** agent changes record `before_snapshot` (including `previous_context_note_id`) in `agent_activity_log` so human revert works cleanly.
- **No breaking HTTP error shapes:** `Version conflict` keeps HTTP `409` with `{ error: "Version conflict (current_version: <N>)" }`.
- **Scope enforcement on `create_note(task_id)`:** passing `task_id` requires both `notes:write` and `tasks:write` plus project scope access.
- **Zero code comments, zero AI attribution, zero emojis; UI copy en-US only (`AGENTS.md` Rules 24, 25, 32).**

## Review Focus

1. **Auto-switch race or unique violation on `is_context`:** two concurrent updates or moving a context note into a project that already has one must never throw a raw 500 Postgres unique error. (Pinned in Task 1)
2. **`get_project_state` pagination accuracy after excluding `context_note`:** `truncated.recent_notes` must reflect whether more non-context notes exist, not drop a slot by filtering after `LIMIT 10`. (Pinned in Task 1)
3. **Read-only/notes-only agent passing `task_id` to `create_note`:** an agent with `notes:write` but without `tasks:write`, or pointing at a task in another project, must be rejected before creating the note. (Pinned in Task 4)
4. **Delete preview vs actual counts:** `delete_task` / `delete_note` / `delete_project` must count only active (`deleted_at IS NULL`) subtasks/links/tasks/notes, never already-deleted rows. (Pinned in Task 2)
5. **Offline Drift v3 migration on mobile:** upgrading an existing v2 SQLite database must add `is_context` with default `false` without data loss or crash. (Pinned in Task 6)
6. **Generated Dart client strict `_knownKeys` drift (`Connected apps` bug in `v0.1.0-beta.6`):** `packages/api-client-dart` throws `ArgumentError('Unexpected JSON property.')` whenever the API adds a field (such as `allowed_project_ids` on `GET /oauth/connections`) without regenerating the Dart client. Always run `mise run gen` and verify `get_oauth_connections_response200_data_item.dart` includes `allowed_project_ids`. (Pinned in Task 5)

## File Structure

- **Modify:** `apps/api/src/db/schema/notes.ts`, `apps/api/drizzle/<generated>_notes_is_context/migration.sql`
- **Modify:** `apps/api/src/modules/notes/{model,service}.ts`, `apps/api/src/modules/projects/service.ts`, `apps/api/src/modules/tasks/{model,service/mutations}.ts`, `apps/api/src/modules/links/service.ts`, `apps/api/src/modules/search/{model,service}.ts`
- **Modify:** `apps/api/src/mcp/{tools,write-tools,task-write-tools,note-link-write-tools,project-write-tools}.ts`
- **Modify:** `packages/api-spec/openapi.json`, `packages/api-client-dart/` (generated)
- **Modify:** `apps/mobile/lib/core/database/{tables,app_database}.dart`, `apps/mobile/lib/core/strings/app_strings.dart`, `apps/mobile/lib/features/notes/{data/note_model,data/notes_repository,ui/note_card,ui/note_actions_sheet,ui/note_editor_screen}.dart`, `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`
- **Modify:** `.agents/skills/not-mcp/SKILL.md`, `plugins/not-claude/skills/not-mcp/SKILL.md`, `plugins/not-antigravity/skills/not-mcp/SKILL.md`
- **Tests:** `apps/api/tests/db/schema.test.ts`, `apps/api/tests/modules/{notes,search,tasks}.test.ts`, `apps/api/tests/mcp/{tools,write-tools}.test.ts`, `apps/mobile/test/features/notes/`

---

### Task 1: Separate `is_context` from `pinned_at` and Deduplicate `get_project_state`

**Files:**

- Modify: `apps/api/src/db/schema/notes.ts`
- Create: `apps/api/drizzle/<generated>_notes_is_context/migration.sql`
- Modify: `apps/api/src/modules/notes/model.ts`, `apps/api/src/modules/notes/service.ts`
- Modify: `apps/api/src/mcp/tools.ts`, `apps/api/src/mcp/write-tools.ts`, `apps/api/src/mcp/note-link-write-tools.ts`
- Test: `apps/api/tests/db/schema.test.ts`, `apps/api/tests/modules/notes.test.ts`, `apps/api/tests/mcp/tools.test.ts`

**Interfaces:**

- Produces:
  - `notes.isContext` (`is_context boolean not null default false`) with partial unique index `notes_one_context_per_project` on `(project_id) WHERE is_context AND deleted_at IS NULL`.
  - Migration SQL includes a one-time backfill marking the most recently pinned active note per project as `is_context = true`.
  - `NoteSchema`, `NoteSummarySchema` include `is_context: z.boolean()`; `CreateNoteBodySchema` and `UpdateNoteBodySchema` accept `is_context?: z.boolean()`.
  - `NotesService.create` and `NotesService.update` clear `is_context = false` on any prior context note in the same project within the same transaction when `body.is_context === true`.
  - `NotesService.move` sets `isContext: false` on the moved note.
  - `NotesService.getProjectContextNote` filters `eq(notes.isContext, true)` (no longer `pinnedAt IS NOT NULL`).
  - `NotesService.listByProject` accepts optional `excludeNoteId?: string` so `get_project_state` excludes `context_note.id` at SQL level before `LIMIT + 1`.
  - MCP `get_project_state` accepts optional `include_context: z.boolean().default(true)`; when `false`, `context_note` is `null` and `recent_notes` is unfiltered.

- [ ] **Step 1: Write failing tests**

In `schema.test.ts`, assert `notes.isContext` exists (`is_context`, `notNull: true`) and partial unique index `notes_one_context_per_project` exists with `where`. In `notes.test.ts`, assert auto-switch when a second note sets `is_context: true` and that `move` clears `is_context`. In `mcp/tools.test.ts`, assert `get_project_state` passes `excludeNoteId: rawContextNote.id` to `listNotesByProject` (Review Focus #2) and respects `include_context: false`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/db/schema.test.ts tests/modules/notes.test.ts tests/mcp/tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Update schema, generate migration with backfill, and implement service + MCP handlers**

Add `isContext` and `notes_one_context_per_project` to `schema/notes.ts`, run `db:generate --name notes_is_context`, and append the idempotent backfill `UPDATE notes ...` to the generated `migration.sql` (using snake_case identifiers so `migration.test.ts` stays green). Update `notes/model.ts`, `notes/service.ts`, `mcp/tools.ts`, `mcp/write-tools.ts`, and `mcp/note-link-write-tools.ts`.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test --cwd apps/api tests/db tests/modules/notes.test.ts tests/mcp/tools.test.ts; bun run --cwd apps/api typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git checkout -b feat/mcp-improvements-plan-1
git add apps/api/src/db/schema/notes.ts apps/api/drizzle apps/api/src/modules/notes apps/api/src/mcp apps/api/tests
git commit -m "feat(api): separate is_context from pinned_at and deduplicate get_project_state"
```

---

### Task 2: Include `current_version` on Version Conflicts and Affected Counts on Deletes

**Files:**

- Modify: `apps/api/src/utils/errors.ts`
- Modify: `apps/api/src/modules/projects/service.ts`, `apps/api/src/modules/tasks/service/mutations.ts`, `apps/api/src/modules/notes/service.ts`, `apps/api/src/modules/links/service.ts`
- Modify: `apps/api/src/mcp/{write-tools,task-write-tools,note-link-write-tools,project-write-tools}.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Produces:
  - Helper `versionConflictError(currentVersion?: number): ConflictError` in `utils/errors.ts`, returning `new ConflictError(currentVersion !== undefined ? \`Version conflict (current_version: ${currentVersion})\` : 'Version conflict')`.
  - Every `expected_version` mismatch across dry-run and execute paths calls `versionConflictError(currentVersion)`.
  - `delete_task` preview & result include `affected_subtask_count` and `affected_link_count` (active rows only, Review Focus #4).
  - `delete_note` preview & result include `affected_link_count` (active rows only).
  - `delete_project` preview & result include `affected_task_count` and `affected_note_count` (active rows only).

- [ ] **Step 1: Write failing tests**

In `mcp/write-tools.test.ts`, assert: (a) stale `expected_version` on `update_task`, `update_note`, `update_project`, `delete_task` returns `isError: true` with text containing `current_version: <N>`; (b) `delete_task` dry-run and execution return `affected_subtask_count` and `affected_link_count`; (c) `delete_note` returns `affected_link_count`; (d) `delete_project` returns `affected_task_count` and `affected_note_count`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `versionConflictError` and delete impact counts**

Count active (`deleted_at IS NULL`) dependent rows in service helpers (no raw SQL in MCP handlers per `AGENTS.md` Rule 2).

- [ ] **Step 4: Run full API test suite**

Run: `bun test --cwd apps/api; bun run --cwd apps/api typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src apps/api/tests
git commit -m "feat(api): include current_version on conflicts and affected counts on MCP deletes"
```

---

### Task 3: Add `version` to Search Results and Compact `create_task` / `update_task` Responses

**Files:**

- Modify: `apps/api/src/modules/search/model.ts`, `apps/api/src/modules/search/service.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`
- Test: `apps/api/tests/modules/search.test.ts`, `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Produces:
  - `TaskSearchResultSchema` and `NoteSearchResultSchema` include `version: z.number().int()`.
  - `toBoundedTaskOutput(task: Task)` in `mcp/write-tools.ts` returns `{ id, project_id, parent_id, title, status, description_preview, description_length, color, position, version, updated_at }`.
  - `CreateTaskInputSchema` and `UpdateTaskInputSchema` accept optional `verbose: z.boolean().optional()`; when `verbose: true`, return full `{ task }`, otherwise `{ task: toBoundedTaskOutput(task) }`.

- [ ] **Step 1: Write failing tests**

In `modules/search.test.ts`, assert both task and note search results include integer `version`. In `mcp/write-tools.test.ts`, assert `create_task` and `update_task` return `description_preview` and `description_length` by default (omitting full `description`), and return full `description` when `verbose: true`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/modules/search.test.ts tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement search `version` selection and bounded task output**

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test --cwd apps/api tests/modules/search.test.ts tests/mcp/write-tools.test.ts; bun run --cwd apps/api typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/search apps/api/src/mcp/write-tools.ts apps/api/tests
git commit -m "feat(api): add version to search results and compact MCP task write responses"
```

---

### Task 4: Support `task_id` on `create_note` and Enhance `duplicate_task`

**Files:**

- Modify: `apps/api/src/modules/tasks/model.ts`, `apps/api/src/modules/tasks/service/mutations.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`, `apps/api/src/mcp/task-write-tools.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`, `apps/api/tests/modules/tasks.test.ts`

**Interfaces:**

- Produces:
  - `CreateNoteInputSchema` accepts optional `task_id: z.uuid().optional()`. When provided: enforces `PERMISSIONS.tasksWrite` in addition to `PERMISSIONS.notesWrite` (Review Focus #3), verifies `task.project_id === args.project_id`, creates note + link inside one transaction, records activity for both, and returns `{ note, link }`.
  - `TasksService.duplicate` accepts optional `{ status?: TaskStatus }` (when set, applies to parent and copied subtasks) and returns `{ task: Task; copiedSubtaskCount: number }` (HTTP route keeps returning `Task` for backwards compatibility).
  - MCP `duplicate_task` accepts optional `status: TaskStatusSchema.default('todo')` and returns `{ task: toBoundedTaskOutput(duplicated), copied_subtask_count }` (plus `verbose?: boolean`).

- [ ] **Step 1: Write failing tests**

In `mcp/write-tools.test.ts`, assert: (a) `create_note` with `task_id` creates note and link in one call; (b) `create_note` with `task_id` fails with `Forbidden` when actor lacks `tasks:write` (Review Focus #3) and fails with `Conflict` when task is in another project; (c) `duplicate_task` defaults new task and copied subtasks to `'todo'` and returns `copied_subtask_count`; (d) passing `status: 'doing'` preserves `'doing'`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts tests/modules/tasks.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `create_note(task_id)` and `duplicate_task` enhancements**

- [ ] **Step 4: Run full API checks**

Run: `bun test --cwd apps/api; bun run --cwd apps/api typecheck; bun run --cwd apps/api build:worker`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src apps/api/tests
git commit -m "feat(api): support task_id in create_note and default duplicate_task to todo with subtask count"
```

---

### Task 5: Regenerate OpenAPI Spec and Dart API Client (Fixes `Connected apps` Crash)

**Files:**

- Modify: `packages/api-spec/openapi.json`
- Modify: `packages/api-client-dart/` (generated, including `get_oauth_connections_response200_data_item.dart`)
- Modify: `apps/mobile/lib/features/settings/data/oauth_connections_repository.dart` (optional `allowedProjectIds` field mapping)
- Test: `packages/api-client-dart/test/` (verify `GetOauthConnectionsResponse200DataItem.fromJson` accepts `allowed_project_ids`)

- [ ] **Step 1: Regenerate OpenAPI spec and Dart client**

Run: `mise run gen`
Expected: `openapi.json` updated with `is_context` on note schemas and `version` on search result schemas; `get_oauth_connections_response200_data_item.dart` regenerated with `"allowed_project_ids"` in `_knownKeys` (fixes the `v0.1.0-beta.6` `ArgumentError('Unexpected JSON property.')` error on **Settings -> Connected apps**).

- [ ] **Step 2: Verify Dart client and add regression assertion**

Assert `GetOauthConnectionsResponse200DataItem.fromJson` accepts both `"allowed_project_ids": null` and `"allowed_project_ids": ["00000000-0000-0000-0000-000000000001"]`.
Run: `mise run dart-client:analyze; mise run dart-client:test`
Expected: PASS with zero analyzer errors.

- [ ] **Step 3: Commit**

```bash
git add packages/api-spec packages/api-client-dart apps/mobile/lib/features/settings/data/oauth_connections_repository.dart
git commit -m "fix(dart-client): regenerate client for allowed_project_ids and Plan 1 schemas"
```

---

### Task 6: Mobile `is_context` Support (Drift v3, `Context` Badge, Divider, and Toggle)

**Files:**

- Modify: `apps/mobile/lib/core/database/tables.dart`, `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Modify: `apps/mobile/lib/features/notes/data/note_model.dart`, `apps/mobile/lib/features/notes/data/notes_repository.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_card.dart`, `apps/mobile/lib/features/notes/ui/note_actions_sheet.dart`, `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`
- Test: `apps/mobile/test/features/notes/context_note_test.dart`

**Interfaces:**

- Consumes: `isContext` field on generated `not_api_client` note models from Task 5.
- Produces:
  - Drift `schemaVersion => 3` adding `BoolColumn get isContext => boolean().withDefault(const Constant(false))()` on `LocalNotes` with `if (from < 3) { await migrator.addColumn(localNotes, localNotes.isContext); }` (Review Focus #5).
  - `AppStrings`: `contextLabel = 'Context'`, `setAsProjectContext = 'Set as project context'`, `removeProjectContext = 'Remove as project context'`.
  - `NoteCard` renders a distinct `Context` badge (`NotBadgeVariant.doing` or `sky` icon `LucideIcons.sparkles` / `LucideIcons.bookOpen`) separately from `Pinned`.
  - `ProjectBoardScreen` Notes tab pins the single `isContext == true` note at the top of the list followed by a thin `Divider` before remaining notes.
  - `NoteActionsSheet` and `NoteEditorScreen` expose the toggle to set/remove project context, optimistically clearing `isContext` on any other local note in the same project.

- [ ] **Step 1: Update Drift table, migration v3, models, repository, and strings**

Run: `mise run mobile:gen`
Expected: `build_runner` succeeds.

- [ ] **Step 2: Update `NoteCard`, `NoteActionsSheet`, `NoteEditorScreen`, and `ProjectBoardScreen` Notes tab**

- [ ] **Step 3: Write widget/unit tests in `apps/mobile/test/features/notes/context_note_test.dart`**

Assert `NoteCard` shows `Context` badge separately from `Pinned`, and the Notes tab places the context note above a `Divider` ahead of regular/pinned notes.

- [ ] **Step 4: Run mobile analyzer and tests**

Run: `mise run mobile:analyze; mise run mobile:test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib apps/mobile/test
git commit -m "feat(mobile): add is_context badge, divider, and project context toggle"
```

---

### Task 7: Make `SKILL.md` Standalone, Sync Plugins, and Run All Gates

**Files:**

- Modify: `.agents/skills/not-mcp/SKILL.md`
- Modify: `plugins/not-claude/skills/not-mcp/SKILL.md`
- Modify: `plugins/not-antigravity/skills/not-mcp/SKILL.md`

- [ ] **Step 1: Update `SKILL.md` and mirror to plugin folders**

Make `.agents/skills/not-mcp/SKILL.md` fully self-contained (remove the reference to `docs/guides/mcp-agents.md`): include auth modes (OAuth 2.1 vs `not_...` API keys), exact read/write scopes, pagination & truncation limits, `is_context` vs `pinned` rules, `create_note(task_id)`, `duplicate_task` defaults, compact `create_task`/`update_task` (`verbose: true`), `current_version` on conflicts, delete impact counts, and revert constraints. Copy the exact file to `plugins/not-claude/skills/not-mcp/SKILL.md` and `plugins/not-antigravity/skills/not-mcp/SKILL.md`.

- [ ] **Step 2: Run all repository quality gates**

Run: `bunx biome check --write apps/api packages docs plugins .agents; mise run lint; mise run typecheck; mise run api:test; mise run api:build:worker; mise run check`
Expected: all pass, `packages/api-spec` has zero uncommitted diff.

- [ ] **Step 3: Commit**

```bash
git add .agents/skills/not-mcp/SKILL.md plugins/not-claude/skills/not-mcp/SKILL.md plugins/not-antigravity/skills/not-mcp/SKILL.md
git commit -m "docs(skill): make not-mcp SKILL.md standalone with updated MCP conventions"
```
