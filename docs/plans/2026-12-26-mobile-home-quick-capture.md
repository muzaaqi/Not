# Mobile Home (Project List), Quick Capture, and Floating Nav Fix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the asymmetrical active-pill inset in `NotFloatingNav`, add reactive per-project task counts, build the Home `ProjectsScreen` with search/filters/actions, and wire the `QuickCaptureSheet` to the floating `+` button.

**Architecture:** Extend `AppDatabase` and `ProjectsRepository` with a single reactive task-count query (`watchProjectTaskCounts`), build feature UI under `apps/mobile/lib/features/projects/ui/` and `apps/mobile/lib/features/tasks/ui/` using existing `Not*` `base-luma` widgets, and wire `ProjectsScreen`, `QuickCaptureSheet`, and a project board route stub into `app_router.dart` and `app_shell.dart`.

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 (`@riverpod` codegen), Freezed 3, Drift (SQLite), `go_router`, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R2, R6), [DESIGN.md](../../DESIGN.md) (sections 2.2, 3, 5, 6, 10), [docs/design-notes/2026-12-25-home-prototype-feedback.md](../design-notes/2026-12-25-home-prototype-feedback.md), [TASK.md](../../TASK.md).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` (`NotRadius`, `NotSpacing`, `NotIconSize`, `NotSizes`, `NotBorder`, `NotShadows`, `NotDuration`, `NotCurves`) and `NotTheme` exclusively; no raw hex colors or ad-hoc text styles.
- Keep project cards on neutral `NotCard` surfaces; use color only in status/agent `NotBadge` chips, `NotProgressBar`, and primary CTAs.
- Replace comma-separated task counts with icon-bearing `NotBadge` chips (`Todo`, `Doing`, `Done`); never convey status by color alone.
- Empty states have no outer card/border wrapper and sit centered vertically and horizontally (`NotEmptyState`).
- All user-facing strings live in `AppStrings` (en-US, no ampersands, no em dashes, no emojis as UI icons; emojis allowed only as user-chosen project icons).
- Minimum touch target `48dp` (`NotSizes.minTouchTarget`), TalkBack semantics on icon-only controls, reduce-motion respected, zero code comments, zero AI attribution.
- Do not commit generated `*.g.dart` or `*.freezed.dart` files; regenerate locally with `mise run mobile:gen`.

## Review Focus

1. **`NotFloatingNav` active pill symmetry at `1.0x` and `1.3x` text scale:** Left, top, and bottom insets between the outer pill wrapper and the selected tab pill must all equal `NotSpacing.xs` (`4.0`), with zero overflow at `1.3x` font scale. (Pinned in Task 1.)
2. **Task-count accuracy across subtasks and soft-deleted rows:** `watchProjectTaskCounts()` must count only top-level (`parentId IS NULL`), non-deleted (`deletedAt IS NULL`) tasks and update reactively on create/update/delete. (Pinned in Task 2.)
3. **Quick Capture when `General` is missing or projects are still loading:** Submitting an empty title shows inline validation error; when no active projects exist yet, submit stays disabled cleanly instead of throwing. (Pinned in Task 3.)
4. **`General` inbox protection in project actions:** `General` (`isInbox == true`) must never expose Archive or Delete actions in `ProjectActionsSheet`; non-inbox projects support Pin, Rename, Archive (with `showNotUndoToast`), and confirmed Delete. (Pinned in Task 4.)
5. **Narrow viewport (`360x800`) + `1.3x` font scale resilience on `ProjectsScreen`:** Long project names, 3 status count chips, agent badge, search/filter bar, and overflow button must render in Light and Dark modes without overflow, and clearing search/filter restores the full list. (Pinned in Task 5.)

---

### Task 1: Fix `NotFloatingNav` uniform active-pill inset

**Files:**

- Modify: `apps/mobile/lib/core/widgets/not_floating_nav.dart:40-190`
- Test: `apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart`

**Interfaces:**

- Consumes: `NotSizes.floatingNavHeight`, `NotSpacing.xs`, `NotRadius.full`, `NotBorder.ringColor`, `NotShadows.floating`
- Produces: `NotFloatingNav` (unchanged public constructor; uniform `NotSpacing.xs` inset on all four sides of the active tab pill)

- [ ] **Step 1: Write the failing geometry test**

In `apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart`, add a `testWidgets` inside `group('NotFloatingNav', ...)` named `'aligns active tab pill with equal top, bottom, and left inset'`:

- Render `NotFloatingNav` with `selectedIndex: 0` inside a `360px` wide container at `1.0x` and `1.3x` `TextScaler`.
- Find the outer nav pill `Material` (`shape` with `BorderRadius.circular(NotRadius.full)` and `color == scheme.surfaceContainerLow`) and the active tab `Material` (`color == notColors.primarySoft`).
- Assert `(activeRect.left - outerRect.left)` is `closeTo(NotSpacing.xs, 0.5)`, `(activeRect.top - outerRect.top)` is `closeTo(NotSpacing.xs, 0.5)`, and `(outerRect.bottom - activeRect.bottom)` is `closeTo(NotSpacing.xs, 0.5)`.
- Assert `tester.takeException()` is `null`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/widgets/not_navigation_and_overlays_test.dart; Pop-Location`
Expected: FAIL because top/bottom inset is ~`8.0` while left inset is `4.0`.

- [ ] **Step 3: Fix vertical stretching in `NotFloatingNav`**

In `apps/mobile/lib/core/widgets/not_floating_nav.dart`:

- Wrap the inner `Row` in `IntrinsicHeight` inside the `ConstrainedBox(constraints: const BoxConstraints(minHeight: NotSizes.floatingNavHeight))` and `Padding(padding: const EdgeInsets.all(NotSpacing.xs))`.
- Set `Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: ...)` so every `_NavTabItem` stretches to the exact inner height of the pill (`56dp` at `1.0x`, taller if text scales up to `1.3x`), making top, bottom, left, and right insets identically `NotSpacing.xs` (`4dp`).
- Ensure `_NavTabItem` keeps `minHeight: NotSizes.minTouchTarget` (`48dp`) and centers its icon + label vertically.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/core/widgets/not_navigation_and_overlays_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/widgets/not_floating_nav.dart apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart
git commit -m "fix(mobile): equalize active tab pill inset in NotFloatingNav"
```

---

### Task 2: Reactive per-project task counts (`AppDatabase` + `ProjectsRepository` + `projects_providers`)

**Files:**

- Create: `apps/mobile/lib/features/projects/data/project_task_counts.dart`
- Modify: `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/features/projects/data/projects_repository.dart`
- Modify: `apps/mobile/lib/features/projects/providers/projects_providers.dart`
- Test: `apps/mobile/test/core/database/app_database_test.dart`

**Interfaces:**

- Consumes: `AppDatabase.localTasks`, `ProjectsRepository`, `projectsRepositoryProvider`
- Produces:
  - `class ProjectTaskCounts { const ProjectTaskCounts({this.todo = 0, this.doing = 0, this.done = 0}); final int todo; final int doing; final int done; int get total; double get progress; }`
  - `Stream<Map<String, ProjectTaskCounts>> AppDatabase.watchProjectTaskCounts()`
  - `Stream<Map<String, ProjectTaskCounts>> ProjectsRepository.watchProjectTaskCounts()`
  - `@riverpod Stream<Map<String, ProjectTaskCounts>> projectTaskCounts(Ref ref)` (`projectTaskCountsProvider`)

- [ ] **Step 1: Write the failing database test**

In `apps/mobile/test/core/database/app_database_test.dart`, add test `'watchProjectTaskCounts counts top-level active tasks by status and excludes subtasks and deleted tasks'`:

- Insert project `p1` and `p2`.
- Insert in `p1`: 2 `todo`, 1 `doing`, 1 `done` top-level tasks (`parentId: null`), 1 subtask (`parentId: 't1'`, `status: 'todo'`), and 1 soft-deleted task (`deletedAt: now`, `status: 'todo'`).
- Read `await db.watchProjectTaskCounts().first`.
- Assert `counts['p1'] == const ProjectTaskCounts(todo: 2, doing: 1, done: 1)`, `counts['p1']!.total == 4`, `counts['p1']!.progress == 0.25`, and `counts['p2'] == null`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart; Pop-Location`
Expected: FAIL (`watchProjectTaskCounts` and `ProjectTaskCounts` not defined).

- [ ] **Step 3: Implement `ProjectTaskCounts`, `watchProjectTaskCounts()`, and provider**

- Create `apps/mobile/lib/features/projects/data/project_task_counts.dart` with immutable `ProjectTaskCounts` (`todo`, `doing`, `done`, `total`, `progress`, value equality `==`/`hashCode`).
- Add `Stream<Map<String, ProjectTaskCounts>> watchProjectTaskCounts()` in `AppDatabase` querying `localTasks` where `deletedAt.isNull() & parentId.isNull()`, folding rows into `Map<String, ProjectTaskCounts>` by `projectId` and `status`.
- Expose `watchProjectTaskCounts()` on `ProjectsRepository` and `@riverpod Stream<Map<String, ProjectTaskCounts>> projectTaskCounts(Ref ref)` in `projects_providers.dart`.
- Run `mise run mobile:gen` to regenerate `projects_providers.g.dart`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/projects/data/project_task_counts.dart apps/mobile/lib/core/database/app_database.dart apps/mobile/lib/features/projects/data/projects_repository.dart apps/mobile/lib/features/projects/providers/projects_providers.dart apps/mobile/test/core/database/app_database_test.dart
git commit -m "feat(mobile): add reactive per-project task counts stream"
```

---

### Task 3: Quick Capture bottom sheet (`QuickCaptureSheet`) and `AppShell` `+` wiring

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Create: `apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart`
- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Test: `apps/mobile/test/features/tasks/quick_capture_sheet_test.dart`

**Interfaces:**

- Consumes: `showNotBottomSheet`, `NotInput`, `NotButton`, `NotFilterBar` (or chip selector), `projectsStreamProvider`, `tasksControllerProvider`, `AppStrings`
- Produces: `Future<Task?> showQuickCaptureSheet(BuildContext context, {String? initialProjectId})`

- [ ] **Step 1: Add required UI strings to `AppStrings`**

Add to `apps/mobile/lib/core/strings/app_strings.dart` (and append every new constant to `allValues`):

- `taskTitleHint = 'What needs to be done?'`
- `taskTitleRequired = 'Enter a task title.'`
- `quickCaptureProjectHelper = 'Tasks go to General unless you pick another project.'`
- `taskCreated = 'Task added'`
- `projectNameLabel = 'Project name'`
- `projectNameHint = 'Course, thesis, or side project'`
- `projectNameRequired = 'Enter a project name.'`
- `projectIconLabel = 'Icon (optional)'`
- `clearIcon = 'No icon'`
- `renameProject = 'Rename project'`
- `pin = 'Pin'`
- `unpin = 'Unpin'`
- `projectActionsLabel = 'Project actions'`
- `projectArchived = 'Project archived'`
- `projectUnarchived = 'Project unarchived'`
- `projectDeleted = 'Project deleted'`
- `deleteProjectConfirmTitle = 'Delete project?'`
- `deleteProjectConfirmBody = 'Tasks and notes in this project will be moved to trash.'`
- `filterAll = 'All'`
- `filterPinned = 'Pinned'`
- `filterArchived = 'Archived'`
- `noMatchingProjectsTitle = 'No matching projects'`
- `noMatchingProjectsBody = 'Try a different search or filter.'`
- `clearFilters = 'Clear filters'`
- `boardComingSoon = 'Board view coming next.'`
- `pinnedLabel = 'Pinned'`
- `archivedLabel = 'Archived'`

- [ ] **Step 2: Write the failing widget tests for `QuickCaptureSheet`**

Create `apps/mobile/test/features/tasks/quick_capture_sheet_test.dart`:

- `defaults to General project, shows visible Task title and Project labels, and validates empty title`
- `creates a task in the selected project and closes the sheet`
- `disables submit when no active projects are available yet`
- `AppShell floating add button opens QuickCaptureSheet`

- [ ] **Step 3: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/quick_capture_sheet_test.dart; Pop-Location`
Expected: FAIL (`quick_capture_sheet.dart` does not exist).

- [ ] **Step 4: Implement `QuickCaptureSheet` and wire `AppShell` in `app_router.dart`**

- Create `apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart` with `showQuickCaptureSheet(BuildContext context, {String? initialProjectId})` using `showNotBottomSheet(title: AppStrings.quickCapture, ...)`.
- Render `NotInput(label: AppStrings.taskTitleLabel, hintText: AppStrings.taskTitleHint, autofocus: true, errorText: _errorText)`, explicit `AppStrings.projectLabel` heading + `AppStrings.quickCaptureProjectHelper` caption, and `NotFilterBar<String>` (variant `outline`) of active projects defaulting to `initialProjectId` or the inbox project (`isInbox == true`, fallback to first active project).
- Render `Cancel` (`NotButtonVariant.outline`) and `Add task` (`NotButtonVariant.primary`, `expand: true`, disabled when projects list is empty or submitting).
- On valid submit, call `ref.read(tasksControllerProvider.notifier).createTask(projectId: selectedId, title: trimmed)`, pop with the created `Task`, and show a floating SnackBar (`AppStrings.taskCreated`).
- In `apps/mobile/lib/core/router/app_router.dart`, pass `onAddPressed: () => showQuickCaptureSheet(context)` to `AppShell`.

- [ ] **Step 5: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/core/strings/app_strings_test.dart test/features/tasks/quick_capture_sheet_test.dart test/core/router/app_router_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart apps/mobile/lib/core/router/app_router.dart apps/mobile/test/features/tasks/quick_capture_sheet_test.dart
git commit -m "feat(mobile): add QuickCaptureSheet and wire floating add button"
```

---

### Task 4: Project create/rename sheet (`ProjectFormSheet`) and actions sheet (`ProjectActionsSheet`)

**Files:**

- Create: `apps/mobile/lib/features/projects/ui/project_form_sheet.dart`
- Create: `apps/mobile/lib/features/projects/ui/project_actions_sheet.dart`
- Test: `apps/mobile/test/features/projects/project_sheets_test.dart`

**Interfaces:**

- Consumes: `Project`, `ProjectsController`, `showNotBottomSheet`, `showNotUndoToast`, `NotInput`, `NotButton`, `AppStrings`
- Produces:
  - `Future<Project?> showCreateProjectSheet(BuildContext context)`
  - `Future<bool?> showRenameProjectSheet(BuildContext context, {required Project project})`
  - `Future<void> showProjectActionsSheet(BuildContext context, {required Project project})`

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/projects/project_sheets_test.dart`:

- `create project sheet validates empty name and creates project via ProjectsController`
- `rename project sheet pre-fills name and calls updateProject`
- `actions sheet hides Archive and Delete for General inbox project`
- `actions sheet archives non-inbox project and Undo toast unarchives it`
- `actions sheet confirms before deleting non-inbox project`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/projects/project_sheets_test.dart; Pop-Location`
Expected: FAIL (`project_form_sheet.dart` and `project_actions_sheet.dart` do not exist).

- [ ] **Step 3: Implement `ProjectFormSheet` and `ProjectActionsSheet`**

- `project_form_sheet.dart`: `showCreateProjectSheet` and `showRenameProjectSheet` using `showNotBottomSheet`, `NotInput(label: AppStrings.projectNameLabel, hintText: AppStrings.projectNameHint, autofocus: true)`, inline validation (`AppStrings.projectNameRequired`), and `Cancel` (`outline`) + `Create project`/`Save` (`primary`) buttons.
- `project_actions_sheet.dart`: `showProjectActionsSheet` using `showNotBottomSheet(title: project.name)` with `48dp` action rows (`ListTile` / `InkWell`):
  - `Pin` / `Unpin` (`LucideIcons.pin` / `LucideIcons.pinOff`) — calls `updateProject(projectId: project.id, pinned: project.pinnedAt == null)`
  - `Rename project` (`LucideIcons.pencil`) — shown when `project.archivedAt == null`; closes actions sheet and opens `showRenameProjectSheet`
  - `Archive` / `Unarchive` (`LucideIcons.archive` / `LucideIcons.archiveRestore`) — hidden when `project.isInbox`; on archive, calls `updateProject(archived: true)` and shows `showNotUndoToast(message: AppStrings.projectArchived, onUndo: () => updateProject(archived: false))`
  - `Delete` (`LucideIcons.trash2`, `scheme.error`) — hidden when `project.isInbox`; opens confirmation `AlertDialog` (`deleteProjectConfirmTitle`, `deleteProjectConfirmBody`, `Cancel`, destructive `Delete`) before calling `deleteProject(project.id)`

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/projects/project_sheets_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/projects/ui/project_form_sheet.dart apps/mobile/lib/features/projects/ui/project_actions_sheet.dart apps/mobile/test/features/projects/project_sheets_test.dart
git commit -m "feat(mobile): add project create, rename, and actions sheets"
```

---

### Task 5: Home `ProjectsScreen` and router integration

**Files:**

- Create: `apps/mobile/lib/features/projects/ui/projects_screen.dart`
- Modify: `apps/mobile/lib/core/router/app_routes.dart`
- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Test: `apps/mobile/test/features/projects/projects_screen_test.dart`
- Modify: `apps/mobile/test/core/router/app_router_test.dart` (if needed to match real `ProjectsScreen`)

**Interfaces:**

- Consumes: `projectsStreamProvider(includeArchived: true)`, `projectTaskCountsProvider`, `syncEngineProvider`, `authControllerProvider`, `showCreateProjectSheet`, `showProjectActionsSheet`, `NotCard`, `NotBadge`, `NotProgressBar`, `NotSearchBar`, `NotFilterBar`, `NotEmptyState`, `NotButton`
- Produces: `class ProjectsScreen extends ConsumerStatefulWidget` mounted at `AppRoutes.projects`, plus `AppRoutes.projectBoard(String projectId)` stub route (`/projects/:projectId`)

- [ ] **Step 1: Write the failing widget tests for `ProjectsScreen`**

Create `apps/mobile/test/features/projects/projects_screen_test.dart`:

- `renders loading indicator, error state with retry, and empty state with Create project CTA`
- `renders General first, then pinned, then recent projects on neutral NotCard with status count chips and progress bar`
- `shows agent badge when project createdBy is agent`
- `filters projects by search query and All, Pinned, Archived chips and restores list on Clear filters`
- `opens ProjectActionsSheet on overflow tap or long press`
- `renders cleanly without overflow at 360x800 in Light and Dark modes at 1.3x text scale with long names`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/projects/projects_screen_test.dart; Pop-Location`
Expected: FAIL (`projects_screen.dart` does not exist).

- [ ] **Step 3: Implement `ProjectsScreen` and wire into `app_routes.dart` & `app_router.dart`**

- In `apps/mobile/lib/features/projects/ui/projects_screen.dart`:
  - Watch `projectsStreamProvider(includeArchived: true)` and `projectTaskCountsProvider`.
  - Header row: `NotBrandMark(size: 28, withBackground: true)`, `AppStrings.navProjects` (`headlineMedium`), `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.folderPlus, semanticLabel: AppStrings.createProject)` opening `showCreateProjectSheet(context)`, and `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.logOut, semanticLabel: AppStrings.signOut)` calling `authControllerProvider.notifier.signOut()`.
  - `NotSearchBar` + `NotFilterBar<_ProjectFilter>` (`All` `LucideIcons.layers`, `Pinned` `LucideIcons.pin`, `Archived` `LucideIcons.archive`).
  - `RefreshIndicator` wrapping the list (`onRefresh: () => ref.read(syncEngineProvider).syncNow()`).
  - Each project rendered in a neutral `NotCard(size: NotCardSize.sm, onTap: ..., onLongPress: ...)`:
    - Leading icon: project emoji if present, else `LucideIcons.inbox` (`isInbox`) or `LucideIcons.folderKanban`.
    - Title (`titleMedium`, `maxLines: 1`, `overflow: TextOverflow.ellipsis`) + optional `LucideIcons.pin` indicator + overflow `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.ellipsisVertical, semanticLabel: AppStrings.projectActionsLabel)`.
    - `Wrap` of `NotBadge` chips: `Todo` (`todo`), `Doing` (`doing`), `Done` (`done`), plus `NotBadge(variant: NotBadgeVariant.agent, icon: LucideIcons.bot, label: project.createdByLabel ?? AppStrings.welcomePreviewMcpLabel)` when `project.createdBy == 'agent'`, plus `Archived` badge when `project.archivedAt != null`.
    - `NotProgressBar(value: counts.progress, semanticLabel: AppStrings.statusDone)` when `counts.total > 0`.
  - Empty states use `NotEmptyState(mediaVariant: NotEmptyMediaVariant.icon, ...)`.
- In `apps/mobile/lib/core/router/app_routes.dart`, add `static String projectBoard(String projectId) => '/projects/$projectId';`.
- In `apps/mobile/lib/core/router/app_router.dart`, replace the `AppRoutes.projects` placeholder with `const ProjectsScreen()` and add child route `:projectId` showing a minimal `Scaffold` with back button and `NotEmptyState(icon: LucideIcons.kanban, title: ..., description: AppStrings.boardComingSoon)`.

- [ ] **Step 4: Run full mobile quality gates**

Run:

```powershell
Push-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
Pop-Location
```
Expected: `0 changed`, `No issues found!`, all tests pass.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/projects/ui/projects_screen.dart apps/mobile/lib/core/router/app_routes.dart apps/mobile/lib/core/router/app_router.dart apps/mobile/test/features/projects/projects_screen_test.dart apps/mobile/test/core/router/app_router_test.dart
git commit -m "feat(mobile): build Home ProjectsScreen with search, filters, and actions"
```
