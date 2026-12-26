# Mobile Active View (`/active`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the cross-project `ActiveTasksScreen` at `/active` showing all `Doing` tasks grouped by project with search, `All`/`Human`/`Agent` filters, bidirectional swipe and arrow status actions with Undo toast, one-tap access to `TaskDetailSheet`, and project header navigation to the board.

**Architecture:** Reuse the existing `activeTasksProvider` (refined to top-level tasks only), add two lightweight metadata streams (`allSubtaskCountsProvider` and `allTaskLinkCountsProvider`) so cards on `/active` display the same subtask and linked-note chips as `ProjectBoardScreen`, build `ActiveTasksScreen` reusing `TaskCard`, `showTaskDetailSheet`, and `showTaskActionsSheet`, and wire it into `app_router.dart`.

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 (`@riverpod` codegen), Drift (SQLite), `go_router`, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R7), [DESIGN.md](../../DESIGN.md) (sections 2.2, 5, 6, 10), [docs/design-notes/2026-12-25-home-prototype-feedback.md](../design-notes/2026-12-25-home-prototype-feedback.md), [TASK.md](../../TASK.md).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` and `NotTheme` exclusively; no raw hex colors or ad-hoc text styles.
- Reuse `TaskCard`, `NotSearchBar`, `NotFilterBar`, `NotBadge`, `NotEmptyState`, `showTaskDetailSheet`, `showTaskActionsSheet`, and `showQuickCaptureSheet`.
- All user-facing strings live in `AppStrings` (en-US, no ampersands, no em dashes, no emojis as UI icons).
- Minimum touch target `48dp` (`NotSizes.minTouchTarget`), TalkBack semantics on interactive headers and icon-only controls, reduce-motion respected, zero code comments, zero AI attribution.
- Do not commit generated `*.g.dart` or `*.freezed.dart` files; regenerate locally with `mise run mobile:gen`.

## Review Focus

1. **Subtasks excluded from top-level Active list:** `watchActiveTasks()` must filter `parentId IS NULL` so subtasks set to `doing` via API/MCP never render as orphaned top-level cards. (Pinned in Task 1.)
2. **Double-tap & unmounted card safety on status change:** Moving a task from `Doing` to `Done` or `Todo` immediately removes it from `/active`; capturing `ScaffoldMessengerState` and guarding in-flight `_movingTaskIds` guarantees the Undo toast displays and reverts cleanly without double-firing. (Pinned in Task 2.)
3. **Search + Human/Agent filter combinations:** Searching by task title, description, or project name combined with `Human`/`Agent` chips must show a clear no-matches empty state with a working `Clear filters` button. (Pinned in Task 2.)
4. **Project group header navigation:** Tapping a project group header navigates to `/projects/:projectId` via `GoRouter.maybeOf(context)?.go(...)` so the contextual floating `+` button updates properly. (Pinned in Tasks 2 and 3.)
5. **Narrow viewport (`360x800`) + `1.3x` font scale resilience:** Long project group titles, count badges, search/filter bar, and full `TaskCard`s must render cleanly in Light and Dark modes with zero `RenderFlex` overflow. (Pinned in Task 2.)

---

### Task 1: Refine `watchActiveTasks` and add cross-project subtask/link metadata streams and `AppStrings`

**Files:**

- Modify: `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/features/tasks/data/tasks_repository.dart`
- Modify: `apps/mobile/lib/features/tasks/providers/tasks_providers.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Test: `apps/mobile/test/core/database/app_database_test.dart`

**Interfaces:**

- Consumes: `AppDatabase.localTasks`, `AppDatabase.localTaskNoteLinks`, `tasksRepositoryProvider`
- Produces:
  - `AppDatabase.watchActiveTasks()` (now includes `localTasks.parentId.isNull()`)
  - `Stream<Map<String, ({int total, int done})>> AppDatabase.watchAllSubtaskCounts()`
  - `Stream<Map<String, int>> AppDatabase.watchAllTaskLinkCounts()`
  - `@riverpod Stream<Map<String, ({int total, int done})>> allSubtaskCounts(Ref ref)`
  - `@riverpod Stream<Map<String, int>> allTaskLinkCounts(Ref ref)`

- [ ] **Step 1: Write the failing database tests**

In `apps/mobile/test/core/database/app_database_test.dart`:

- Extend `watchActiveTasks returns only doing tasks in active projects` to insert a `doing` subtask (`parentId: 'task_doing'`) and assert it is excluded from `watchActiveTasks()`.
- Add test `'watchAllSubtaskCounts and watchAllTaskLinkCounts aggregate active rows across projects'` verifying done/total subtask counts and active link counts across two projects while excluding soft-deleted rows.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart; Pop-Location`
Expected: FAIL (`watchAllSubtaskCounts` and `watchAllTaskLinkCounts` not defined; subtask included in `watchActiveTasks`).

- [ ] **Step 3: Implement database queries, repository/provider wrappers, and `AppStrings`**

- Add `& localTasks.parentId.isNull()` to `AppDatabase.watchActiveTasks()`.
- Add `watchAllSubtaskCounts()` querying `localTasks` where `deletedAt.isNull() & parentId.isNotNull()`, folding `(total, done)` by `parentId`.
- Add `watchAllTaskLinkCounts()` querying `localTaskNoteLinks` where `deletedAt.isNull()`, folding counts by `taskId`.
- Expose both on `TasksRepository` and add `@riverpod` providers `allSubtaskCounts` and `allTaskLinkCounts` in `tasks_providers.dart`.
- Add strings to `AppStrings` (and `allValues`): `filterHuman = 'Human'`, `filterAgent = 'Agent'`, `noMatchingTasksTitle = 'No matching tasks'`, `noMatchingTasksBody = 'Try a different search or filter.'`, `errorLoadTasks = 'Could not load tasks from device storage.'`, `openProjectBoardLabel = 'Open project board'`.
- Run `mise run mobile:gen`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart test/core/strings/app_strings_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/database/app_database.dart apps/mobile/lib/features/tasks/data/tasks_repository.dart apps/mobile/lib/features/tasks/providers/tasks_providers.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/core/database/app_database_test.dart
git commit -m "feat(mobile): filter active tasks to top-level and add cross-project count streams"
```

---

### Task 2: Build `ActiveTasksScreen`

**Files:**

- Create: `apps/mobile/lib/features/tasks/ui/active_tasks_screen.dart`
- Test: `apps/mobile/test/features/tasks/active_tasks_screen_test.dart`

**Interfaces:**

- Consumes: `activeTasksProvider`, `allSubtaskCountsProvider`, `allTaskLinkCountsProvider`, `tasksControllerProvider`, `syncEngineProvider`, `TaskCard`, `showTaskDetailSheet`, `showTaskActionsSheet`, `showQuickCaptureSheet`, `NotSearchBar`, `NotFilterBar`, `NotBadge`, `NotEmptyState`, `AppRoutes.projectBoard`
- Produces: `class ActiveTasksScreen extends ConsumerStatefulWidget`

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/tasks/active_tasks_screen_test.dart`:

- `renders loading indicator, error state with retry, and empty state with Add task CTA`
- `groups doing tasks by project and displays subtask and link chips on TaskCard`
- `filters active tasks by search query and All, Human, Agent chips and clears filters`
- `advances and regresses task status with Undo toast restoring Doing`
- `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/active_tasks_screen_test.dart; Pop-Location`
Expected: FAIL (`active_tasks_screen.dart` does not exist).

- [ ] **Step 3: Implement `ActiveTasksScreen`**

Create `apps/mobile/lib/features/tasks/ui/active_tasks_screen.dart`:

- Watch `activeTasksProvider`, `allSubtaskCountsProvider`, and `allTaskLinkCountsProvider`.
- Header row: `NotBrandMark(size: 28, withBackground: true)`, `AppStrings.navActive` (`headlineMedium`), and `NotBadge` showing total active count when `> 0`.
- `NotSearchBar` + `NotFilterBar<_ActiveCreatorFilter>` (`All`, `Human`, `Agent` with `LucideIcons.layers`, `LucideIcons.user`, `LucideIcons.bot`).
- Group filtered `ActiveTask`s by `task.projectId` preserving order of first appearance (most recently updated task's project first).
- Each group renders a `48dp` tappable project header (`InkWell` calling `GoRouter.maybeOf(context)?.go(AppRoutes.projectBoard(group.projectId))`) with project icon (emoji or `LucideIcons.folderKanban`), project name (`titleSmall`), item count `NotBadge`, and `LucideIcons.chevronRight`, followed by `TaskCard`s spaced by `NotSpacing.md`.
- `TaskCard` callbacks:
  - `onTap`: `showTaskDetailSheet(context, projectId: item.task.projectId, taskId: item.task.id)`
  - `onLongPress`: `showTaskActionsSheet(context, task: item.task)`
  - `onAdvance`: `_moveTaskStatus(item.task, TaskStatus.done)` with `_movingTaskIds` guard and Undo toast back to `TaskStatus.doing`
  - `onRegress`: `_moveTaskStatus(item.task, TaskStatus.todo)` with `_movingTaskIds` guard and Undo toast back to `TaskStatus.doing`
- Empty states use `NotEmptyState(mediaVariant: NotEmptyMediaVariant.icon, ...)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/active_tasks_screen_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ui/active_tasks_screen.dart apps/mobile/test/features/tasks/active_tasks_screen_test.dart
git commit -m "feat(mobile): build ActiveTasksScreen grouped by project with search and filters"
```

---

### Task 3: Wire `ActiveTasksScreen` into `app_router.dart` and verify full suite

**Files:**

- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Modify: `apps/mobile/test/core/router/app_router_test.dart`
- Modify: `apps/mobile/test/main_app_test.dart` (if needed for provider overrides)

**Interfaces:**

- Consumes: `ActiveTasksScreen`, `activeTasksProvider`, `allSubtaskCountsProvider`, `allTaskLinkCountsProvider`
- Produces: `/active` route rendering `ActiveTasksScreen`

- [ ] **Step 1: Wire `ActiveTasksScreen` into `app_router.dart` and add router test**

- Replace the `AppRoutes.active` `NotEmptyState` placeholder in `apps/mobile/lib/core/router/app_router.dart` with `const ActiveTasksScreen()`.
- Add `activeTasksProvider`, `allSubtaskCountsProvider`, and `allTaskLinkCountsProvider` overrides to `app_router_test.dart` (and `main_app_test.dart` if needed).
- Add test in `app_router_test.dart`: `'tapping project header on Active tab navigates to ProjectBoardScreen'`.

- [ ] **Step 2: Run full mobile quality gates**

Run:

```powershell
Push-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
Pop-Location
```
Expected: `0 changed`, `No issues found!`, all tests pass.

- [ ] **Step 3: Commit**

```bash
git add apps/mobile/lib/core/router/app_router.dart apps/mobile/test/core/router/app_router_test.dart apps/mobile/test/main_app_test.dart
git commit -m "feat(mobile): wire ActiveTasksScreen into /active router branch"
```
