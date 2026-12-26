# Mobile Board Screen (`/projects/:projectId`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the mobile per-project kanban `ProjectBoardScreen` with status counter tabs, full-width task cards, swipe and button status advance with haptics and Undo toast, `TaskDetailSheet` (status, description, 1-level subtasks, linked notes placeholder), and `TaskActionsSheet` (move with Undo, duplicate, confirmed delete).

**Architecture:** Keep `TasksController` alive (`@Riverpod(keepAlive: true)`) and add a reactive `watchTaskLinkCounts(projectId)` query on `AppDatabase`. Compose the board under `apps/mobile/lib/features/tasks/ui/` using existing `Not*` `base-luma` widgets (`NotCard`, `NotBadge`, `NotProgressBar`, `NotSegmentedControl`, `NotEmptyState`, `showNotBottomSheet`, `showNotUndoToast`), and replace the `/projects/:projectId` stub in `app_router.dart`.

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 (`@riverpod` codegen), Freezed 3, Drift (SQLite), `go_router`, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R3), [DESIGN.md](../../DESIGN.md) (sections 2.2, 5, 6, 10), [TASK.md](../../TASK.md).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` (`NotRadius`, `NotSpacing`, `NotIconSize`, `NotSizes`, `NotBorder`, `NotShadows`, `NotDuration`, `NotCurves`) and `NotTheme` exclusively; no raw hex colors or ad-hoc text styles.
- Keep task cards on neutral `NotCard` surfaces; use color only in status/agent `NotBadge` chips, `NotProgressBar`, and primary CTAs.
- All sheets use `showNotBottomSheet` (`useRootNavigator: true`) and dialogs pass `useRootNavigator: true` so modals render above `NotFloatingNav`.
- All user-facing strings live in `AppStrings` (en-US, no ampersands, no em dashes, no emojis as UI icons).
- Minimum touch target `48dp` (`NotSizes.minTouchTarget`), TalkBack semantics on icon-only controls, reduce-motion respected, zero code comments, zero AI attribution.
- Do not commit generated `*.g.dart` or `*.freezed.dart` files; regenerate locally with `mise run mobile:gen`.
- Note on `TASK.md` card menu item `archive`: the task schema has `todo`/`doing`/`done` plus `deleted_at` (no per-task `archived_at`), so the card long-press menu exposes `Advance`, `Move to project`, `Duplicate`, and `Delete`.

## Review Focus

1. **Archived project read-only enforcement on Board:** Opening an archived project must disable swipe-to-advance, hide `→` and add-subtask controls, show a read-only banner, and guard mutations cleanly without throwing `StateError`. (Pinned in Tasks 2, 4, and 5.)
2. **Riverpod 3 `keepAlive` & unmounted card safety on Move / Advance Undo:** Advancing a card moves it out of the current column (unmounting the `TaskCard`), and moving a task removes it from the project; capturing `ScaffoldMessengerState` and keeping `TasksController` alive ensures Undo toasts always display and revert cleanly without `UnmountedRefException`. (Pinned in Tasks 1, 3, and 5.)
3. **1-level subtask cap:** Subtasks (`parentId != null`) are excluded from top-level board columns, counted in their parent card's progress badge, and never offer nested sub-subtask creation. (Pinned in Tasks 2, 4, and 5.)
4. **Re-entrancy guard on detail save and subtask add:** Submitting via keyboard Done twice while an async write is in flight must not create duplicate subtasks or duplicate updates. (Pinned in Task 4.)
5. **Narrow viewport (`360x800`) + `1.3x` font scale resilience:** Status segmented bar with counts, long task titles, subtask/link/agent chips, and `→` button must render in Light and Dark modes with zero `RenderFlex` overflow. (Pinned in Tasks 2 and 5.)

---

### Task 1: Keep `TasksController` alive, add linked-note counts stream, and add Board `AppStrings`

**Files:**

- Modify: `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/features/tasks/data/tasks_repository.dart`
- Modify: `apps/mobile/lib/features/tasks/providers/tasks_providers.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Test: `apps/mobile/test/core/database/app_database_test.dart`

**Interfaces:**

- Consumes: `AppDatabase.localTaskNoteLinks`, `AppDatabase.localTasks`, `tasksRepositoryProvider`
- Produces:
  - `Stream<Map<String, int>> AppDatabase.watchTaskLinkCounts(String projectId)`
  - `Stream<Map<String, int>> TasksRepository.watchTaskLinkCounts(String projectId)`
  - `@riverpod Stream<Map<String, int>> projectTaskLinkCounts(Ref ref, String projectId)`
  - `@Riverpod(keepAlive: true) class TasksController`

- [ ] **Step 1: Write the failing database test**

In `apps/mobile/test/core/database/app_database_test.dart`, add test `'watchTaskLinkCounts counts active linked notes per task and excludes deleted links'`:

- Insert project `p1`, task `t1`, notes `n1` and `n2`, one active link `(t1, n1)`, and one soft-deleted link `(t1, n2, deletedAt: now)`.
- Assert `await database.watchTaskLinkCounts('p1').first` equals `{'t1': 1}`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart; Pop-Location`
Expected: FAIL (`watchTaskLinkCounts` not defined).

- [ ] **Step 3: Implement `watchTaskLinkCounts`, `keepAlive` on `TasksController`, and Board `AppStrings`**

- In `AppDatabase`, add `watchTaskLinkCounts(String projectId)` joining `localTaskNoteLinks` with `localTasks` where `task.projectId == projectId`, `task.deletedAt.isNull()`, and `link.deletedAt.isNull()`, folding counts by `taskId`.
- Expose `watchTaskLinkCounts(String projectId)` on `TasksRepository`, add `@riverpod Stream<Map<String, int>> projectTaskLinkCounts(Ref ref, String projectId)`, and annotate `TasksController` with `@Riverpod(keepAlive: true)`.
- Add Board strings to `AppStrings` (and `allValues`): `advanceStatus`, `movedToStatus`, `moveToProject`, `taskMoved`, `duplicate`, `taskDuplicated`, `taskDeleted`, `deleteTaskConfirmTitle`, `deleteTaskConfirmBody`, `descriptionLabel`, `descriptionHint`, `subtasksLabel`, `addSubtaskHint`, `addSubtask`, `linkedNotesLabel`, `linkedNotesPlaceholder`, `taskActionsLabel`, `noOtherProjects`, `subtasksCountSuffix`, `notesCountSingular`, `notesCountPlural`, `emptyColumnBody`, `projectNotFound`.
- Run `mise run mobile:gen`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart test/core/strings/app_strings_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/database/app_database.dart apps/mobile/lib/features/tasks/data/tasks_repository.dart apps/mobile/lib/features/tasks/providers/tasks_providers.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/core/database/app_database_test.dart
git commit -m "feat(mobile): add task link counts stream, keepAlive TasksController, and board strings"
```

---

### Task 2: `TaskCard` widget with swipe-to-advance, `→` button, haptics, and metadata chips

**Files:**

- Create: `apps/mobile/lib/features/tasks/ui/task_card.dart`
- Test: `apps/mobile/test/features/tasks/task_card_test.dart`

**Interfaces:**

- Consumes: `Task`, `TaskStatus`, `NotCard`, `NotBadge`, `NotButton`, `NotTokens`, `AppStrings`
- Produces:
  - `class TaskCard extends StatelessWidget` with required `task`, `onTap`, `onLongPress`, optional `onAdvance`, `totalSubtasks = 0`, `doneSubtasks = 0`, `linkedNotesCount = 0`, `isReadOnly = false`.

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/tasks/task_card_test.dart`:

- `renders title, subtask progress badge, linked note badge, agent badge, and advance button`
- `calls onAdvance when tapping the arrow button or swiping right`
- `hides advance button and disables swipe on Done tasks and when read-only`
- `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_card_test.dart; Pop-Location`
Expected: FAIL (`task_card.dart` does not exist).

- [ ] **Step 3: Implement `TaskCard`**

Create `apps/mobile/lib/features/tasks/ui/task_card.dart`:

- `canAdvance = !isReadOnly && task.status != TaskStatus.done && onAdvance != null`.
- Wrap `NotCard(size: NotCardSize.sm, onTap: onTap, onLongPress: onLongPress)` in `Dismissible(key: ValueKey(task.id), direction: DismissDirection.startToEnd, confirmDismiss: (_) async { HapticFeedback.mediumImpact(); onAdvance!(); return false; }, ...)` only when `canAdvance` is true, with a soft `primarySoft` background showing `LucideIcons.arrowRight` and next status label.
- Inside `NotCard`: title row (`Expanded` `titleMedium` + optional `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.arrowRight, semanticLabel: AppStrings.advanceStatus)` calling `HapticFeedback.lightImpact()` then `onAdvance!()`), plus `Wrap` of `NotBadge` chips for subtasks (`'$doneSubtasks/$totalSubtasks'`, `LucideIcons.listChecks`), linked notes (`linkedNotesCount > 0`, `LucideIcons.fileText`), and agent (`task.createdBy == 'agent'`, `LucideIcons.bot`).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_card_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ui/task_card.dart apps/mobile/test/features/tasks/task_card_test.dart
git commit -m "feat(mobile): add TaskCard with swipe-to-advance, haptics, and metadata chips"
```

---

### Task 3: `TaskActionsSheet` (Move with Undo toast, Duplicate, confirmed Delete)

**Files:**

- Create: `apps/mobile/lib/features/tasks/ui/task_actions_sheet.dart`
- Test: `apps/mobile/test/features/tasks/task_actions_sheet_test.dart`

**Interfaces:**

- Consumes: `Task`, `Project`, `TasksController`, `projectsStreamProvider(includeArchived: false)`, `showNotBottomSheet`, `NotButton`, `AppStrings`
- Produces: `Future<void> showTaskActionsSheet(BuildContext context, {required Task task, bool isReadOnly = false})`

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/tasks/task_actions_sheet_test.dart`:

- `moves task to another active project and Undo toast moves it back`
- `duplicates task and shows confirmation SnackBar`
- `confirms before deleting task`
- `hides mutating actions when project is read-only`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_actions_sheet_test.dart; Pop-Location`
Expected: FAIL (`task_actions_sheet.dart` does not exist).

- [ ] **Step 3: Implement `TaskActionsSheet`**

Create `apps/mobile/lib/features/tasks/ui/task_actions_sheet.dart`:

- Capture `hostMessenger = ScaffoldMessenger.maybeOf(context)` and `hostNavigator = Navigator.maybeOf(context, rootNavigator: true)` synchronously before `showNotBottomSheet`.
- When `!isReadOnly`, render `48dp` action rows:
  - `Advance status` (when `task.status != TaskStatus.done`)
  - `Move to project` (when `task.parentId == null`): closes sheet and opens a project-picker bottom sheet listing active projects where `project.id != task.projectId` (or shows `AppStrings.noOtherProjects`). Selecting a project calls `moveTask(taskId: task.id, targetProjectId: target.id)` inside `try/catch` and shows a floating Undo `SnackBar` whose Undo calls `moveTask(taskId: task.id, targetProjectId: task.projectId, status: task.status)`.
  - `Duplicate`: calls `duplicateTask(task.id)` inside `try/catch` and shows `AppStrings.taskDuplicated`.
  - `Delete` (`scheme.error`): opens confirmation `AlertDialog(useRootNavigator: true)` before calling `deleteTask(task.id)` inside `try/catch` and showing `AppStrings.taskDeleted`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_actions_sheet_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ui/task_actions_sheet.dart apps/mobile/test/features/tasks/task_actions_sheet_test.dart
git commit -m "feat(mobile): add TaskActionsSheet with move undo, duplicate, and delete"
```

---

### Task 4: `TaskDetailSheet` (status, description, 1-level subtask checklist, linked notes placeholder)

**Files:**

- Create: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`
- Test: `apps/mobile/test/features/tasks/task_detail_sheet_test.dart`

**Interfaces:**

- Consumes: `Task`, `TaskStatus`, `projectTasksProvider`, `tasksControllerProvider`, `showNotBottomSheet`, `NotSegmentedControl`, `NotInput`, `NotProgressBar`, `NotButton`, `NotBadge`
- Produces: `Future<void> showTaskDetailSheet(BuildContext context, {required String projectId, required String taskId, bool isReadOnly = false})`

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/tasks/task_detail_sheet_test.dart`:

- `changes status and saves updated title and description`
- `renders subtask checklist with progress bar, toggles subtask status, and adds a new subtask`
- `renders linked notes placeholder section and disables editing when read-only`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_detail_sheet_test.dart; Pop-Location`
Expected: FAIL (`task_detail_sheet.dart` does not exist).

- [ ] **Step 3: Implement `TaskDetailSheet`**

Create `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`:

- Watch `projectTasksProvider(projectId)` to resolve the live `task` and its subtasks (`t.parentId == taskId`).
- Status selector: `NotSegmentedControl<TaskStatus>` (`Todo`, `Doing`, `Done`); when `!isReadOnly`, changing status calls `updateTask(taskId: task.id, status: next)`.
- Editable `NotInput` for title (`maxLines: 1`) and description (`maxLines: 3`) with `Save` button (`_isSaving` re-entrancy guard) when `!isReadOnly` (read-only mode disables inputs).
- Subtask section (only when `task.parentId == null`): header with `done / total`, `NotProgressBar`, checklist rows with `Checkbox` (`48dp` target, `HapticFeedback.selectionClick()`, toggles `todo` <-> `done`) and delete icon button, plus inline add-subtask row (`NotInput` + add button with `_isAddingSubtask` guard) calling `createTask(projectId: projectId, parentId: task.id, title: trimmed)`.
- Linked notes placeholder section: heading `AppStrings.linkedNotesLabel` + quiet description `AppStrings.linkedNotesPlaceholder`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/task_detail_sheet_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/test/features/tasks/task_detail_sheet_test.dart
git commit -m "feat(mobile): add TaskDetailSheet with subtasks and linked notes placeholder"
```

---

### Task 5: `ProjectBoardScreen` (`/projects/:projectId`) and router wiring

**Files:**

- Create: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`
- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Test: `apps/mobile/test/features/tasks/project_board_screen_test.dart`

**Interfaces:**

- Consumes: `projectsStreamProvider(includeArchived: true)`, `projectTasksProvider`, `projectTaskLinkCountsProvider`, `tasksControllerProvider`, `syncEngineProvider`, `TaskCard`, `showTaskDetailSheet`, `showTaskActionsSheet`, `showQuickCaptureSheet`, `showProjectActionsSheet`
- Produces: `class ProjectBoardScreen extends ConsumerStatefulWidget` mounted at `/projects/:projectId` in `app_router.dart`

- [ ] **Step 1: Write the failing widget tests**

Create `apps/mobile/test/features/tasks/project_board_screen_test.dart`:

- `shows status bar counts (Todo, Doing, Done) and switches one column at a time`
- `advances task with arrow button and Undo toast restores previous status`
- `excludes subtasks from top-level list and displays subtask progress on parent card`
- `shows read-only banner and hides advance controls for archived projects`
- `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/project_board_screen_test.dart; Pop-Location`
Expected: FAIL (`project_board_screen.dart` does not exist).

- [ ] **Step 3: Implement `ProjectBoardScreen` and wire `app_router.dart`**

- Create `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`:
  - Watch `projectsStreamProvider(includeArchived: true)` to find `project` by `projectId`, `projectTasksProvider(projectId)`, and `projectTaskLinkCountsProvider(projectId)`.
  - AppBar with back navigation, project title, and overflow `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.ellipsisVertical)` opening `showProjectActionsSheet(context, project: project)`.
  - If `project.archivedAt != null`, show a quiet read-only banner (`AppStrings.projectArchivedReadOnlyError`).
  - Status bar: `NotSegmentedControl<TaskStatus>` with `Todo (${todo.length})`, `Doing (${doing.length})`, `Done (${done.length})`.
  - Compute `subtasksByParent` map so only top-level tasks (`parentId == null`) render in the active column, passing `totalSubtasks`, `doneSubtasks`, and `linkedNotesCount` to `TaskCard`.
  - `onAdvance`: calls `tasksControllerProvider.notifier.advanceStatus(task.id)` and shows floating Undo `SnackBar` (`AppStrings.movedToStatus`) whose Undo calls `updateTask(taskId: task.id, status: previousStatus)`.
  - Empty column renders `NotEmptyState` with `Add task` CTA (when `!isReadOnly`) calling `showQuickCaptureSheet(context, initialProjectId: projectId)`.
- In `apps/mobile/lib/core/router/app_router.dart`, replace the `:projectId` stub with `ProjectBoardScreen(projectId: state.pathParameters['projectId']!)`.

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
git add apps/mobile/lib/features/tasks/ui/project_board_screen.dart apps/mobile/lib/core/router/app_router.dart apps/mobile/test/features/tasks/project_board_screen_test.dart
git commit -m "feat(mobile): build ProjectBoardScreen and wire /projects/:projectId route"
```
