# Phase 4C: Mobile P1 Productivity Features Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement all 13 Phase 4C P1 mobile features across fast capture, board bulk productivity, note authoring (including authenticated image uploads), and quick workspace navigation with zero skipped items.

**Architecture:** Split into three independently shippable milestones: (1) Capture, Sharing & Quick Switcher using pure Dart parsers plus a zero-dependency Kotlin `MethodChannel` for Android intents, share sheet, home widget, and Quick Settings tile; (2) Board Productivity extending `ProjectBoardScreen`, `AddTaskSheet`, and `TaskDetailSheet` over existing offline-first Drift + outbox repositories; (3) Notes Power Features adding `[[wiki link]]` autocomplete, Read-mode heading outline, Markdown templates, and end-to-end authenticated image uploads backed by a new `apps/api` `attachments` module (Cloudflare R2 on Workers, local temp store in Bun dev/tests) plus `image_picker` on mobile.

**Tech Stack:** Flutter (Riverpod 3 codegen, Freezed 3, Drift, go_router, Dio, `flutter_markdown_plus`, `image_picker`), Android Kotlin (`MethodChannel`, `AppWidgetProvider`, `TileService`, `Intent.ACTION_SEND`), ElysiaJS 2 RC + Zod 4 + Drizzle ORM 1.0 RC + Cloudflare R2 (`R2Bucket`).

**Spec:** [TASK.md](../../TASK.md) (Phase 4: Views, Capture, Board, Notes, Agents and data) and [PRODUCT.md](../../PRODUCT.md).

## Feature Coverage Matrix

| Group   | Requirement                                                       | Task    |
| ------- | ----------------------------------------------------------------- | ------- |
| Capture | `#project` shortcut in titles                                     | Task 1  |
| Capture | Paste bulleted list to create subtasks                            | Task 2  |
| Capture | Share to Not from other apps (Android share sheet)                | Task 5  |
| Capture | Home screen widget & Quick Settings tile                          | Task 5  |
| Board   | Multi-select & bulk actions (move / status / delete)              | Task 6  |
| Board   | Collapse `Done` column + "archive all done"                       | Task 7  |
| Board   | "Save and add another" fast task/subtask creation                 | Task 8  |
| Notes   | `[[wiki link]]` autocomplete                                      | Task 9  |
| Notes   | Outline from headings in Read mode                                | Task 10 |
| Notes   | Note templates (lecture notes, technical decision, meeting notes) | Task 11 |
| Notes   | Images in notes (upload + authenticated render)                   | Task 12 |
| Other   | Quick switcher & recently opened                                  | Task 4  |
| Other   | Share task/note as text + copy task as Markdown                   | Task 3  |

## Global Constraints

- **API is the only door to data** (`AGENTS.md` Rule 1); authorization always goes through `project_members` and foreign resources answer `404`, never `403` (Rule 3).
- **Zero hard deletes** for tasks/notes (`deleted_at` soft delete; "Archive all done" soft-deletes completed tasks so they remain restorable via Trash).
- **Theme tokens only** (`ColorScheme` + `NotColors`, zero `Color(0x...)` literals in widgets), zero emojis as UI icons (`LucideIcons.*` only), minimum `48dp` touch targets, `en-US` copy centralized in `AppStrings`.
- **Zero code comments** in hand-authored source files; **zero AI attribution** in commits or PRs.
- **New dependency gate:** Task 12 requires adding `image_picker` to `apps/mobile/pubspec.yaml` via `flutter pub add image_picker` — confirm with the user before installing. All Tasks 1–11 require **zero** new pub packages.
- **Contract sync:** Task 12 modifies API routes and schemas, so `mise run gen` (`packages/api-spec/openapi.json` + `packages/api-client-dart`) and `mise run check` must pass.
- **Android `minSdk`:** `24` (supports `TileService` and `AppWidgetProvider` natively without version guards except `PendingIntent.FLAG_IMMUTABLE` on API 23+).

## Review Focus

1. **Unknown `#tag` or archived `#project` in Quick Capture:** typing `#backend` when no active project matches (or the project is archived) must leave the text untouched as part of the task/note title and keep the default/selected project instead of failing or stripping the word.
2. **Pasting single-line text or non-bullet paragraphs into subtask input:** normal single-line paste must never trigger the bulk-subtask prompt; only >= 2 parsed bullet/numbered lines trigger batch creation, and empty bullets (`- `) are ignored.
3. **Read-only archived project board:** entering multi-select, running "Archive all done", or adding subtasks/tasks must be disabled/hidden when `project.archivedAt != null` so read-only invariants hold offline and online.
4. **Malformed or oversized image uploads (`POST /notes/:noteId/images`):** spoofed `Content-Type` headers (e.g., HTML/SVG claiming `image/png`) must be rejected via magic-byte inspection (`400`), payloads > 5 MB rejected (`413`), and non-member note IDs must return `404` before touching R2.
5. **Cold-start vs warm-start Android `ACTION_SEND` / Widget / Quick Settings intent before auth:** if the user is signed out when launching Quick Capture from the widget or share sheet, stash the pending intent safely in memory until authentication completes (never bypass the auth guard or crash before `GoRouter` is ready).

---

## Milestone 1: Capture, Sharing & Quick Switcher

### Task 1: `#project` Inline Shortcut Parser & Capture Integration

**Files:**

- Create: `apps/mobile/lib/features/tasks/data/project_shortcut_parser.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/add_task_sheet.dart`
- Test: `apps/mobile/test/features/tasks/project_shortcut_parser_test.dart`

**Interfaces:**

- Produces:
  - `class ProjectShortcutMatch { final Project project; final String cleanedTitle; final String matchedToken; }`
  - `ProjectShortcutMatch? parseProjectShortcut(String input, List<Project> activeProjects)`

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/features/tasks/project_shortcut_parser_test.dart`**

Assert:

- `parseProjectShortcut('Draft spec #not-app', projects)` matches project `"Not App"` (case-insensitive, spaces normalized to `-`) and returns `cleanedTitle == 'Draft spec'`.
- `parseProjectShortcut('#general Buy milk', projects)` matches `"General"` and returns `cleanedTitle == 'Buy milk'`.
- `parseProjectShortcut('Fix #unknown bug', projects)` returns `null` (leaves unknown tags untouched).
- `parseProjectShortcut('Task #archived-proj', activeProjects)` returns `null` when archived projects are excluded.
- `parseProjectShortcut('Only #not-app', projects)` returns `cleanedTitle == ''` so caller knows title still needs text.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/project_shortcut_parser_test.dart`
Expected: FAIL (`project_shortcut_parser.dart` not found).

- [ ] **Step 3: Implement `parseProjectShortcut` in `apps/mobile/lib/features/tasks/data/project_shortcut_parser.dart`**

Match `#([a-zA-Z0-9_-]+)` tokens against `activeProjects` by normalizing project names (`name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-')`). Take the last matching token in the input, remove only that matched token, collapse extra whitespace, and trim.

- [ ] **Step 4: Wire into `QuickCaptureSheet` and `AddTaskSheet`**

On title text change, call `parseProjectShortcut(value, activeProjects)`. When a match is found and the user has not manually overridden the project picker after that token, auto-select `match.project.id` and display a subtle `NotBadge` hint showing the matched project. On submit, save `match.cleanedTitle` (if non-empty; otherwise show `AppStrings.taskTitleRequired`).

- [ ] **Step 5: Run tests & analyzer**

Run: `dart analyze lib/features/tasks/data/project_shortcut_parser.dart lib/features/tasks/ui/quick_capture_sheet.dart lib/features/tasks/ui/add_task_sheet.dart; flutter test test/features/tasks/project_shortcut_parser_test.dart`
Expected: PASS, 0 analyzer issues.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/features/tasks/data/project_shortcut_parser.dart apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart apps/mobile/lib/features/tasks/ui/add_task_sheet.dart apps/mobile/test/features/tasks/project_shortcut_parser_test.dart
git commit -m "feat(mobile): add inline #project shortcut in quick capture and task sheets"
```

---

### Task 2: Paste Bulleted List to Create Subtasks

**Files:**

- Create: `apps/mobile/lib/features/tasks/data/bullet_list_parser.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `pasteSubtasksBanner`, `addSubtasksAction`)
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/add_task_sheet.dart`
- Test: `apps/mobile/test/features/tasks/bullet_list_parser_test.dart`

**Interfaces:**

- Produces: `List<String> parseBulletedSubtasks(String raw)` (returns empty list when fewer than 2 valid bullet items exist).

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/features/tasks/bullet_list_parser_test.dart`**

Assert:

- Parses `- One\n- Two\n- Three` -> `['One', 'Two', 'Three']`.
- Parses `* Alpha\n• Beta\n- [ ] Gamma\n1. Delta` -> `['Alpha', 'Beta', 'Gamma', 'Delta']`.
- Single line `- Only one` or plain paragraph `Line one\nLine two` without bullet markers -> `[]`.
- Ignores blank bullets (`- \n- Valid 1\n- Valid 2` -> `['Valid 1', 'Valid 2']`).

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/bullet_list_parser_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `parseBulletedSubtasks` in `apps/mobile/lib/features/tasks/data/bullet_list_parser.dart`**

Split on `\r?\n`, match leading `^\s*(?:[-*•]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)(.+)$`, trim captures, drop empties, and return the list only if `items.length >= 2` (else `const []`).

- [ ] **Step 4: Wire into subtask inputs in `TaskDetailSheet` and `AddTaskSheet`**

Allow multi-line paste in the subtask `TextField` (`keyboardType: TextInputType.multiline`, `maxLines: 1`, `textInputAction: TextInputAction.done`). When `onChanged` detects `parseBulletedSubtasks(value)` is non-empty, show an inline confirmation bar (`"Add N subtasks"`) below the input. Tapping it batch-creates all subtasks (via `tasksControllerProvider.notifier.createTask(parentId: ...)` in `TaskDetailSheet` or appends to `_queuedSubtasks` in `AddTaskSheet`) and clears the input.

- [ ] **Step 5: Run tests & analyzer**

Run: `flutter test test/features/tasks/bullet_list_parser_test.dart test/core/strings/app_strings_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/features/tasks/data/bullet_list_parser.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/lib/features/tasks/ui/add_task_sheet.dart apps/mobile/test/features/tasks/bullet_list_parser_test.dart
git commit -m "feat(mobile): support pasting bulleted lists to batch-create subtasks"
```

---

### Task 3: Share Task/Note as Text & Copy Task as Markdown

**Files:**

- Create: `apps/mobile/lib/core/platform/native_share_service.dart`
- Create: `apps/mobile/lib/features/tasks/data/task_markdown_formatter.dart`
- Modify: `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt` (add `id.my.muzone.not_mobile/share` `MethodChannel` invoking `Intent.ACTION_SEND` chooser)
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `copyAsMarkdown`, `shareAsText`, `taskCopiedMarkdown`)
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/task_actions_sheet.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_actions_sheet.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Test: `apps/mobile/test/features/tasks/task_markdown_formatter_test.dart`

**Interfaces:**

- Produces:
  - `String formatTaskAsMarkdown({required Task task, required List<Task> subtasks, String? projectName})`
  - `Future<bool> sharePlainText({required String text, String? subject})` in `NativeShareService`

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/features/tasks/task_markdown_formatter_test.dart`**

Assert:

- Top-level `doing` task with description and 2 subtasks (1 `done`, 1 `todo`) formats as:

  ```markdown
  - [ ] Build Home Hub *(Doing · Not App)*

    Combine search and summary

    - [x] Add bento tiles
    - [ ] Wire tests
  ```
- Completed task starts with `- [x]`, and empty description omits the blank description paragraph.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/task_markdown_formatter_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `formatTaskAsMarkdown`, `NativeShareService`, and Kotlin `ACTION_SEND` handler**

In `MainActivity.kt`, add `MethodChannel(binaryMessenger, SHARE_CHANNEL)` handling `shareText(text, subject)` with `Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, text); ... }` and `startActivity(Intent.createChooser(intent, subject))`. In Dart, wrap with graceful `MissingPluginException` fallback in widget tests.

- [ ] **Step 4: Wire actions into `TaskDetailSheet`, `TaskActionsSheet`, `NoteActionsSheet`, and `NoteEditorScreen`**

Add `Copy as Markdown` (`Clipboard.setData` + snackbar) and `Share as text` (`NativeShareService.sharePlainText`) to task overflow menus; add `Share as text` (sharing `title\n\nbodyMarkdown`) to note actions/editor overflow menu.

- [ ] **Step 5: Run tests & analyzer**

Run: `flutter test test/features/tasks/task_markdown_formatter_test.dart test/core/strings/app_strings_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt apps/mobile/lib/core/platform/native_share_service.dart apps/mobile/lib/features/tasks/data/task_markdown_formatter.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/lib/features/tasks/ui/task_actions_sheet.dart apps/mobile/lib/features/notes/ui/note_actions_sheet.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/tasks/task_markdown_formatter_test.dart
git commit -m "feat(mobile): add copy task as Markdown and share task/note as text"
```

---

### Task 4: Quick Switcher & Recently Opened

**Files:**

- Create: `apps/mobile/lib/features/home/data/recent_items_store.dart`
- Create: `apps/mobile/lib/features/home/providers/quick_switcher_providers.dart`
- Create: `apps/mobile/lib/features/home/ui/quick_switcher_sheet.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `quickSwitcherTitle`, `quickSwitcherHint`, `recentlyOpenedTitle`, `quickSwitcherEmpty`)
- Modify: `apps/mobile/lib/features/home/ui/home_screen.dart` (add Quick Switcher icon button `LucideIcons.compass` next to Settings)
- Modify: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart` (record project open)
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart` (record task open)
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart` (record note open)
- Test: `apps/mobile/test/features/home/quick_switcher_test.dart`

**Interfaces:**

- Produces:
  - `enum RecentEntityType { project, task, note }`
  - `class RecentItem { final RecentEntityType type; final String id; final String? projectId; final String title; final DateTime openedAt; }`
  - `Future<void> recordRecentItem(RecentItem item)` (persists JSON list capped at 15 deduplicated entries in `FlutterSecureStorage` or app support file via `path_provider`, cleared on sign-out in `AuthController`)
  - `Future<void> showQuickSwitcherSheet(BuildContext context)`

- [ ] **Step 1: Write failing widget & store tests in `apps/mobile/test/features/home/quick_switcher_test.dart`**

Assert:

- `RecentItemsStore` deduplicates by `(type, id)`, moves most recent to index 0, caps at 15, and `clear()` empties it.
- `QuickSwitcherSheet` shows `Recently opened` items when query is empty, filters local projects, tasks, and notes immediately as the user types, and invokes the target navigation callback on tap.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/home/quick_switcher_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `RecentItemsStore`, `quick_switcher_providers.dart`, and `QuickSwitcherSheet`**

Use local Drift streams (`projectsStreamProvider`, `recentNotesProvider`, and `AppDatabase` tasks query) so Quick Switcher works **100% offline with zero network latency**. Keep UI flat (`surfaceContainer` grouped list, `NotSearchBar` auto-focused, `NotBadge` type indicators, `>= 48dp` rows).

- [ ] **Step 4: Hook `recordRecentItem` into project board, task detail, and note editor opens; clear on sign-out**

- [ ] **Step 5: Run tests & analyzer**

Run: `flutter test test/features/home/quick_switcher_test.dart test/features/home/home_screen_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/features/home/ apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/tasks/ui/project_board_screen.dart apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/home/quick_switcher_test.dart
git commit -m "feat(mobile): add offline Quick Switcher and recently opened history"
```

---

### Task 5: Android Native Share-to-Not, Home Screen Widget & Quick Settings Tile

**Files:**

- Create: `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/QuickCaptureWidgetProvider.kt`
- Create: `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/QuickCaptureTileService.kt`
- Create: `apps/mobile/android/app/src/main/res/layout/widget_quick_capture.xml`
- Create: `apps/mobile/android/app/src/main/res/xml/quick_capture_widget_info.xml`
- Create: `apps/mobile/lib/core/platform/android_intent_bridge.dart`
- Modify: `apps/mobile/android/app/src/main/AndroidManifest.xml` (add `ACTION_SEND` `text/plain` intent filter, `QuickCaptureWidgetProvider` receiver, `QuickCaptureTileService` service)
- Modify: `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt` (capture `onCreate` and `onNewIntent` for `ACTION_SEND` and `ACTION_QUICK_CAPTURE`, expose via `id.my.muzone.not_mobile/intents` `MethodChannel`)
- Modify: `apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart` (accept optional `initialTitle`, `initialBody`, `initialIsNote`)
- Modify: `apps/mobile/lib/core/router/app_shell.dart` (listen to `AndroidIntentBridge` stream when authenticated and open `QuickCaptureSheet` prefilled)
- Test: `apps/mobile/test/core/platform/android_intent_bridge_test.dart`

**Interfaces:**

- Produces:
  - `class IncomingCaptureIntent { final String? title; final String? body; final bool preferNote; }`
  - `AndroidIntentBridge` provider exposing `Stream<IncomingCaptureIntent>` and `consumePendingIntent()`

- [ ] **Step 1: Write failing Dart tests in `apps/mobile/test/core/platform/android_intent_bridge_test.dart`**

Assert:

- Short single-line shared text (`"Buy groceries"`) maps to `IncomingCaptureIntent(title: 'Buy groceries', body: null, preferNote: false)`.
- Multi-line or long (`> 120` chars) shared text with subject maps to `IncomingCaptureIntent(title: subject, body: text, preferNote: true)`.
- `quick_capture` action maps to `IncomingCaptureIntent(title: null, body: null, preferNote: false)`.
- Unauthenticated pending intent stays buffered until `consumePendingIntent()` is called after sign-in (Review Focus #5).

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/core/platform/android_intent_bridge_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `AndroidIntentBridge`, `MainActivity.kt` intent channel, `QuickCaptureWidgetProvider.kt`, `QuickCaptureTileService.kt`, and XML resources**

Keep widget layout clean (`Slate blue` `#3A5A8C` pill/rounded tile with `ic_stat_not` and `"Quick capture"` label, `minWidth="110dp"`, `minHeight="40dp"`, `PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE`). In `QuickCaptureTileService`, `onClick` launches `MainActivity` with `ACTION_QUICK_CAPTURE` using `startActivityAndCollapse` (handling API 34 `PendingIntent` overload cleanly).

- [ ] **Step 4: Wire `QuickCaptureSheet` prefill props and `AppShell` listener**

- [ ] **Step 5: Run Dart tests and verify Android debug build compiles Kotlin & XML cleanly**

Run: `flutter test test/core/platform/android_intent_bridge_test.dart; flutter build apk --debug`
Expected: PASS and debug APK builds with 0 Kotlin/resource errors.

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/android/ apps/mobile/lib/core/platform/android_intent_bridge.dart apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart apps/mobile/lib/core/router/app_shell.dart apps/mobile/test/core/platform/android_intent_bridge_test.dart
git commit -m "feat(mobile): add Android share-to-Not, home screen widget, and Quick Settings tile"
```

---

## Milestone 2: Board Productivity

### Task 6: Multi-Select & Bulk Actions on Project Board

**Files:**

- Modify: `apps/mobile/lib/features/tasks/providers/board_ui_providers.dart` (add `BoardSelectionController` holding `Set<String> selectedTaskIds`)
- Modify: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart` (selection AppBar with count + select-all + cancel, bottom bulk action bar: Move to project, Status switcher, Delete with Undo; disabled when project is archived)
- Modify: `apps/mobile/lib/features/tasks/ui/task_card.dart` (add optional `isSelectionMode`, `isSelected`, checkbox indicator)
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `selectTasks`, `selectedCount`, `selectAll`, `bulkMove`, `bulkStatus`, `bulkDeleteConfirmTitle`, `bulkDeletedToast`)
- Test: `apps/mobile/test/features/tasks/board_multi_select_test.dart`

**Interfaces:**

- Produces: `boardSelectionProvider(projectId)` (`toggle(taskId)`, `selectAll(ids)`, `clear()`).

- [ ] **Step 1: Write failing widget tests in `apps/mobile/test/features/tasks/board_multi_select_test.dart`**

Assert:

- Entering selection mode allows toggling multiple `TaskCard`s, updates `"2 selected"` header, and shows Move / Status / Delete actions.
- Bulk status change moves all selected tasks to `Done` and clears selection.
- Bulk delete prompts confirmation, soft-deletes selected tasks, and clears selection.
- Archived project hides/disables selection mode (Review Focus #3).

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/board_multi_select_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement selection state, `TaskCard` selection visuals, and `ProjectBoardScreen` bulk action bar**

Reuse existing `tasksControllerProvider` methods (`updateTask`, `moveTask`, `deleteTask`) sequentially so every mutation writes to Drift + Outbox cleanly with full offline support and Undo toast for status/delete.

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/tasks/board_multi_select_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/features/tasks/board_multi_select_test.dart
git commit -m "feat(mobile): add multi-select and bulk actions on project board"
```

---

### Task 7: Collapsible `Done` Column & "Archive All Done"

**Files:**

- Modify: `apps/mobile/lib/features/tasks/providers/board_ui_providers.dart` (add `doneColumnCollapsedProvider(projectId)`)
- Modify: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `collapseDone`, `expandDone`, `archiveAllDone`, `archiveAllDoneConfirmTitle`, `archiveAllDoneConfirmBody`, `archivedDoneToast`)
- Test: `apps/mobile/test/features/tasks/board_done_column_test.dart`

**Interfaces:**

- Produces: `doneColumnCollapsedProvider(projectId)` (`bool`, default `false`, `toggle()`).

- [ ] **Step 1: Write failing widget tests in `apps/mobile/test/features/tasks/board_done_column_test.dart`**

Assert:

- When on the `Done` tab with completed tasks, header bar shows collapse/expand toggle and `"Archive all done"` button.
- Tapping collapse hides the `Done` task cards behind a compact summary row (`"N completed tasks hidden · Show"`).
- Tapping `"Archive all done"` opens confirmation dialog, soft-deletes all top-level `Done` tasks in that project, and shows confirmation toast (items restorable in Trash).
- Archived project hides `"Archive all done"` (Review Focus #3).

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/board_done_column_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement collapsible `Done` header and batch soft-delete in `ProjectBoardScreen`**

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/tasks/board_done_column_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/ apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/features/tasks/board_done_column_test.dart
git commit -m "feat(mobile): add collapsible Done column and archive all done action"
```

---

### Task 8: "Save and Add Another" Fast Creation Flow

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `saveAndAddAnother`, `subtaskAddedToast`)
- Modify: `apps/mobile/lib/features/tasks/ui/add_task_sheet.dart` (add secondary `"Save and add another"` button that saves the task, clears title/description/subtasks while keeping selected project & status, re-focuses title field, and keeps sheet open)
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart` (submit subtask via keyboard `Done` / `+` button keeps focus on subtask input for rapid sequential entry)
- Test: `apps/mobile/test/features/tasks/save_and_add_another_test.dart`

- [ ] **Step 1: Write failing widget tests in `apps/mobile/test/features/tasks/save_and_add_another_test.dart`**

Assert:

- Tapping `"Save and add another"` in `AddTaskSheet` creates the task, clears the title field, preserves the selected status/project, and keeps the sheet open.
- Submitting a subtask in `TaskDetailSheet` clears the subtask input and retains focus for immediate next subtask entry.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/tasks/save_and_add_another_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `"Save and add another"` in `AddTaskSheet` and focus-retaining subtask add in `TaskDetailSheet`**

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/tasks/save_and_add_another_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/tasks/ui/add_task_sheet.dart apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/test/features/tasks/save_and_add_another_test.dart
git commit -m "feat(mobile): add Save and add another flow for tasks and subtasks"
```

---

## Milestone 3: Notes Power Features & Images

### Task 9: `[[wiki link]]` Autocomplete in Note Editor

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/wiki_link_autocomplete.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Test: `apps/mobile/test/features/notes/wiki_link_autocomplete_test.dart`

**Interfaces:**

- Produces:
  - `class WikiLinkTrigger { final int startOffset; final int cursorOffset; final String query; }`
  - `WikiLinkTrigger? detectWikiLinkTrigger(TextEditingValue value)`
  - `TextEditingValue applyWikiLinkCompletion(TextEditingValue value, WikiLinkTrigger trigger, String noteTitle)`

- [ ] **Step 1: Write failing tests in `apps/mobile/test/features/notes/wiki_link_autocomplete_test.dart`**

Assert:

- `detectWikiLinkTrigger` detects `See [[api` at cursor end -> `query == 'api'`, `startOffset == 4`.
- Returns `null` when `[[api]]` is already closed or when a newline sits between `[[` and cursor.
- `applyWikiLinkCompletion` replaces `[[api` with `[[API Spec]]` and positions cursor right after `]]`.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/notes/wiki_link_autocomplete_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `wiki_link_autocomplete.dart` and wire overlay into `NoteEditorScreen`**

In Live Edit and Raw Source modes, when `detectWikiLinkTrigger` matches, show a compact card right above `MarkdownToolbar` listing up to 5 matching active notes (excluding current note, prioritizing same-project notes). Tapping a suggestion calls `applyWikiLinkCompletion` on the shared `LiveMarkdownEditingController`.

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/notes/wiki_link_autocomplete_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/wiki_link_autocomplete.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/notes/wiki_link_autocomplete_test.dart
git commit -m "feat(mobile): add [[wiki link]] autocomplete in note editor"
```

---

### Task 10: Headings Outline in Read Mode

**Files:**

- Create: `apps/mobile/lib/features/notes/data/markdown_outline_parser.dart`
- Create: `apps/mobile/lib/features/notes/ui/note_outline_sheet.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `noteOutlineTitle`, `noteOutlineEmpty`)
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart` (show `LucideIcons.listTree` outline button in Read mode when headings exist; tapping a heading scrolls Read view proportionally / to matching section)
- Test: `apps/mobile/test/features/notes/markdown_outline_parser_test.dart`

**Interfaces:**

- Produces:
  - `class MarkdownHeading { final int level; final String text; final int lineIndex; final double relativeOffset; }`
  - `List<MarkdownHeading> parseMarkdownHeadings(String markdown)`

- [ ] **Step 1: Write failing tests in `apps/mobile/test/features/notes/markdown_outline_parser_test.dart`**

Assert:

- Extracts `# Title`, `## Section`, `### Sub` with levels `1`, `2`, `3`.
- Skips `# comment` lines inside fenced ` ``` ` code blocks (including `mermaid` blocks).
- Computes monotonic `relativeOffset` in `[0.0, 1.0]` based on line position.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/notes/markdown_outline_parser_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `parseMarkdownHeadings`, `NoteOutlineSheet`, and Read-mode jump scroll in `NoteEditorScreen`**

Attach a `ScrollController` to the Read-mode `SingleChildScrollView`; selecting a heading animates (or jumps under reduce-motion) to `heading.relativeOffset * maxScrollExtent`.

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/notes/markdown_outline_parser_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/data/markdown_outline_parser.dart apps/mobile/lib/features/notes/ui/note_outline_sheet.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/notes/markdown_outline_parser_test.dart
git commit -m "feat(mobile): add Read-mode headings outline sheet for notes"
```

---

### Task 11: Note Templates (Lecture Notes, Technical Decision, Meeting Notes)

**Files:**

- Create: `apps/mobile/lib/features/notes/data/note_templates.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `noteTemplateLabel`, `noteTemplateBlank`, `noteTemplateLecture`, `noteTemplateDecision`, `noteTemplateMeeting`)
- Modify: `apps/mobile/lib/features/notes/ui/create_note_sheet.dart` (template selector chips; pass selected `bodyMarkdown` to `createNote`)
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart` (optional compact template starter chips when body is completely empty in Edit mode)
- Test: `apps/mobile/test/features/notes/note_templates_test.dart`

**Interfaces:**

- Produces:
  - `enum NoteTemplateKind { blank, lecture, technicalDecision, meeting }`
  - `String buildNoteTemplateMarkdown(NoteTemplateKind kind)`

- [ ] **Step 1: Write failing tests in `apps/mobile/test/features/notes/note_templates_test.dart`**

Assert:

- `blank` returns `''`.
- `lecture`, `technicalDecision`, and `meeting` each return non-empty structured Markdown with `##` headings, zero emojis, zero em dashes, and valid GFM checklists.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/notes/note_templates_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `note_templates.dart` and wire template picker into `CreateNoteSheet` and empty `NoteEditorScreen`**

- [ ] **Step 4: Run tests & analyzer**

Run: `flutter test test/features/notes/note_templates_test.dart test/core/strings/app_strings_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/data/note_templates.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/notes/ui/create_note_sheet.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/notes/note_templates_test.dart
git commit -m "feat(mobile): add Lecture, Technical Decision, and Meeting note templates"
```

---

### Task 12: Images in Notes (API R2 Upload + Mobile Picker & Authenticated Renderer)

> **User confirmation required before execution:** Installing `image_picker` in `apps/mobile` (`flutter pub add image_picker`) and creating/binding a Cloudflare R2 bucket (`not-attachments`) in `apps/api/wrangler.jsonc`.

**Files:**

- Create: `apps/api/src/modules/attachments/model.ts`
- Create: `apps/api/src/modules/attachments/service.ts`
- Create: `apps/api/src/modules/attachments/index.ts`
- Create: `apps/api/src/utils/storage.ts` (runtime-agnostic `AttachmentStorage` interface: Cloudflare `R2Bucket` on Workers, in-memory/temp-dir adapter on Bun dev/test)
- Create: `apps/api/tests/modules/attachments.test.ts`
- Modify: `apps/api/src/app.ts` & `apps/api/src/worker.ts` (pass optional `AttachmentStorage` into `createApp`, mount `attachmentsModule`)
- Modify: `apps/api/wrangler.jsonc` (add `r2_buckets` binding `ATTACHMENTS`)
- Regenerate: `packages/api-spec/openapi.json` & `packages/api-client-dart/` via `mise run gen`
- Create: `apps/mobile/lib/features/notes/data/note_attachments_repository.dart`
- Modify: `apps/mobile/pubspec.yaml` (via `flutter pub add image_picker`)
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `insertImage`, `uploadingImage`, `imageUploadFailed`, `imageTooLarge`)
- Modify: `apps/mobile/lib/features/notes/ui/markdown_toolbar.dart` (add `LucideIcons.imagePlus` button)
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart` (pick image, validate `<= 5 MB`, upload via `NoteAttachmentsRepository`, insert `![image](attachment_url)`)
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart` (add authenticated `imageBuilder` fetching `/attachments/:id` with `Bearer` token via Dio and rendering with bounded height + error fallback)
- Test: `apps/mobile/test/features/notes/note_attachments_test.dart`

**Interfaces:**

- API Endpoints:
  - `POST /notes/:noteId/images` (authenticated, `notes:write`, membership check -> `404` for foreign note; accepts raw binary or `multipart/form-data` image, validates magic bytes for PNG/JPEG/WebP, max `5_242_880` bytes -> `201 { id, url, content_type, size_bytes }`)
  - `GET /attachments/:projectId/:attachmentId` (authenticated, `notes:read`, `assertProjectMember` -> `404` for non-members; streams bytes with `Content-Type`, `X-Content-Type-Options: nosniff`, `Cache-Control: private, max-age=3600`)
- Mobile:
  - `Future<UploadedNoteImage> uploadNoteImage({required String noteId, required Uint8List bytes, required String filename, required String contentType})`

- [ ] **Step 1: Write failing API tests in `apps/api/tests/modules/attachments.test.ts`**

Assert:

- Valid PNG upload to member note returns `201` with `url`, and `GET` returns exact bytes with `nosniff`.
- Spoofed `image/png` with `<html>` bytes returns `400` (Review Focus #4).
- Payload > 5 MB returns `413` (Review Focus #4).
- Non-member user gets `404` on both `POST /notes/:noteId/images` and `GET /attachments/:projectId/:attachmentId` (Review Focus #4).

- [ ] **Step 2: Run API test to verify failure**

Run: `bun test apps/api/tests/modules/attachments.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `apps/api/src/utils/storage.ts`, `modules/attachments/{model,service,index}.ts`, and wire into `app.ts` / `worker.ts` / `wrangler.jsonc`**

- [ ] **Step 4: Run API tests, regenerate OpenAPI + Dart client, and run full repo checks**

Run: `mise run gen; mise run check; mise run api:test`
Expected: PASS, 0 drift.

- [ ] **Step 5: Install `image_picker` (after user confirmation), implement `NoteAttachmentsRepository`, toolbar button, editor upload, and authenticated `NotMarkdownView` `imageBuilder`**

- [ ] **Step 6: Write & run mobile unit/widget tests in `apps/mobile/test/features/notes/note_attachments_test.dart`**

Assert:

- Oversized file (> 5 MB) fails fast with `AppStrings.imageTooLarge` without calling network.
- Successful upload inserts `![filename](url)` at cursor in `NoteEditorScreen`.
- `NotMarkdownView` renders error placeholder cleanly when image fetch fails.

- [ ] **Step 7: Commit**

```bash
git add apps/api/ packages/api-spec/ packages/api-client-dart/ apps/mobile/
git commit -m "feat: add authenticated note image uploads via R2 and mobile image picker"
```

---

## Final Verification Gate & Backlog Sync

- [ ] Update [TASK.md](../../TASK.md) to tick all completed Phase 4C items (and completed Production Ops items from earlier) with completion dates.
- [ ] Run full gates:
  - `mise run check`
  - `mise run lint`
  - `mise run api:test`
  - `Set-Location apps/mobile; dart format --set-exit-if-changed .; flutter analyze; flutter test`
- [ ] Verify Light & Dark modes at `360x800` (`1.3x` text scale) on affected screens, then open PR to `main` (CI `check` required).
