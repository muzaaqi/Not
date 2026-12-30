# MCP Projects and Tasks Tools Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add 8 missing MCP tools for Projects and Tasks (`list_active_tasks`, `create_project`, `update_project`, `delete_project`, `move_task`, `duplicate_task`, `reorder_tasks`, `delete_task`) with full scope enforcement, optimistic concurrency, `dry_run`, `idempotency_key`, and `agent_activity_log` auditability.

**Architecture:** Keep every MCP tool a thin, stateless wrapper over existing `ProjectsService` and `TasksService` methods inside `apps/api/src/mcp/`. Extend PostgreSQL `agent_activity_action` and `agent_activity_entity` enums via a forward-only Drizzle migration so all 7 new write tools record structured snapshots in `agent_activity_log`, and split project/task write-tool registrations cleanly if `write-tools.ts` grows too large.

**Tech Stack:** Drizzle ORM 1.0 RC, PostgreSQL enums, `@modelcontextprotocol/server`, Zod 4, ElysiaJS 2 RC, OpenAPI + `swagger_parser` Dart client, Flutter (Agent Activity labels).

**Spec:** [AGENTS.md](../../AGENTS.md) (Rules 2, 3, 7, 8, 9, 12, 13, 14, 15, 29), [PRODUCT.md](../../PRODUCT.md) (R10 project membership, agent attribution, soft delete only).

## Global Constraints

- MCP tools are thin wrappers over services: zero SQL or business logic inside `apps/api/src/mcp/`.
- Zero hard deletes: `delete_project` and `delete_task` perform soft deletes (`deleted_at`) with mandatory `expected_version`.
- Every write tool supports `dry_run`, `idempotency_key`, and writes an `agent_activity_log` entry inside the same database transaction.
- All outputs are bounded (descriptions previewed to `MAX_MCP_TASK_DESCRIPTION_PREVIEW_CHARS` = 240; pagination default 20, max 50).
- Migrations are manual, forward-only, and generated via `mise run db:generate` (never edited after running; never auto-run on startup).
- Zero inline comments unless explicitly requested; zero AI attribution; zero emojis; descriptive naming (no single-letter identifiers or lazy abbreviations).
- All work happens on a feature branch (e.g., `feat/mcp-projects-tasks-tools`), never pushed directly to `main`.

## Review Focus

1. **Project-scoped API keys calling `create_project` or cross-project `move_task`:** A key restricted by `allowedProjectIds` must be rejected with `403 Forbidden` on `create_project`, and `move_task` must verify `assertActorProjectScope` on BOTH source `task.project_id` and `target_project_id`. (Pinned in Task 3, Task 4)
2. **General (`is_inbox`) and archived project protection:** `delete_project` and `update_project(archived: true)` on the General project must fail with `409 Conflict` (including in `dry_run`), and mutating tasks inside an archived project must fail with `409`. (Pinned in Task 3, Task 4)
3. **Read-only API key / missing write scope:** Calling any of the 7 write tools without `projects:write` or `tasks:write` must fail with `Forbidden` before touching the DB; calling `list_active_tasks` without `tasks:read` must fail with `Forbidden`. (Pinned in Task 2, Task 3, Task 4)
4. **Idempotency replay & `dry_run` side-effect isolation:** Replaying any write tool with the same `idempotency_key` and identical payload returns the cached response without re-executing; `dry_run: true` validates permissions, archived state, and version without mutating DB or recording `agent_activity_log`. (Pinned in Task 3, Task 4)
5. **Revert integrity for new `agent_activity_log` actions:** `AgentActivityService.revert` must cleanly revert `create_project`, `update_project`, `delete_project`, `duplicate_task`, and `delete_task`, and return an explicit `409 ConflictError` for non-atomic/lossy reverts (`move_task`, `reorder_tasks`) instead of silently marking `reverted_at`. (Pinned in Task 5)

---

### Task 1: Extend `agent_activity` Enums and Forward-Only Migration (`apps/api`)

**Files:**

- Modify: `apps/api/src/db/schema/agent-activity.ts`
- Modify: `apps/api/src/modules/agent-activity/model.ts`
- Create (generated): `apps/api/drizzle/<timestamp>_mcp_projects_tasks_activity/migration.sql` (via `mise run db:generate`)
- Test: `apps/api/tests/db/agent-activity-schema.test.ts`

**Interfaces:**

- Produces:
  - `agentActivityEntityEnum`: `['project', 'task', 'note', 'link']`
  - `agentActivityActionEnum`: `['create_project', 'update_project', 'delete_project', 'create_task', 'update_task', 'move_task', 'duplicate_task', 'reorder_tasks', 'delete_task', 'create_note', 'append_to_note', 'link_task_note']`
  - Matching `AgentActivityEntitySchema` and `AgentActivityActionSchema` in `apps/api/src/modules/agent-activity/model.ts`

- [ ] **Step 1: Create feature branch and write failing schema test**

Run: `git checkout -b feat/mcp-projects-tasks-tools`
Update `apps/api/tests/db/agent-activity-schema.test.ts` to assert `agentActivityEntityEnum.enumValues` contains `'project'` and `agentActivityActionEnum.enumValues` contains all 7 new action names.

- [ ] **Step 2: Run schema test to verify it fails**

Run: `bun test apps/api/tests/db/agent-activity-schema.test.ts`
Expected: FAIL.

- [ ] **Step 3: Update Drizzle enums and Zod schemas**

Update `apps/api/src/db/schema/agent-activity.ts` and `apps/api/src/modules/agent-activity/model.ts` with the new entity and action values.

- [ ] **Step 4: Generate and inspect Drizzle migration**

Run: `mise run db:generate -- --name mcp_projects_tasks_activity`
Inspect the generated `migration.sql` to verify it only uses forward-only `ALTER TYPE ... ADD VALUE ...` statements with snake_case identifiers.

- [ ] **Step 5: Run DB tests and typecheck**

Run: `bun test apps/api/tests/db/` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/api/src/db/schema/agent-activity.ts apps/api/src/modules/agent-activity/model.ts apps/api/drizzle/ apps/api/tests/db/
git commit -m "feat(api): extend agent_activity enums for project and task MCP actions"
```

---

### Task 2: Add MCP Read Tool `list_active_tasks` (`apps/api`)

**Files:**

- Modify: `apps/api/src/mcp/tools.ts`
- Test: `apps/api/tests/mcp/tools.test.ts`

**Interfaces:**

- Consumes: `TasksService.listActive` (`apps/api/src/modules/tasks/service/queries.ts`)
- Produces:
  - MCP tool `list_active_tasks` with input `{ limit?: 1..50 (default 20), cursor?: string }`
  - Returns `{ items: McpActiveTaskSummary[], next_cursor: string | null }` where each item includes `project_name`, `project_icon`, `color`, and bounded `description_preview` (max 240 chars) + `description_truncated`

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/tools.test.ts`**

Add tests verifying:

1. `list_active_tasks` returns bounded active tasks with `project_name`, `project_icon`, `color`, `description_preview` truncated to 240 chars, and forwards `actor.allowedProjectIds` and `cursor`/`limit`.
2. Rejects actors lacking `tasks:read` with `isError: true` (`Forbidden`).

- [ ] **Step 2: Run MCP read tests to verify failure**

Run: `bun test apps/api/tests/mcp/tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Register `list_active_tasks` in `apps/api/src/mcp/tools.ts`**

Add `listActiveTasks: typeof TasksService.listActive` to `McpToolServices` and `defaultMcpToolServices`. Register `list_active_tasks` using `PERMISSIONS.tasksRead`, `ListActiveTasksInputSchema`, and `toMcpTaskSummary` preserving `project_name` and `project_icon`.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/mcp/tools.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/mcp/tools.ts apps/api/tests/mcp/tools.test.ts
git commit -m "feat(mcp): add list_active_tasks read tool"
```

---

### Task 3: Add MCP Project Write Tools (`create_project`, `update_project`, `delete_project`) (`apps/api`)

**Files:**

- Modify: `apps/api/src/mcp/write-tools.ts` (or extract helper module `apps/api/src/mcp/project-write-tools.ts` imported by `write-tools.ts`)
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Consumes: `ProjectsService.create`, `ProjectsService.update`, `ProjectsService.remove`, `CardColorSchema` / `NullableCardColorInputSchema`, `executeIdempotentWrite`, `AgentActivityService.record`
- Produces:
  - `create_project`: `{ name, icon?, color?, idempotency_key?, dry_run? }` -> `{ project }` or dry-run preview. Requires `PERMISSIONS.projectsWrite` AND rejects project-scoped API keys (`actor.allowedProjectIds != null`) with `ForbiddenError`.
  - `update_project`: `{ project_id, expected_version, name?, icon?, color?, pinned?, archived?, idempotency_key?, dry_run? }` -> `{ project }` or dry-run preview. Requires `PERMISSIONS.projectsWrite` + `assertActorProjectScope`. Rejects no-op updates (`409`), archived updates unless `archived: false` (`409`), and archiving General (`409`).
  - `delete_project`: `{ project_id, expected_version, idempotency_key?, dry_run? }` -> `{ deleted }` or dry-run preview. Requires `PERMISSIONS.projectsWrite` + `assertActorProjectScope`. Soft-deletes only; rejects General (`409`) and stale `expected_version` (`409`).

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/write-tools.test.ts`**

Add tests verifying:

1. `create_project` succeeds for unscoped `projects:write` agent, records `agent_activity_log` (`entityType: 'project'`, `action: 'create_project'`), supports `dry_run` without DB write, and rejects project-scoped agent (`allowedProjectIds: [projectA]`) with `Forbidden`.
2. `update_project` updates `name`/`icon`/`color`/`pinned`/`archived`, records `beforeSnapshot` & `afterSnapshot`, supports `dry_run`, rejects no-op patch, rejects archiving General (`is_inbox: true`), and rejects `'teal'` color.
3. `delete_project` soft-deletes a non-General project with `expected_version`, records `beforeSnapshot`, supports `dry_run`, and rejects deleting General (`is_inbox: true`) or foreign/out-of-scope project.
4. Read-only agent (`projects: ['read']`) is rejected with `Forbidden` on all 3 tools.

- [ ] **Step 2: Run MCP write tests to verify failure**

Run: `bun test apps/api/tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `create_project`, `update_project`, and `delete_project`**

Wire `createProject`, `updateProject`, and `removeProject` into `McpWriteServices`, register all 3 tools with `executeIdempotentWrite`, explicit Zod schemas, dry-run validation (including General-project & archived guards), and `agent_activity_log` recording.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/mcp/` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/mcp/ apps/api/tests/mcp/
git commit -m "feat(mcp): add create_project, update_project, and delete_project tools"
```

---

### Task 4: Add MCP Task Write Tools (`move_task`, `duplicate_task`, `reorder_tasks`, `delete_task`) (`apps/api`)

**Files:**

- Modify: `apps/api/src/mcp/write-tools.ts` (or `apps/api/src/mcp/task-write-tools.ts` imported by `write-tools.ts`)
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Consumes: `TasksService.move`, `TasksService.duplicate`, `TasksService.reorder`, `TasksService.remove`, `executeIdempotentWrite`, `AgentActivityService.record`
- Produces:
  - `move_task`: `{ task_id, expected_version, target_project_id, status?, position?, idempotency_key?, dry_run? }` -> `{ task }`. Checks `PERMISSIONS.tasksWrite` and `assertActorProjectScope` on BOTH source `existing.project_id` and `target_project_id`; validates both projects are unarchived and `existing.parent_id === null` in dry-run.
  - `duplicate_task`: `{ task_id, idempotency_key?, dry_run? }` -> `{ task }`. Checks `PERMISSIONS.tasksWrite` and `assertActorProjectScope`; records `entityId: duplicated.id`, `action: 'duplicate_task'`.
  - `reorder_tasks`: `{ project_id, status, parent_id?, items: [{ id, expected_version }] (1..200, unique IDs), idempotency_key?, dry_run? }` -> `{ tasks }`. Checks `PERMISSIONS.tasksWrite` and `assertActorProjectScope`; records `entityId: items[0].id`, `action: 'reorder_tasks'` with ordered IDs snapshot.
  - `delete_task`: `{ task_id, expected_version, idempotency_key?, dry_run? }` -> `{ deleted }`. Checks `PERMISSIONS.tasksWrite` and `assertActorProjectScope`; soft-deletes only and records `beforeSnapshot`.

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/write-tools.test.ts`**

Add tests verifying:

1. `move_task` moves top-level task across allowed projects, rejects out-of-scope `target_project_id` (`Forbidden`), rejects subtask move (`Conflict`), and supports `dry_run` + `idempotency_key`.
2. `duplicate_task` duplicates task preserving `color`, records `duplicate_task` activity, and supports `dry_run`.
3. `reorder_tasks` reorders column tasks, rejects duplicate task IDs in `items`, and supports `dry_run`.
4. `delete_task` soft-deletes with `expected_version`, records `beforeSnapshot`, rejects stale version in `dry_run`, and rejects read-only agent (`Forbidden`).

- [ ] **Step 2: Run MCP write tests to verify failure**

Run: `bun test apps/api/tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `move_task`, `duplicate_task`, `reorder_tasks`, and `delete_task`**

Wire `moveTask`, `duplicateTask`, `reorderTasks`, and `removeTask` into `McpWriteServices` and register all 4 tools with `executeIdempotentWrite` and `agent_activity_log` recording.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/mcp/` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/mcp/ apps/api/tests/mcp/
git commit -m "feat(mcp): add move_task, duplicate_task, reorder_tasks, and delete_task tools"
```

---

### Task 5: Update `AgentActivityService.revert`, Regenerate OpenAPI/Dart Client, and Update Mobile Activity Labels (`apps/api`, `packages/*`, `apps/mobile`)

**Files:**

- Modify: `apps/api/src/modules/projects/service.ts` (add `softDeleteForRevert`, `restoreSnapshotForRevert`, `restoreDeletedForRevert`)
- Modify: `apps/api/src/modules/tasks/service/mutations.ts` (add `restoreDeletedForRevert`)
- Modify: `apps/api/src/modules/agent-activity/service.ts`
- Test: `apps/api/tests/modules/agent-activity.test.ts`
- Modify (generated): `packages/api-spec/openapi.json`, `packages/api-client-dart/`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Modify: `apps/mobile/lib/features/settings/data/agent_activity_model.dart`
- Modify: `apps/mobile/lib/features/settings/ui/agent_activity_screen.dart`

**Interfaces:**

- Consumes: Extended `AgentActivityAction` / `AgentActivityEntity` enums from Task 1.
- Produces:
  - Revert handlers for `create_project`, `update_project`, `delete_project`, `duplicate_task`, `delete_task`
  - Explicit `ConflictError` on `revert` for `move_task` and `reorder_tasks`
  - Updated OpenAPI spec, Dart client, and Mobile `AgentActivityAction` / `AgentActivityEntityType` labels

- [ ] **Step 1: Write failing revert tests in `apps/api/tests/modules/agent-activity.test.ts`**

Add tests verifying:

1. Reverting `create_project`, `update_project`, `delete_project`, `duplicate_task`, and `delete_task` invokes the matching revert helper and marks `reverted_at`.
2. Reverting `move_task` or `reorder_tasks` throws `ConflictError` and does NOT mark `reverted_at`.

- [ ] **Step 2: Run agent-activity tests to verify failure**

Run: `bun test apps/api/tests/modules/agent-activity.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement revert handlers in `projects/service.ts`, `tasks/service/mutations.ts`, and `agent-activity/service.ts`**

Add minimal transactional revert helpers on `ProjectsService` and `TasksService` (note: for `delete_project` revert, do not require project to be active in `assertMember` before restoring; verify user membership on `project_members` and restore both project and its membership row). Handle all 7 new actions explicitly in `AgentActivityService.revert` switch.

- [ ] **Step 4: Regenerate OpenAPI spec and Dart client**

Run: `mise run api:spec` followed by `mise run mobile:api-gen` (sequentially to avoid temp dir races).

- [ ] **Step 5: Add Mobile Agent Activity labels**

Update `AgentActivityAction` and `AgentActivityEntityType` in `agent_activity_model.dart`, add en-US labels in `app_strings.dart`, and map them in `agent_activity_screen.dart`.

- [ ] **Step 6: Run tests and analyzers**

Run: `mise run api:test`, `mise run dart-client:analyze`, `mise run dart-client:test`, `mise run mobile:analyze`, and `flutter test test/features/settings/` (from `apps/mobile`)
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add apps/api/ packages/api-spec/ packages/api-client-dart/ apps/mobile/
git commit -m "feat: support revert, OpenAPI contract, and mobile labels for new MCP actions"
```

---

### Task 6: Final Verification Gate

**Files:**

- Verify entire branch against `AGENTS.md` Section 6 quality gates.

- [ ] **Step 1: Run full repository checks**

Run:

1. `mise run api:typecheck`
2. `mise run api:test`
3. `mise run api:build:worker`
4. `mise run lint`
5. `mise run dart-client:analyze` and `mise run dart-client:test`
6. `dart format --set-exit-if-changed apps/mobile/lib apps/mobile/test` and `mise run mobile:analyze`

Expected: All commands exit 0 cleanly with zero errors.

- [ ] **Step 2: Check `git status` and diff summary**

Run: `git status --short` and `git diff --stat main...HEAD`
Expected: Clean working tree, no `.env*` modified, no leftover `.swagger_parser-*` temp dirs.
