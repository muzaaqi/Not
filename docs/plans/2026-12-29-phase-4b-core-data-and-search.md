# Phase 4B: Core Data, Search, Revisions, Trash, Context Note & Account Export/Deletion Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver Phase 4B core data and search features across API, MCP, and Flutter mobile: `pg_trgm` global search, Trash with restore, Note revision history with restore, pinned "Project context" note in MCP `get_project_state`, full `.md` zip data export, and confirmed account/data deletion.

**Architecture:** Extend `apps/api` with one forward-only Drizzle migration (`pg_trgm` + partial GIN trigram indexes), two new human-only/scoped modules (`modules/search`, `modules/trash`, `modules/account`), revision endpoints in `modules/notes`, a zero-dependency Workers-compatible PKZIP writer in `utils/zip.ts`, and `context_note` in `mcp/tools.ts`. Sync the OpenAPI contract and Dart client (`mise run gen`), then wire mobile UI screens and sheets in `apps/mobile` using existing `@not` design tokens, `AppStrings`, and Riverpod 3 providers.

**Tech Stack:** Bun, ElysiaJS 2 RC, Zod 4, Drizzle ORM 1.0 RC, PostgreSQL (`pg_trgm` on Neon), Cloudflare Workers, `@modelcontextprotocol/server`, Flutter (Riverpod 3, go_router, Dio, Drift).

**Spec:** `TASK.md` (Phase 4: Global search, Trash with restore, Revision history with restore, "Project context" note, Export all data as zip of `.md` files, Account and data deletion), `PRODUCT.md`, `DESIGN.md`, `AGENTS.md`.

## Global Constraints

- **API is the only door to data** (`AGENTS.md` §7 rule 1); all business logic lives in `service.ts` with zero HTTP concepts (`§7 rule 2`).
- **Authorization through project membership** (`AGENTS.md` §7 rule 3): foreign/missing resources return `404` before any `403` scope check; Trash, Export, and Account Deletion are **human-only** (`requireHuman: true`).
- **Migrations are manual, forward-only, and immutable** (`AGENTS.md` §7 rule 7): generate with `mise run db:generate`, review SQL, never auto-migrate at startup, and do not apply to Neon production without user confirmation.
- **One app, two runtimes** (`AGENTS.md` §7 rule 11): zero Node-only or Bun-only APIs in `apps/api/src/**` (ZIP builder must use standard Web APIs `Uint8Array` / `TextEncoder`).
- **Bounded outputs** (`AGENTS.md` §7 rule 12): search previews and revision list items cap text at `NOTE_BODY_PREVIEW_LENGTH` (`240` chars); MCP `context_note.body_markdown` caps at `8_000` chars with `body_truncated`.
- **Zero code comments** in hand-authored source files, **zero emojis** in UI/docs/commits, **zero AI attribution**, **no single-letter identifiers or lazy abbreviations** (`AGENTS.md` §7 rules 24–26, 32, §9).
- **UI copy in en-US only** centralized in `apps/mobile/lib/core/strings/app_strings.dart`, using `NotTheme` tokens only (`DESIGN.md`).

## Review Focus

1. **Global search scope & SQL safety:** Queries with `%`, `_`, quotes, or Unicode must remain fully parameterized (`pg_trgm` + escaped `ILIKE`), never leak tasks/notes from foreign or soft-deleted projects, and respect `actor.allowedProjectIds` for scoped agent keys.
2. **Trash restore parent-state invariants:** Restoring a task whose parent project is deleted or archived, or whose parent task is still deleted, must fail with `409` (never resurrect orphan records); restoring a foreign item must return `404`.
3. **Revision restore safety:** Restoring an older note revision must snapshot the current note into `note_revisions` first, enforce `expected_version` (`409` on stale version) and unarchived project (`409`), and never lose the pre-restore text.
4. **Zip export path traversal & size bounds:** User-controlled project/note titles containing `../`, `/`, `\`, null bytes, or duplicate names must be sanitized and deduplicated inside ZIP entry paths; export must be rate-limited (`3` per `15m`) and return `Cache-Control: no-store`.
5. **Account deletion completeness & confirmation:** `DELETE /account` must reject agent API keys (`403`), reject missing/mismatched confirmation phrase (`422`), and erase all user-owned rows in FK-safe order inside one DB transaction without leaving orphaned sessions or API keys.

---

### Task 1: `pg_trgm` Migration & Global Search API (`GET /search`)

**Files:**

- Modify: `apps/api/src/db/schema/tasks.ts` (add GIN trigram indexes on `title`, `description`)
- Modify: `apps/api/src/db/schema/notes.ts` (add GIN trigram indexes on `title`, `bodyMarkdown`)
- Create: `apps/api/drizzle/<timestamp>_pg_trgm_search_indexes/migration.sql` (via `mise run db:generate`, prepend `CREATE EXTENSION IF NOT EXISTS pg_trgm;`)
- Create: `apps/api/src/modules/search/model.ts`
- Create: `apps/api/src/modules/search/service.ts`
- Create: `apps/api/src/modules/search/index.ts`
- Modify: `apps/api/src/app.ts` (mount `searchModule`)
- Create: `apps/api/tests/modules/search.test.ts`

**Interfaces:**

- Produces:
  - `GET /search` query: `SearchQuerySchema` (`q: z.string().trim().min(1).max(120)`, `type: z.enum(['all', 'tasks', 'notes']).default('all')`, `project_id: z.uuid().optional()`, `limit: z.coerce.number().int().min(1).max(50).default(20)`).
  - `SearchResponseSchema`: `{ items: SearchResultItem[] }` where each item is a discriminated union on `entity_type`:
    - `'task'`: `{ entity_type: 'task', id, project_id, project_name, project_icon, title, description_preview, status, updated_at, rank }`
    - `'note'`: `{ entity_type: 'note', id, project_id, project_name, project_icon, title, body_preview, pinned_at, updated_at, rank }`
  - `SearchService.search(db, userId, query, options?: { allowedProjectIds?: string[] | null })`.

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/search.test.ts`**

Test:

1. `SearchQuerySchema` validates `q` (1–120 chars, trimmed), `type`, `project_id`, `limit` (1–50), rejecting blank `q` or `limit > 50`.
2. `escapeLikePattern` escapes `%`, `_`, and `\` safely.
3. `GET /search` enforces auth (`401`), query validation (`422`), permission scope (`tasks:read` / `notes:read` via `requireAnyPermission` or per-type checks, `403` when agent lacks permission for requested `type`), and passes `actor.allowedProjectIds` to `SearchService.search`.
4. `SearchService.search` merges and sorts task + note hits by `rank` desc then `updated_at` desc, capping output to `limit` and previews to `240` chars.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/search.test.ts`
Expected: FAIL because `modules/search` does not exist yet.

- [ ] **Step 3: Add trigram indexes to schema, generate migration, and implement `modules/search/*`**

1. Add partial GIN trigram indexes (`using('gin', sql\`... gin_trgm_ops\`)`with`.where(sql\`${table.deletedAt} IS NULL\`)`) on `tasks` (`title`, `description`) and `notes` (`title`, `bodyMarkdown`).
2. Run `mise run db:generate -- --name pg_trgm_search_indexes` and prepend `CREATE EXTENSION IF NOT EXISTS pg_trgm;` at the top of the generated `migration.sql`.
3. Implement `modules/search/{model,service,index}.ts` using `buildAllowedProjectIdsCondition`, `project_members` join, `deleted_at IS NULL`, `projects.archived_at IS NULL` (unless `project_id` is explicitly queried by a member), parameterized `ILIKE` + `greatest(similarity(...))` ranking, and mount `searchModule` in `apps/api/src/app.ts`.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/modules/search.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/db/schema/ apps/api/drizzle/ apps/api/src/modules/search/ apps/api/src/app.ts apps/api/tests/modules/search.test.ts
git commit -m "feat(api): add pg_trgm search indexes and GET /search endpoint"
```

---

### Task 2: Trash API with Transactional Restore (`GET /trash`, `POST /trash/:entityType/:entityId/restore`)

**Files:**

- Create: `apps/api/src/modules/trash/model.ts`
- Create: `apps/api/src/modules/trash/service.ts`
- Create: `apps/api/src/modules/trash/index.ts`
- Modify: `apps/api/src/app.ts` (mount `trashModule`)
- Create: `apps/api/tests/modules/trash.test.ts`

**Interfaces:**

- Produces:
  - `TrashEntityTypeSchema`: `z.enum(['project', 'task', 'note'])`.
  - `TrashItemSchema`: `{ entity_type, id, project_id, project_name, title, deleted_at, version }`.
  - `GET /trash` (`requireHuman: true`): query `{ type?: 'all' | 'project' | 'task' | 'note', limit?: 1..100 }`, returns `{ items: TrashItem[] }` ordered by `deleted_at DESC, id DESC`.
  - `POST /trash/:entityType/:entityId/restore` (`requireHuman: true`): returns `{ restored: true, entity_type, id, version }` (`200`), `404` if missing/foreign/not deleted, `409` if parent project is deleted/archived or parent task is still deleted or duplicate active inbox.

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/trash.test.ts`**

Test:

1. Agent API keys receive `403` on `GET /trash` and `POST /trash/:entityType/:entityId/restore`.
2. Invalid `entityType` or non-UUID `entityId` returns `422`.
3. `TrashService.restore` restores a soft-deleted `project` (plus its owner `project_members` row), `task` (verifying active unarchived parent project and active parent task when `parentId != null`), and `note` (verifying active unarchived parent project).
4. `TrashService.restore` throws `NotFoundError` (`404`) for foreign or active records and `ConflictError` (`409`) when restoring a task/note under a deleted or archived project or a subtask under a deleted parent task.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/trash.test.ts`
Expected: FAIL because `modules/trash` does not exist yet.

- [ ] **Step 3: Implement `modules/trash/{model,service,index}.ts` and mount in `app.ts`**

Implement `TrashService.list` and `TrashService.restore` with `for('update')` row locking inside `db.transaction` and human-only route guards.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/modules/trash.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/trash/ apps/api/src/app.ts apps/api/tests/modules/trash.test.ts
git commit -m "feat(api): add human-only /trash list and transactional restore endpoints"
```

---

### Task 3: Note Revision History & Restore API (`GET /notes/:noteId/revisions`, `GET .../:revisionId`, `POST .../restore`)

**Files:**

- Modify: `apps/api/src/modules/notes/model.ts` (add `NoteRevisionSummarySchema`, `NoteRevisionSchema`, `PaginatedNoteRevisionsSchema`, `NoteRevisionParamsSchema`, `RestoreNoteRevisionBodySchema`)
- Modify: `apps/api/src/modules/notes/service.ts` (add `listRevisions`, `getRevisionById`, `restoreRevision`)
- Modify: `apps/api/src/modules/notes/index.ts` (add the 3 revision routes with membership-first + `assertActorProjectScope`)
- Create: `apps/api/tests/modules/note-revisions.test.ts`

**Interfaces:**

- Produces:
  - `GET /notes/:noteId/revisions` (scope `notes:read`): cursor-paginated `NoteRevisionSummary` (`id, note_id, revision_number, title, body_preview (max 240 chars), created_by, created_by_label, created_at`) ordered by `revision_number DESC`.
  - `GET /notes/:noteId/revisions/:revisionId` (scope `notes:read`): full `NoteRevision` including `body_markdown`.
  - `POST /notes/:noteId/revisions/:revisionId/restore` (scope `notes:write`, body `{ expected_version }`): snapshots current note via `insertNoteRevision`, updates `notes.title` + `body_markdown` + `version + 1`, returns updated `Note` (`200`).

- [ ] **Step 1: Write failing tests in `apps/api/tests/modules/note-revisions.test.ts`**

Test:

1. `NotesService.listRevisions` returns revisions ordered by `revision_number DESC` with `body_preview` capped at `240` chars.
2. `NotesService.restoreRevision` snapshots the current note into `note_revisions` before applying the revision's `title` and `body_markdown`, increments `version`, rejects stale `expected_version` with `409`, rejects archived project with `409`, and rejects out-of-scope `allowedProjectIds` with `403`.
3. Routes enforce `404` on foreign note/revision before `403` scope check.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/modules/note-revisions.test.ts`
Expected: FAIL because revision service methods and routes do not exist yet.

- [ ] **Step 3: Implement revision schemas, service methods, and routes in `modules/notes/*`**

Add `listRevisions`, `getRevisionById`, and `restoreRevision` to `NotesService` (reusing `requireMemberNote`, `assertProjectMember` with `allowedProjectIds`, and `insertNoteRevision`), and register the 3 routes in `apps/api/src/modules/notes/index.ts`.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/api/tests/modules/note-revisions.test.ts` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/ apps/api/tests/modules/note-revisions.test.ts
git commit -m "feat(api): add note revision history list, detail, and transactional restore endpoints"
```

---

### Task 4: Pinned "Project Context" Note in MCP `get_project_state`

**Files:**

- Modify: `apps/api/src/modules/notes/service.ts` (add `NotesService.getProjectContextNote(db, userId, projectId)`)
- Modify: `apps/api/src/mcp/tools.ts` (include `context_note` in `get_project_state` response and tool description)
- Modify: `apps/api/tests/mcp/tools.test.ts` (or existing MCP read tool test file)

**Interfaces:**

- Produces:
  - `NotesService.getProjectContextNote(db: Db, userId: string, projectId: string): Promise<Note | null>` (returns the most recently pinned active note in the project: `pinned_at IS NOT NULL`, ordered by `pinned_at DESC, updated_at DESC, id DESC`, `LIMIT 1`).
  - `get_project_state` adds `context_note: { id, project_id, title, body_markdown, body_truncated, pinned_at, updated_at, version } | null` where `body_markdown` is UTF-16-safe truncated to `MAX_MCP_CONTEXT_NOTE_CHARS = 8_000`.

- [ ] **Step 1: Write failing tests in MCP read tools test**

Test:

1. When a project has a pinned note, `get_project_state` returns `context_note` with `body_markdown` (truncated at `8_000` chars with `body_truncated: true` when longer).
2. When a project has no pinned note, `get_project_state` returns `context_note: null`.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/api/tests/mcp/`
Expected: FAIL because `context_note` is not present in `get_project_state`.

- [ ] **Step 3: Implement `getProjectContextNote` and wire into `get_project_state`**

Add `getProjectContextNote` in `apps/api/src/modules/notes/service.ts`, add `getProjectContextNote` to `McpToolServices` in `apps/api/src/mcp/tools.ts`, include bounded `context_note` in `get_project_state`, and update `get_project_state` tool description.

- [ ] **Step 4: Run MCP tests and typecheck**

Run: `bun test apps/api/tests/mcp/` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/notes/service.ts apps/api/src/mcp/tools.ts apps/api/tests/mcp/
git commit -m "feat(mcp): include pinned project context note in get_project_state"
```

---

### Task 5: Pure-TS Zip Builder, Full Markdown Export (`GET /account/export`), and Account Deletion (`DELETE /account`)

**Files:**

- Create: `apps/api/src/utils/zip.ts` (zero-dependency PKZIP STORE archive builder + CRC-32 + safe filename sanitizer, Bun + Workers compatible)
- Create: `apps/api/src/modules/account/model.ts`
- Create: `apps/api/src/modules/account/service.ts`
- Create: `apps/api/src/modules/account/index.ts`
- Modify: `apps/api/src/app.ts` (mount `accountModule`)
- Create: `apps/api/tests/utils/zip.test.ts`
- Create: `apps/api/tests/modules/account.test.ts`

**Interfaces:**

- Produces:
  - `buildZipArchive(entries: Array<{ path: string; content: string | Uint8Array }>): Uint8Array` and `sanitizeZipSegment(raw: string, fallback: string): string` in `apps/api/src/utils/zip.ts`.
  - `GET /account/export` (`requireHuman: true`, rate-limited `3` req / `15m`): returns `application/zip` (`Content-Disposition: attachment; filename="not-export-YYYY-MM-DD.zip"`, `Cache-Control: no-store`) containing `<project-slug>/README.md` (tasks checklist by status + subtasks), `<project-slug>/notes/<note-slug>.md` (YAML frontmatter + body), and `manifest.json`.
  - `DELETE /account` (`requireHuman: true`, rate-limited `3` req / `15m`, body `{ confirm: z.literal('DELETE MY ACCOUNT') }`): erases all user-owned records in FK-safe order inside one DB transaction (`note_revisions`, `task_note_links`, `notes`, `tasks`, `agent_activity_log`, `mcp_idempotency_keys`, `project_members`, `projects`, `apikeys`, `sessions`, `accounts`, `verifications`, `rate_limits`, `users`) and returns `{ deleted: true }`.

- [ ] **Step 1: Write failing tests in `apps/api/tests/utils/zip.test.ts` and `apps/api/tests/modules/account.test.ts`**

Test:

1. `buildZipArchive` produces a valid ZIP buffer (starts with `PK\x03\x04`, ends with EOCD `PK\x05\x06`, correct CRC-32 and UTF-8 entry names/contents).
2. `sanitizeZipSegment` strips `../`, `/`, `\`, control chars, and deduplicates colliding paths.
3. Agent API keys receive `403` on `GET /account/export` and `DELETE /account`.
4. `DELETE /account` rejects wrong confirmation text with `422` and succeeds (`200`, `{ deleted: true }`) with `"DELETE MY ACCOUNT"`.
5. Rate limiter blocks the 4th export/delete attempt within 15 minutes with `429` + `Retry-After`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun test apps/api/tests/utils/zip.test.ts apps/api/tests/modules/account.test.ts`
Expected: FAIL because `utils/zip.ts` and `modules/account/*` do not exist yet.

- [ ] **Step 3: Implement `utils/zip.ts` and `modules/account/{model,service,index}.ts` and mount in `app.ts`**

Build `utils/zip.ts` with standard IEEE 802.3 CRC-32 table and PKZIP local header + central directory + EOCD using `Uint8Array` / `DataView` / `TextEncoder` only. Implement `AccountService.exportZip` and `AccountService.deleteAccount` with DB-backed rate limits (`rateLimits` table) and mount `accountModule` in `apps/api/src/app.ts`.

- [ ] **Step 4: Run tests, typecheck, and Worker bundle build**

Run: `bun test apps/api/tests/utils/zip.test.ts apps/api/tests/modules/account.test.ts`, `mise run api:typecheck`, and `mise run api:build:worker`
Expected: PASS (confirming Workers bundle has zero Node-only imports).

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/zip.ts apps/api/src/modules/account/ apps/api/src/app.ts apps/api/tests/utils/zip.test.ts apps/api/tests/modules/account.test.ts
git commit -m "feat(api): add zero-dep zip Markdown export and confirmed account deletion endpoints"
```

---

### Task 6: Sync OpenAPI Contract & Generated Dart Client

**Files:**

- Regenerate: `packages/api-spec/openapi.json`
- Regenerate: `packages/api-client-dart/**`

- [ ] **Step 1: Run `mise run gen`**

Run: `mise run gen`
Expected: `packages/api-spec/openapi.json` includes `/search`, `/trash`, `/trash/{entityType}/{entityId}/restore`, `/notes/{noteId}/revisions`, `/notes/{noteId}/revisions/{revisionId}`, `/notes/{noteId}/revisions/{revisionId}/restore`, `/account/export`, and `/account`; `packages/api-client-dart` regenerates cleanly.

- [ ] **Step 2: Verify Dart client and API checks**

Run: `mise run dart-client:analyze`, `mise run dart-client:test`, and `mise run api:test`
Expected: All pass with 0 issues.

- [ ] **Step 3: Commit**

```bash
git add packages/api-spec/openapi.json packages/api-client-dart/
git commit -m "chore(api-spec): regenerate OpenAPI spec and Dart client for Phase 4B"
```

---

### Task 7: Mobile Global Search Screen, Trash Screen & Note Revision History Sheet

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (en-US copy for Search, Trash, Revisions, Export, Account Deletion)
- Modify: `apps/mobile/lib/core/router/app_routes.dart` (add `search = '/search'`, `trash = '/settings/trash'`)
- Modify: `apps/mobile/lib/core/router/app_router.dart` (register `/search` and `/settings/trash` routes)
- Create: `apps/mobile/lib/features/search/data/search_repository.dart`
- Create: `apps/mobile/lib/features/search/ui/global_search_screen.dart`
- Create: `apps/mobile/lib/features/settings/data/trash_repository.dart`
- Create: `apps/mobile/lib/features/settings/ui/trash_screen.dart`
- Create: `apps/mobile/lib/features/notes/data/note_revisions_repository.dart`
- Create: `apps/mobile/lib/features/notes/ui/note_revisions_sheet.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart` (add `Version history` item to overflow menu)
- Modify: `apps/mobile/lib/features/projects/ui/projects_screen.dart` (add Search icon button in AppBar opening `/search`)
- Create: `apps/mobile/test/features/search/global_search_screen_test.dart`
- Create: `apps/mobile/test/features/settings/trash_screen_test.dart`
- Create: `apps/mobile/test/features/notes/note_revisions_sheet_test.dart`

- [ ] **Step 1: Write widget tests for GlobalSearchScreen, TrashScreen, and NoteRevisionsSheet**

Verify loading/empty/error/data states, debounced search filtering, one-tap Trash restore with confirmation, and Note revision preview + restore action in Light and Dark themes at `360x800` (`1.3x` font scale).

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/search/global_search_screen_test.dart test/features/settings/trash_screen_test.dart test/features/notes/note_revisions_sheet_test.dart` (from `apps/mobile`)
Expected: FAIL because new screens and repositories do not exist yet.

- [ ] **Step 3: Implement repositories, screens, router wiring, and strings**

Use existing `NotCard`, `NotBadge`, `NotButton`, `NotEmptyState`, `NotTextField`, `NotSpacing`, `NotRadius`, and `LucideIcons.*` (no raw colors or emojis).

- [ ] **Step 4: Run mobile tests, analyzer, and formatter**

Run (from `apps/mobile`): `flutter analyze`, `dart format --set-exit-if-changed .`, `flutter test test/features/search/ test/features/settings/trash_screen_test.dart test/features/notes/note_revisions_sheet_test.dart`
Expected: PASS with 0 analyzer issues.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/
git commit -m "feat(mobile): add global search, trash restore screen, and note revision history sheet"
```

---

### Task 8: Mobile Settings Data Export & Account Deletion + Final Gates

**Files:**

- Create: `apps/mobile/lib/features/settings/data/account_repository.dart`
- Modify: `apps/mobile/lib/features/settings/providers/settings_providers.dart` (add `trashRepositoryProvider`, `accountRepositoryProvider`, `trashItemsProvider`)
- Modify: `apps/mobile/lib/features/settings/ui/settings_screen.dart` (add `Trash`, `Export data (.zip)`, and `Delete account` rows with typed `"DELETE MY ACCOUNT"` confirmation dialog; on delete, clear local Drift DB + secure storage and sign out to `/welcome`)
- Modify: `apps/mobile/test/features/settings/settings_screen_test.dart`
- Modify: `TASK.md` (tick completed Phase 4B items with date)

- [ ] **Step 1: Add failing widget tests in `apps/mobile/test/features/settings/settings_screen_test.dart`**

Verify Settings shows `Trash`, `Export data`, and `Delete account`, and that `Delete account` disables the destructive confirm button until `"DELETE MY ACCOUNT"` is entered verbatim.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/settings/settings_screen_test.dart` (from `apps/mobile`)
Expected: FAIL.

- [ ] **Step 3: Implement `AccountRepository`, Settings rows, export file write, and account deletion flow**

Download binary ZIP bytes from `GET /account/export` to app documents directory (`path_provider`) with user SnackBar showing filename; wire `DELETE /account` with typed confirmation, local DB clear, and `authControllerProvider.notifier.signOut()`. Update `TASK.md`.

- [ ] **Step 4: Run all monorepo verification gates**

Run:

1. `mise run check` (typecheck, API tests, Worker build, Web/Desktop build, Biome + `@shadcn/lint`, OpenAPI spec drift)
2. `mise run dart-client:analyze` and `mise run dart-client:test`
3. `cd apps/mobile; dart format --set-exit-if-changed .; flutter analyze; flutter test`
   Expected: Every gate passes with 0 errors.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/ TASK.md
git commit -m "feat(mobile): add Trash link, zip Markdown export, and confirmed account deletion in Settings"
```
