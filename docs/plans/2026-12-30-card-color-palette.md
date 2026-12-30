# Curated Card Color Palette Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a curated, theme-safe card color palette (`null`, `slate`, `lavender`, `sky`, `sage`, `amber`, `rose`) for Projects, Tasks, and Notes across PostgreSQL, API, OpenAPI, MCP, Drift offline storage, and Flutter mobile UI.

**Architecture:** Store the color as a nullable PostgreSQL enum (`card_color`) on `projects`, `tasks`, and `notes` so existing rows default to `null` (neutral card surface) with zero backfill. Expose the validated enum across HTTP routes, OpenAPI, generated Dart client, and MCP tools, then map each semantic token on mobile to paired Light/Dark surface and foreground tokens in `NotColors` so tinted cards render flat with guaranteed `>= 4.5:1` text contrast.

**Tech Stack:** Drizzle ORM 1.0 RC, PostgreSQL (`pgEnum`), ElysiaJS 2 RC, Zod 4, `@elysia/openapi`, MCP v2, Flutter, Drift (SQLite `schemaVersion` 1 -> 2), Freezed 3, Riverpod 3, Lucide icons.

**Spec:** [DESIGN.md](../../DESIGN.md) (Surface hierarchy, Pastel tile tokens, Contrast >= 4.5:1, Touch targets >= 48dp, Status never color-only), [AGENTS.md](../../AGENTS.md) (Layer order, Zod 4, Manual migrations, Soft delete, Offline-first sync).

## Global Constraints

- Curated token enum values only: `'slate' | 'lavender' | 'sky' | 'sage' | 'amber' | 'rose'` plus `null` for Default (neutral surface).
- Never expose `'teal'` (`agentSoft`) as a user-selectable card color; teal remains strictly reserved for AI agent attribution.
- Wire JSON keys are `snake_case` (`color`), Drizzle properties are `camelCase` (`color`), and rows always pass through explicit mappers.
- Migrations are manual, forward-only, and generated via `mise run db:generate` (never edited by hand after running; never auto-run on startup).
- Zero raw hex literals (`Color(0x...)`) inside Flutter widgets; all colors resolve from `ColorScheme` or `NotColors`.
- Zero emojis in UI, docs, or commits; zero inline code comments unless explicitly requested; zero AI attribution; UI copy in en-US via `AppStrings`.
- All work happens on a feature branch (e.g., `feat/card-color-palette`), never pushed directly to `main`.

## Review Focus

1. **Rejected colors (`'teal'`, `'#ff0000'`, `''`):** API and MCP reject non-enum color values with `422` / validation error so agent teal and raw hex strings can never be persisted. (Pinned in Task 2)
2. **Explicit `color: null` clear vs omitted `color` on PATCH & offline outbox:** Omitting `color` preserves the current color; sending `color: null` clears it back to Default, and `{ expected_version, color: null }` passes `Update*BodySchema` refinement and serializes cleanly through the mobile offline outbox. (Pinned in Task 2, Task 5)
3. **Drift SQLite `schemaVersion` 1 -> 2 migration safety:** Upgrading an existing local database containing projects, tasks, and notes adds the nullable `color` column to all three tables while preserving existing rows with `color = null`. (Pinned in Task 5)
4. **Task duplication & archived project read-only guard:** `POST /tasks/:taskId/duplicate` copies the source task's `color`; archived projects reject color updates with `409` on API and disable/hide color selection in mobile UI. (Pinned in Task 2, Task 6)
5. **Contrast, non-color selection state & `1.3x` font scale layout:** Tinted cards render flat (`showShadow: false`, `borderColor: Colors.transparent` unless selected) using paired foreground tokens (`>= 4.5:1` in Light and Dark), and `NotColorSwatchPicker` provides `>= 48dp` targets, a checkmark icon on the active swatch, and TalkBack labels without overflowing at `360x800` `1.3x`. (Pinned in Task 4, Task 6)

---

### Task 1: Database Schema and Forward-Only Migration (`apps/api`)

**Files:**

- Modify: `apps/api/src/db/schema/base.ts`
- Modify: `apps/api/src/db/schema/projects.ts`
- Modify: `apps/api/src/db/schema/tasks.ts`
- Modify: `apps/api/src/db/schema/notes.ts`
- Create (generated): `apps/api/drizzle/<timestamp>_card_color_palette/migration.sql` (and snapshot via `mise run db:generate`)
- Test: `apps/api/tests/db/schema.test.ts` (or existing schema test file)

**Interfaces:**

- Produces:
  - `cardColor = pgEnum('card_color', ['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'])` in `apps/api/src/db/schema/base.ts`
  - Nullable `color: cardColor()` column on `projects`, `tasks`, and `notes` tables

- [ ] **Step 1: Create feature branch and check existing schema tests**

Run: `git checkout -b feat/card-color-palette` and inspect `apps/api/tests/` for existing schema tests.

- [ ] **Step 2: Write failing schema test**

Add assertions verifying `cardColor.enumValues` equals `['slate', 'lavender', 'sky', 'sage', 'amber', 'rose']` (and does not include `'teal'`), and that `projects.color`, `tasks.color`, and `notes.color` exist as nullable columns with SQL column name `'color'`.

- [ ] **Step 3: Run schema test to verify it fails**

Run: `bun test apps/api/tests/db/`
Expected: FAIL (`cardColor` or `.color` undefined).

- [ ] **Step 4: Add `cardColor` enum and nullable `color` columns**

In `apps/api/src/db/schema/base.ts`, export `cardColor = pgEnum('card_color', ['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'])`.
In `apps/api/src/db/schema/projects.ts`, `tasks.ts`, and `notes.ts`, add `color: cardColor()` (nullable, default `null`).

- [ ] **Step 5: Generate and inspect Drizzle migration**

Run: `mise run db:generate`
Verify the generated SQL creates `TYPE "public"."card_color" AS ENUM('slate', 'lavender', 'sky', 'sage', 'amber', 'rose')` and adds nullable `"color" "card_color"` to `"projects"`, `"tasks"`, and `"notes"` with no destructive statements.

- [ ] **Step 6: Run schema tests and API typecheck**

Run: `bun test apps/api/tests/db/` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add apps/api/src/db/schema/ apps/api/drizzle/ apps/api/tests/
git commit -m "feat(api): add card_color enum and nullable color columns"
```

---

### Task 2: API Validation, Services, Routes, and MCP Exposure (`apps/api`)

**Files:**

- Create: `apps/api/src/utils/card-color.ts`
- Modify: `apps/api/src/modules/projects/model.ts`
- Modify: `apps/api/src/modules/projects/service.ts`
- Modify: `apps/api/src/modules/tasks/model.ts`
- Modify: `apps/api/src/modules/tasks/service.ts`
- Modify: `apps/api/src/modules/notes/model.ts`
- Modify: `apps/api/src/modules/notes/service.ts`
- Modify: `apps/api/src/mcp/tools.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`
- Test: `apps/api/tests/modules/projects/`, `apps/api/tests/modules/tasks/`, `apps/api/tests/modules/notes/`, `apps/api/tests/mcp/`

**Interfaces:**

- Consumes: `cardColor` columns on `projects`, `tasks`, `notes` from Task 1.
- Produces:
  - `CARD_COLORS = ['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'] as const`
  - `CardColorSchema = z.enum(CARD_COLORS)` and `NullableCardColorInputSchema = CardColorSchema.nullable().optional()` in `apps/api/src/utils/card-color.ts`
  - `color: CardColorSchema.nullable()` on `ProjectSchema`, `TaskSchema`, `ActiveTaskSchema`, `NoteSchema`, `NoteSummarySchema`
  - `color: NullableCardColorInputSchema` on `CreateProjectBodySchema`, `UpdateProjectBodySchema`, `CreateTaskBodySchema`, `UpdateTaskBodySchema`, `CreateNoteBodySchema`, `UpdateNoteBodySchema`
  - MCP read outputs include `color` where project/task/note summaries are returned; MCP `create_task`, `update_task`, `create_note` accept optional `color` (`NullableCardColorInputSchema` / `CardColorSchema.nullable().optional()`).

- [ ] **Step 1: Write failing tests covering all API & MCP color behaviors**

Add targeted tests in existing module & MCP test files verifying:

1. Create project/task/note with `color: 'lavender'` persists and returns `color: 'lavender'`; omitting `color` returns `color: null`.
2. Partial PATCH omitting `color` preserves existing `color`; PATCH with `{ expected_version, color: null }` passes validation and clears `color` to `null`.
3. Invalid colors (`'teal'`, `'#ff0000'`, `''`) return `422` on create and update routes.
4. `TasksService.duplicate` copies `source.color` to the duplicated task; `TasksService.listActive` returns `color` on `ActiveTask`.
5. Updating `color` on an archived project (or task/note inside an archived project) returns `409`.
6. MCP `create_task` / `update_task` / `create_note` accept valid `color`, reject `'teal'`, and MCP read tools include `color` in returned payloads.

- [ ] **Step 2: Run targeted tests to verify they fail**

Run: `bun test apps/api/tests/modules/ apps/api/tests/mcp/`
Expected: FAIL.

- [ ] **Step 3: Create `apps/api/src/utils/card-color.ts`**

Export `CARD_COLORS`, `CardColorSchema`, `NullableCardColorInputSchema`, and `type CardColor = z.infer<typeof CardColorSchema>`.

- [ ] **Step 4: Update `projects`, `tasks`, and `notes` models and services**

- Add `color: CardColorSchema.nullable()` to `ProjectSchema`, `TaskSchema`, `NoteSchema`, `NoteSummarySchema` (and `ActiveTaskSchema` inherits from `TaskSchema`).
- Add `color: NullableCardColorInputSchema` to all three `Create*BodySchema` and `Update*BodySchema`, and include `payload.color !== undefined` in each `Update*BodySchema` `.refine(...)` check.
- Update row mappers (`toProject`, `toTask`, `toActiveTask`, `toNote`, `toNoteSummary`) to map `row.color`.
- Update `create` methods to persist `color: body.color ?? null`.
- Update `update` methods to set `color: body.color` only when `body.color !== undefined` (preserving `null` when explicitly passed).
- Update `TasksService.duplicate` to copy `color: existing.color`.
- Ensure archived project write guards apply when updating `color`.

- [ ] **Step 5: Update MCP read and write tools**

- In `apps/api/src/mcp/tools.ts`, include `color` in bounded project, task, and note summaries.
- In `apps/api/src/mcp/write-tools.ts`, add `color: NullableCardColorInputSchema` to `CreateTaskInputSchema`, `UpdateTaskInputSchema`, and `CreateNoteInputSchema`, forward `color` into service calls and dry-run previews, and include `color` in `toBoundedNoteOutput` and task write outputs.

- [ ] **Step 6: Run API tests and typecheck**

Run: `mise run api:test` and `mise run api:typecheck`
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add apps/api/src/ apps/api/tests/
git commit -m "feat(api): support curated card colors across REST and MCP"
```

---

### Task 3: Regenerate OpenAPI Spec and Dart API Client (`packages/*`)

**Files:**

- Modify (generated): `packages/api-spec/openapi.json`
- Modify (generated): `packages/api-client-dart/`

**Interfaces:**

- Consumes: Updated Elysia/Zod schemas from Task 2.
- Produces: Updated OpenAPI contract and generated Dart models with nullable `color` enum field.

- [ ] **Step 1: Regenerate OpenAPI spec and Dart client**

Run: `mise run gen`
Expected: `packages/api-spec/openapi.json` and `packages/api-client-dart/` update cleanly with the `color` enum property on Project, Task, ActiveTask, Note, and NoteSummary schemas and create/update request payloads.

- [ ] **Step 2: Verify contract, Dart client analysis, and smoke tests**

Run: `mise run check`, `mise run dart-client:analyze`, and `mise run dart-client:test`
Expected: All PASS with zero drift and zero warnings.

- [ ] **Step 3: Commit**

```bash
git add packages/api-spec/ packages/api-client-dart/
git commit -m "chore(api-spec): regenerate OpenAPI spec and Dart client for card colors"
```

---

### Task 4: Mobile Theme Tokens, `NotCardColor` Resolver, and `NotColorSwatchPicker` (`apps/mobile`, `DESIGN.md`)

**Files:**

- Modify: `DESIGN.md`
- Modify: `apps/mobile/lib/core/theme/not_colors.dart`
- Create: `apps/mobile/lib/core/theme/not_card_color.dart`
- Modify: `apps/mobile/lib/core/theme/theme.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Create: `apps/mobile/lib/core/widgets/not_color_swatch_picker.dart`
- Modify: `apps/mobile/lib/core/widgets/widgets.dart`
- Test: `apps/mobile/test/core/theme/not_card_color_test.dart`
- Test: `apps/mobile/test/core/widgets/not_color_swatch_picker_test.dart`

**Interfaces:**

- Produces:
  - `NotColors.roseSoft` (Light `#F6D5DA`, Dark `#432229`) and `NotColors.roseSoftForeground` (Light `#5B1F2A`, Dark `#F9D5DB`)
  - `enum NotCardColor { slate, lavender, sky, sage, amber, rose }` with `String get wireValue` and `static NotCardColor? fromWire(String? raw)`
  - `({Color? background, Color? foreground, Color? mutedForeground}) resolveCardColors(BuildContext context, NotCardColor? color)` where `null` returns `(background: null, foreground: null, mutedForeground: null)` and non-null returns the paired surface token, foreground token, and `foreground.withValues(alpha: 0.78)`
  - `NotColorSwatchPicker({required NotCardColor? selectedColor, required ValueChanged<NotCardColor?> onSelected, bool enabled = true})`

- [ ] **Step 1: Write failing unit and widget tests**

Create `apps/mobile/test/core/theme/not_card_color_test.dart`:

- Verify `NotCardColor.fromWire` parses all 6 values and returns `null` for `null`, `'teal'`, and unknown strings.
- Verify `resolveCardColors` returns `null` triple for `null`, and returns paired Light & Dark colors with WCAG contrast ratio `>= 4.5` for all 6 presets.

Create `apps/mobile/test/core/widgets/not_color_swatch_picker_test.dart`:

- Renders 7 options (Default + 6 presets) with `>= 48dp` touch targets.
- Selected swatch renders a checkmark icon (`LucideIcons.check`) and selected semantics state.
- Tapping a swatch calls `onSelected(NotCardColor.lavender)`; tapping Default calls `onSelected(null)`.
- Renders cleanly without overflow at `360x800` with `TextScaler.linear(1.3)` in Light and Dark themes.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/core/theme/not_card_color_test.dart test/core/widgets/not_color_swatch_picker_test.dart` (from `apps/mobile`)
Expected: FAIL.

- [ ] **Step 3: Add `roseSoft`/`roseSoftForeground` to `NotColors` and document in `DESIGN.md`**

Update `NotColors` (`constructor`, `light`, `dark`, `copyWith`, `lerp`) in `apps/mobile/lib/core/theme/not_colors.dart` with:

- Light: `roseSoft: Color(0xFFF6D5DA)`, `roseSoftForeground: Color(0xFF5B1F2A)`
- Dark: `roseSoft: Color(0xFF432229)`, `roseSoftForeground: Color(0xFFF9D5DB)`
  Document the `roseSoft` pair and the 6 curated card color tokens (explicitly excluding `teal`/`agentSoft`) in `DESIGN.md`.

- [ ] **Step 4: Implement `NotCardColor` resolver, `AppStrings` labels, and `NotColorSwatchPicker`**

- Create `apps/mobile/lib/core/theme/not_card_color.dart` and export it from `theme.dart`.
- Add `AppStrings.cardColorLabel` (`'Card color'`) and swatch labels (`'Default'`, `'Slate'`, `'Lavender'`, `'Sky'`, `'Sage'`, `'Amber'`, `'Rose'`) to `apps/mobile/lib/core/strings/app_strings.dart`.
- Create `apps/mobile/lib/core/widgets/not_color_swatch_picker.dart` using `Wrap` with `48x48` tap targets, circular inner swatch (`32x32`), border ring from `NotBorder.ringColor(scheme)` on Default, primary focus/selected ring + `LucideIcons.check` in paired foreground color on the active swatch, and `Semantics(button: true, selected: isSelected, label: ...)`. Export from `widgets.dart`.

- [ ] **Step 5: Run tests and analyzer**

Run: `flutter test test/core/theme/not_card_color_test.dart test/core/widgets/not_color_swatch_picker_test.dart` and `mise run mobile:analyze`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add DESIGN.md apps/mobile/lib/core/ apps/mobile/test/core/
git commit -m "feat(mobile): add roseSoft token, NotCardColor resolver, and NotColorSwatchPicker"
```

---

### Task 5: Mobile Drift v2 Migration, Freezed Models, Repositories, and Sync (`apps/mobile`)

**Files:**

- Modify: `apps/mobile/lib/core/database/tables.dart`
- Modify: `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/features/projects/data/project_model.dart`
- Modify: `apps/mobile/lib/features/tasks/data/task_model.dart`
- Modify: `apps/mobile/lib/features/notes/data/note_model.dart`
- Modify: `apps/mobile/lib/features/projects/data/projects_repository.dart`
- Modify: `apps/mobile/lib/features/tasks/data/tasks_repository.dart`
- Modify: `apps/mobile/lib/features/notes/data/notes_repository.dart`
- Modify: `apps/mobile/lib/core/sync/sync_engine.dart`
- Modify: `apps/mobile/lib/features/projects/providers/projects_providers.dart`
- Modify: `apps/mobile/lib/features/tasks/providers/tasks_providers.dart`
- Modify: `apps/mobile/lib/features/notes/providers/notes_providers.dart`
- Test: `apps/mobile/test/core/database/app_database_migration_test.dart`
- Test: `apps/mobile/test/core/sync/` (outbox color update & clear test)

**Interfaces:**

- Consumes: `NotCardColor` from Task 4 and generated Dart API client from Task 3.
- Produces:
  - `AppDatabase.schemaVersion => 2` with `onUpgrade` adding `color` to `localProjects`, `localTasks`, `localNotes`
  - Nullable `NotCardColor? color` field on `Project`, `Task`, `NoteSummary`, `NoteDetail`
  - Explicit `bool clearColor = false` parameter alongside `NotCardColor? color` on `updateProject`, `updateTask`, `updateNote` repository/controller methods so clearing a color writes `color: null` locally and enqueues `{'color': null}` in the outbox payload (distinct from omitting `color`)

- [ ] **Step 1: Write failing migration and outbox color-clear tests**

Create `apps/mobile/test/core/database/app_database_migration_test.dart`:

- Open an in-memory SQLite database initialized with `schemaVersion` 1 DDL containing 1 project, 1 task, and 1 note, then run `AppDatabase` migration `1 -> 2` and assert all 3 rows still exist with `color == null` and can be updated with a non-null `color`.

Add a repository/sync test verifying:

- Updating a project/task/note with `color: NotCardColor.sky` enqueues `{'color': 'sky'}` and syncs to API.
- Updating with `clearColor: true` updates local row to `color = null` and enqueues `{'color': null}` (key present with `null` value) so `SyncEngine` sends an explicit `color: null` PATCH.
- Updating only `title` (neither `color` nor `clearColor`) preserves the existing local `color` and omits `'color'` from the outbox payload.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/core/database/app_database_migration_test.dart`
Expected: FAIL.

- [ ] **Step 3: Update Drift tables, `AppDatabase` v2 migration, and Freezed models**

- Add `TextColumn get color => text().nullable()();` to `LocalProjects`, `LocalTasks`, and `LocalNotes` in `apps/mobile/lib/core/database/tables.dart`.
- In `apps/mobile/lib/core/database/app_database.dart`, bump `schemaVersion => 2`, add `onUpgrade` handling `if (from < 2)` with `m.addColumn(localProjects, localProjects.color)`, `m.addColumn(localTasks, localTasks.color)`, `m.addColumn(localNotes, localNotes.color)`, and add `String? color` to `upsertProject`, `upsertTask`, and `upsertNote`.
- Add `NotCardColor? color` to `Project`, `Task`, `NoteSummary`, and `NoteDetail`.
- Run `mise run mobile:gen` to regenerate `*.g.dart` and `*.freezed.dart`.

- [ ] **Step 4: Wire repositories, controllers, and `SyncEngine`**

- Map `color` between Drift rows, Freezed models, and generated Dart API client DTOs in `projects_repository.dart`, `tasks_repository.dart`, `notes_repository.dart`, and `sync_engine.dart`.
- Support `NotCardColor? color` on `createProject`, `createTask`, `createNote` and both `NotCardColor? color` + `bool clearColor = false` on `updateProject`, `updateTask`, `updateNote` in repositories and Riverpod controllers.
- In `SyncEngine`, when pushing an update outbox entry, check `payload.containsKey('color')` so `{'color': null}` explicitly sends `color: null` in the PATCH request while omitted `'color'` leaves the field unset.
- Preserve `color` when duplicating a task locally/remotely.

- [ ] **Step 5: Run mobile tests and analyzer**

Run: `flutter test test/core/database/ test/core/sync/` and `mise run mobile:analyze`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/ apps/mobile/test/
git commit -m "feat(mobile): add Drift v2 color migration, models, repositories, and sync"
```

---

### Task 6: Mobile UI Wiring Across Projects, Tasks, Notes, and Home (`apps/mobile`)

**Files:**

- Modify: `apps/mobile/lib/features/projects/ui/project_form_sheet.dart`
- Modify: `apps/mobile/lib/features/projects/ui/projects_screen.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/add_task_sheet.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/task_card.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/active_tasks_screen.dart`
- Modify: `apps/mobile/lib/features/notes/ui/create_note_sheet.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_actions_sheet.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_card.dart`
- Modify: `apps/mobile/lib/features/home/ui/home_screen.dart`
- Test: `apps/mobile/test/features/projects/`, `apps/mobile/test/features/tasks/`, `apps/mobile/test/features/notes/`, `apps/mobile/test/features/home/`

**Interfaces:**

- Consumes: `NotColorSwatchPicker`, `NotCardColor`, `resolveCardColors` (Task 4), and updated models/controllers (Task 5).
- Produces: End-to-end color picking and flat tinted card rendering across Projects, Board/Tasks, Active Tasks, Notes, and Home.

- [ ] **Step 1: Write failing widget tests for tinted card rendering and color pickers**

Add tests verifying:

1. `_ProjectCard`, `TaskCard`, `NoteCard`, and Home active task preview render with `resolveCardColors(context, item.color)` background, `showShadow: false`, and paired foreground text color when `color != null`, and keep default `surfaceContainerLow` when `color == null`.
2. `TaskCard` in selection mode (`isSelected: true`) keeps `scheme.primary` border visible even when tinted.
3. `ProjectFormSheet`, `AddTaskSheet`, `TaskDetailSheet`, `CreateNoteSheet`, and `NoteActionsSheet` render `NotColorSwatchPicker` and pass selected color (including clearing back to `null`) to the controller.
4. Archived / read-only `TaskDetailSheet` and `NoteActionsSheet` hide or disable `NotColorSwatchPicker`.
5. No overflow on `360x800` at `TextScaler.linear(1.3)` in Light and Dark themes.

- [ ] **Step 2: Run feature widget tests to verify they fail**

Run: `flutter test test/features/projects/ test/features/tasks/ test/features/notes/ test/features/home/`
Expected: FAIL.

- [ ] **Step 3: Add `NotColorSwatchPicker` to forms and action sheets**

- `ProjectFormSheet`: initialize `_selectedColor = widget.existingProject?.color`, render `NotColorSwatchPicker`, pass `color` (and `clearColor: _selectedColor == null && widget.existingProject?.color != null`) on submit.
- `AddTaskSheet`: add `_selectedColor` state + `NotColorSwatchPicker`, pass `color` to `createTask` (and reset `_selectedColor = null` on "Save and add another").
- `TaskDetailSheet`: add `NotColorSwatchPicker` (hidden or `enabled: !isReadOnly`), update task color immediately or on save using `color` / `clearColor`.
- `CreateNoteSheet`: add `_selectedColor` state + `NotColorSwatchPicker`, pass `color` to `createNote`.
- `NoteActionsSheet`: add `NotColorSwatchPicker` section (hidden when archived/read-only) that calls `notesController.updateNote(..., color: ..., clearColor: ...)` and closes or reflects the updated selection.

- [ ] **Step 4: Apply flat tinted surfaces and foreground tokens to cards**

For `_ProjectCard`, `TaskCard`, `NoteCard`, `ActiveTasksScreen` task card, and Home's `_ActiveTaskPreviewCard`:

- Call `final tint = resolveCardColors(context, item.color);`
- When `tint.background != null`: pass `color: tint.background`, `showShadow: false`, and `borderColor: isSelected ? scheme.primary : Colors.transparent` to `NotCard`.
- Use `tint.foreground ?? scheme.onSurface` for primary title/icon text and `tint.mutedForeground ?? scheme.onSurfaceVariant` for descriptions/metadata so text contrast stays `>= 4.5:1` in Light and Dark modes.
- Keep `NotBadge` (status/agent badges) untouched so semantic status and agent teal badges remain distinct.

- [ ] **Step 5: Run all mobile tests and analyzer**

Run: `mise run mobile:analyze` and `mise run mobile:test`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/features/ apps/mobile/test/features/
git commit -m "feat(mobile): wire card color picker and tinted cards across features"
```

---

### Task 7: Final Verification Gate

**Files:**

- Verify entire branch against `AGENTS.md` Section 6 quality gates.

- [ ] **Step 1: Run full repository checks**

Run:

1. `mise run check` (API typecheck, Worker build, OpenAPI spec up to date)
2. `mise run lint` (Biome + `@shadcn/lint`)
3. `mise run api:test`
4. `dart format --set-exit-if-changed apps/mobile`
5. `mise run mobile:analyze`
6. `mise run mobile:test`

Expected: All commands exit 0 with zero errors or warnings.

- [ ] **Step 2: Review `git status` and diff summary**

Run: `git status --short` and `git diff --stat main...HEAD`
Expected: Clean working tree, no generated `*.g.dart` or `*.freezed.dart` tracked, no `.env*` files modified.
