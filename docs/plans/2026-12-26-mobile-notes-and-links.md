# Mobile Notes and Links (Phase 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver Phase 2 Notes and Links on Android: global Notes list (`/notes`), per-project Notes tab, `DiagramView` with Mermaid acceptance tests, CommonMark + GFM + `mermaid` + `[[wiki links]]` Markdown renderer, Read/Edit/Source note editor with toolbar, diagram templates, debounced autosave, copy/export `.md`, and bidirectional task-note linking with one-tap `Create note` from tasks.

**Architecture:** Build on the existing offline-first `NotesRepository` and Drift tables (`local_notes`, `local_task_note_links`, `outbox_operations`). Add reactive single-note and reverse-link streams, wrap `mermaid_flutter: 0.8.0` in `DiagramView` (with `MaterialMermaidTheme.fromTheme` and code-block fallback), pair it with `flutter_markdown_plus` (no raw HTML) in `NotMarkdownView`, and host `NoteEditorScreen` on a root-level `/notes/:noteId` route so the editor and `MarkdownToolbar` get full height above the soft keyboard without `NotFloatingNav` overlap.

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 (`@riverpod` codegen), Drift (SQLite), `go_router`, `flutter_markdown_plus: ^1.1.0`, `markdown: ^7.4.0`, `mermaid_flutter: 0.8.0`, `path_provider: ^2.1.7`, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R4, R5, R6, sections 5, 6, 9), [DESIGN.md](../../DESIGN.md) (sections 2.5, 3, 4, 5, 6, 8), [TASK.md](../../TASK.md) (Phase 2).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` and `NotTheme` exclusively; no raw hex colors (`Color(0x...)`) or ad-hoc text styles.
- Keep `mermaid_flutter` pinned at exact version `0.8.0`; all Mermaid rendering goes through `DiagramView` with a code-block fallback on error.
- Markdown subset is CommonMark + GFM (tables, task lists, strikethrough) + fenced `mermaid` blocks + `[[wiki links]]`. Raw HTML is never rendered or executed.
- Switching between Read, Edit, and Source modes never mutates `body_markdown`.
- All user-facing strings live in `AppStrings` and `AppStrings.allValues` (en-US, no ampersands, no em dashes, no emojis as UI icons).
- Minimum touch target `48dp` (`NotSizes.minTouchTarget`), TalkBack `Semantics` on all icon-only controls, reduce-motion respected, Light and Dark modes verified at `360x800` with `1.3x` font scale.
- Header rows across top-level tabs (`Projects`, `Active`, `Notes`) use `ConstrainedBox(minHeight: NotSizes.minTouchTarget)` for identical vertical alignment.
- Zero code comments, zero AI attribution, do not commit `*.g.dart` or `*.freezed.dart` (regenerate locally with `mise run mobile:gen`).

## Review Focus

1. **Zero content mutation across Read/Edit/Source and autosave flush:** Switching modes repeatedly or popping `NoteEditorScreen` before the `400ms` debounce fires must preserve the exact raw Markdown string (including leading/trailing whitespace, tables, and Mermaid blocks) and flush pending edits to `NotesRepository.updateNote`. (Pinned in Task 5.)
2. **Untrusted Markdown and raw HTML safety:** Notes written by humans or AI agents containing `<script>`, `<img onerror=...>`, `javascript:` links, or malformed Mermaid syntax must never execute HTML/links or crash the renderer; invalid Mermaid falls back to the raw code block + error badge. (Pinned in Tasks 2 and 3.)
3. **Same-project link integrity and archived read-only enforcement:** Linking a task and note only offers items in the same project, moving a note warns that linked tasks will be cleared and offers Undo, and archived projects disable Edit/toolbar/link/unlink/create-note mutations cleanly. (Pinned in Tasks 5 and 7.)
4. **Offline note detail resilience:** Opening a note whose full `bodyMarkdown` is not yet cached locally when offline must fall back to `local.bodyPreview` (read-safe without crashing) and never overwrite locally edited `pending` markdown with stale remote content. (Pinned in Task 1 and Task 5.)
5. **Narrow viewport (`360x800`) + `1.3x` font scale + keyboard layout:** `NotesScreen`, `NoteEditorScreen` (all 3 modes + `MarkdownToolbar`), `CreateNoteSheet`, and `TaskDetailSheet` linked notes must render in Light and Dark modes with zero `RenderFlex` overflow and no overlap with `NotFloatingNav`. (Pinned in Tasks 5, 6, and 7.)

---

### Task 1: Reactive note detail, reverse-link streams, `keepAlive` `NotesController`, and `AppStrings`

**Files:**

- Modify: `apps/mobile/lib/core/database/app_database.dart`
- Modify: `apps/mobile/lib/features/notes/data/notes_repository.dart`
- Modify: `apps/mobile/lib/features/notes/providers/notes_providers.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Test: `apps/mobile/test/core/database/app_database_test.dart`
- Test: `apps/mobile/test/core/strings/app_strings_test.dart`

**Interfaces:**

- Consumes: `AppDatabase.localNotes`, `AppDatabase.localTaskNoteLinks`, `notesRepositoryProvider`
- Produces:
  - `Stream<LocalNote?> AppDatabase.watchNoteById(String id)`
  - `Stream<List<LocalTaskNoteLink>> AppDatabase.watchLinksForNote(String noteId)`
  - `Stream<Map<String, int>> AppDatabase.watchAllNoteLinkCounts()`
  - `Stream<NoteDetail?> NotesRepository.watchNoteDetail(String noteId)`
  - `Stream<List<TaskNoteLink>> NotesRepository.watchNoteLinks(String noteId)`
  - `Stream<Map<String, int>> NotesRepository.watchAllNoteLinkCounts()`
  - `@riverpod Stream<NoteDetail?> noteDetail(Ref ref, String noteId)`
  - `@riverpod Stream<List<TaskNoteLink>> noteLinks(Ref ref, String noteId)`
  - `@riverpod Stream<Map<String, int>> allNoteLinkCounts(Ref ref)`
  - `@Riverpod(keepAlive: true) class NotesController` adding `fetchNoteDetail(String noteId)`, `linkTaskAndNote({required String taskId, required String noteId})`, `unlinkTaskAndNote(String linkId)`

- [ ] **Step 1: Write the failing database tests**

In `apps/mobile/test/core/database/app_database_test.dart`, add test `'watchNoteById, watchLinksForNote, and watchAllNoteLinkCounts reflect active notes and links'`:

- Insert 2 projects (`p1`, `p2`), 2 tasks (`t1`, `t2`), 2 notes (`n1` with `bodyMarkdown`, `n2`), 2 active links (`l1` for `t1-n1`, `l2` for `t2-n2`), and 1 soft-deleted link (`l3` for `t1-n1`).
- Assert `watchNoteById('n1').first` emits `n1` with `bodyMarkdown`.
- Assert `watchLinksForNote('n1').first` emits only `[l1]`.
- Assert `watchAllNoteLinkCounts().first` equals `{'n1': 1, 'n2': 1}`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart; Pop-Location`
Expected: FAIL (`watchNoteById`, `watchLinksForNote`, `watchAllNoteLinkCounts` not defined).

- [ ] **Step 3: Implement database queries, repository/provider wrappers, and `AppStrings`**

- In `app_database.dart`:
  - Add `watchNoteById(String id)` filtering `table.id.equals(id) & table.deletedAt.isNull()`.
  - Add `watchLinksForNote(String noteId)` filtering `table.noteId.equals(noteId) & table.deletedAt.isNull()`.
  - Add `watchAllNoteLinkCounts()` joining `localTaskNoteLinks` with `localTasks` and `localNotes` where `localTasks.deletedAt.isNull() & localNotes.deletedAt.isNull() & localTaskNoteLinks.deletedAt.isNull()`, folding counts by `link.noteId`.
- In `notes_repository.dart`:
  - Add `watchNoteDetail(String noteId)` mapping `LocalNote?` to `NoteDetail?` using `row.bodyMarkdown ?? row.bodyPreview`.
  - Add `watchNoteLinks(String noteId)` and `watchAllNoteLinkCounts()`.
- In `notes_providers.dart`:
  - Change `@riverpod class NotesController` to `@Riverpod(keepAlive: true) class NotesController`.
  - Add `fetchNoteDetail`, `linkTaskAndNote`, and `unlinkTaskAndNote` methods to `NotesController`.
  - Add `@riverpod` providers `noteDetail`, `noteLinks`, and `allNoteLinkCounts`.
- In `app_strings.dart`:
  - Add all Phase 2 strings (and add every one to `allValues`): `createNote`, `newNote`, `untitledNote`, `noteCreated`, `noteMoved`, `noteDeleted`, `noteActionsLabel`, `moveNoteClearsLinksWarning`, `deleteNoteConfirmTitle`, `deleteNoteConfirmBody`, `copyMarkdown`, `markdownCopied`, `exportMarkdown`, `markdownExported`, `filterWithDiagrams`, `noMatchingNotesTitle`, `noMatchingNotesBody`, `errorLoadNotes`, `diagramRenderError`, `diagramShowCode`, `diagramBadgeLabel`, `diagramTemplateFlowchart`, `diagramTemplateEr`, `diagramTemplateClass`, `diagramTemplateSequence`, `insertDiagram`, `linkedTasksLabel`, `linkTask`, `linkNote`, `unlink`, `createLinkedNote`, `noLinkedTasks`, `noLinkedNotes`, `selectTaskToLink`, `selectNoteToLink`, `tabBoard`, `tabNotes`, `openNoteLabel`, `noteNotFound`, `wikiLinkNotFound`, `quickCaptureTypeTask`, `quickCaptureTypeNote`, `toolbarHeading`, `toolbarBold`, `toolbarItalic`, `toolbarStrike`, `toolbarBulletList`, `toolbarChecklist`, `toolbarLink`, `toolbarCode`, `toolbarQuote`, `toolbarTable`, `toolbarWikiLink`.
- Run `mise run mobile:gen`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/core/database/app_database_test.dart test/core/strings/app_strings_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/database/app_database.dart apps/mobile/lib/features/notes/data/notes_repository.dart apps/mobile/lib/features/notes/providers/notes_providers.dart apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/core/database/app_database_test.dart
git commit -m "feat(mobile): add note detail, reverse-link streams, and Phase 2 strings"
```

---

### Task 2: `DiagramView` widget and Mermaid 8-diagram acceptance test

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/diagram_view.dart`
- Test: `apps/mobile/test/features/notes/diagram_view_test.dart`

**Interfaces:**

- Consumes: `mermaid_flutter` (`MermaidView`, `MaterialMermaidTheme.fromTheme`), `NotTheme`, `NotBadge`, `AppStrings`
- Produces: `class DiagramView extends StatelessWidget` (`required String source`, `double height = 280`, `bool showControls = true`, `bool allowFullscreen = true`)

- [ ] **Step 1: Write the failing Mermaid acceptance and fallback tests**

Create `apps/mobile/test/features/notes/diagram_view_test.dart`:

- `renders 8 real diagrams across flowchart, ER, class, and sequence types in Light and Dark modes`:
  - 2 flowcharts (course registration flow, API request pipeline)
  - 2 ER diagrams (projects/tasks/notes schema, university enrollment schema)
  - 2 class diagrams (repository/service layers, state hierarchy)
  - 2 sequence diagrams (OAuth login flow, offline sync push/pull)
  - For each diagram in both `NotTheme.light()` and `NotTheme.dark()`: pump `DiagramView(source: diagram)`, assert `find.byType(MermaidView)` finds 1 widget, `find.text(AppStrings.diagramRenderError)` finds nothing, and `tester.takeException()` is null.
- `falls back to monospace code block with error badge when Mermaid syntax is invalid`:
  - Pump `DiagramView(source: 'graph TD\n  A -->')` (or invalid directive `notadiagram\n  broken`).
  - Assert `find.text(AppStrings.diagramRenderError)` finds 1 widget and the raw source text is visible inside a `SelectableText`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/diagram_view_test.dart; Pop-Location`
Expected: FAIL (`diagram_view.dart` does not exist).

- [ ] **Step 3: Implement `DiagramView` in `apps/mobile/lib/features/notes/ui/diagram_view.dart`**

- Wrap `MermaidView` inside a bounded `SizedBox(height: height)` with rounded `DecoratedBox` (`color: scheme.surfaceContainerLow`, `border: Border.all(color: scheme.outlineVariant, width: NotBorder.width)`, `borderRadius: BorderRadius.circular(NotRadius.xl2)`), `ClipRRect`.
- Pass `theme: MaterialMermaidTheme.fromTheme(Theme.of(context))`, `backgroundColor: scheme.surfaceContainerLow`, `keepLastGoodSceneOnError: false`, `showControls: showControls`, `allowFullscreen: allowFullscreen`.
- Implement `errorBuilder: (context, error)` returning a padded `SingleChildScrollView` containing `NotBadge(icon: LucideIcons.triangleAlert, label: AppStrings.diagramRenderError, variant: NotBadgeVariant.destructive)`, concise error summary (`error.toString()`), and a `SelectableText(source)` in monospace (`fontFamily: 'monospace'`) on `scheme.surfaceContainerHighest`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/diagram_view_test.dart; Pop-Location`
Expected: PASS (if any of the 8 real diagrams exposes a parser limitation in `mermaid_flutter 0.8.0`, record the finding immediately and verify whether syntax adjustment or WebView contingency is needed).

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/diagram_view.dart apps/mobile/test/features/notes/diagram_view_test.dart
git commit -m "feat(mobile): add DiagramView wrapper and Mermaid acceptance tests"
```

---

### Task 3: `NotMarkdownView` (CommonMark + GFM + `mermaid` builder + `[[wiki links]]` + zero raw HTML)

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/not_markdown_view_test.dart`

**Interfaces:**

- Consumes: `flutter_markdown_plus`, `markdown`, `DiagramView`, `NotTheme`, `NotTokens`
- Produces: `class NotMarkdownView extends StatelessWidget` (`required String markdown`, `ValueChanged<String>? onWikiLinkTap`, `ValueChanged<String>? onExternalLinkTap`)

- [ ] **Step 1: Write the failing Markdown renderer tests**

Create `apps/mobile/test/features/notes/not_markdown_view_test.dart`:

- `renders GFM headings, strikethrough, task list checkboxes, and tables`
- `renders fenced mermaid blocks via DiagramView and unknown fenced languages as code blocks`
- `renders [[wiki links]] as tappable chips and invokes onWikiLinkTap with target title`
- `does not execute or render raw HTML tags as markup` (verifies `<script>alert(1)</script>` and `<img src=x onerror=alert(1)>` render safely without throwing or creating image widgets)

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/not_markdown_view_test.dart; Pop-Location`
Expected: FAIL (`not_markdown_view.dart` does not exist).

- [ ] **Step 3: Implement `NotMarkdownView` in `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`**

- Build a custom `md.ExtensionSet` derived from GFM syntaxes **excluding** `md.HtmlBlockSyntax` and `md.InlineHtmlSyntax`, and **adding** `_WikiLinkSyntax()` (`RegExp(r'\[\[([^\[\]]+)\]\]')` emitting `md.Element.text('wikilink', target.trim())`).
- Build `MarkdownStyleSheet.fromTheme(Theme.of(context))` styled strictly from `context.colorScheme`, `context.textTheme`, `NotRadius`, and monospace `fontFamily: 'monospace'` for `code` and `codeblockDecoration`.
- Register `builders`:
  - `'code'`: custom `_MermaidCodeBlockBuilder` (`MarkdownElementBuilder`). When `element.attributes['class'] == 'language-mermaid'`, returns `Padding(padding: EdgeInsets.symmetric(vertical: NotSpacing.sm), child: DiagramView(source: element.textContent))`. Otherwise returns `null` so `flutter_markdown_plus` renders standard monospace inline/block code.
  - `'wikilink'`: custom `_WikiLinkBuilder` rendering a subtle tappable inline pill (`primarySoft` / `primarySoftForeground`, `NotRadius.sm`) calling `onWikiLinkTap?.call(target)`.
- On `onTapLink`, parse `Uri.tryParse(href)` and only forward `http` / `https` schemes to `onExternalLinkTap`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/not_markdown_view_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/not_markdown_view.dart apps/mobile/test/features/notes/not_markdown_view_test.dart
git commit -m "feat(mobile): build NotMarkdownView with mermaid blocks and wiki links"
```

---

### Task 4: `MarkdownTextFormatter` and `MarkdownToolbar` with diagram templates

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/markdown_text_formatter.dart`
- Create: `apps/mobile/lib/features/notes/ui/markdown_toolbar.dart`
- Test: `apps/mobile/test/features/notes/markdown_text_formatter_test.dart`

**Interfaces:**

- Consumes: `TextEditingController`, `NotButton`, `NotTokens`, `AppStrings`
- Produces:
  - `enum DiagramTemplateType { flowchart, er, classDiagram, sequence }`
  - `abstract final class MarkdownTextFormatter` (`toggleInlineWrap`, `toggleLinePrefix`, `insertCodeBlock`, `insertLink`, `insertTable`, `insertWikiLink`, `insertDiagramTemplate`)
  - `class MarkdownToolbar extends StatelessWidget` (`required TextEditingController controller`, `VoidCallback? onChanged`, `VoidCallback? onPickWikiLink`)

- [ ] **Step 1: Write the failing formatter unit tests**

Create `apps/mobile/test/features/notes/markdown_text_formatter_test.dart`:

- `toggleInlineWrap wraps selected text and places cursor inside markers when collapsed` (tests `**`, `*`, `~~`, `` ` ``)
- `toggleLinePrefix prefixes current line and removes prefix when already present` (tests `## `, `- `, `- [ ] `, `> `)
- `insertCodeBlock, insertLink, insertTable, and insertWikiLink produce valid GFM syntax`
- `insertDiagramTemplate inserts valid fenced mermaid skeletons for flowchart, er, class, and sequence`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_text_formatter_test.dart; Pop-Location`
Expected: FAIL (`markdown_text_formatter.dart` does not exist).

- [ ] **Step 3: Implement `MarkdownTextFormatter` and `MarkdownToolbar`**

- Implement pure `TextEditingValue` transforms in `markdown_text_formatter.dart` handling invalid selection (`selection.start < 0` appends at end of text).
- Implement `MarkdownToolbar` as a `48dp`-high horizontal `SingleChildScrollView` row styled with `surfaceContainerLow` + top `outlineVariant` border, containing `NotButton(variant: NotButtonVariant.icon)` controls for Heading, Bold, Italic, Strikethrough, Bullet list, Checklist, Link, Code block, Quote, Table, Wiki link (`[[`), and Insert Diagram (opens a `showNotBottomSheet` picker with Flowchart, ER, Class, and Sequence templates). Every button has an explicit `AppStrings.toolbar*` semantic label.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_text_formatter_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/markdown_text_formatter.dart apps/mobile/lib/features/notes/ui/markdown_toolbar.dart apps/mobile/test/features/notes/markdown_text_formatter_test.dart
git commit -m "feat(mobile): add MarkdownTextFormatter and MarkdownToolbar with diagram templates"
```

---

### Task 5: `NoteActionsSheet` and `NoteEditorScreen` (Read/Edit/Source, autosave, backlinks, copy/export `.md`)

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/note_actions_sheet.dart`
- Create: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Test: `apps/mobile/test/features/notes/note_editor_screen_test.dart`

**Interfaces:**

- Consumes: `noteDetailProvider`, `noteLinksProvider`, `projectTasksProvider`, `projectNotesProvider`, `projectsStreamProvider`, `notesControllerProvider`, `NotMarkdownView`, `MarkdownToolbar`, `NotSegmentedControl`, `showTaskDetailSheet`, `AppRoutes.noteDetail`
- Produces:
  - `Future<void> showNoteActionsSheet(BuildContext context, {required NoteSummary note, String? fullMarkdown, bool isReadOnly = false, VoidCallback? onDeleted})`
  - `class NoteEditorScreen extends ConsumerStatefulWidget` (`required String noteId`, `NoteEditorMode initialMode = NoteEditorMode.read`, `Future<String> Function(String filename, String content)? exportMarkdownFile`)

- [ ] **Step 1: Write the failing `NoteEditorScreen` widget tests**

Create `apps/mobile/test/features/notes/note_editor_screen_test.dart`:

- `switching between Read, Edit, and Source preserves exact body_markdown without mutation`
- `debounced autosave persists title and body edits and flushes pending changes on dispose`
- `Edit mode toolbar formats text and inserts Mermaid diagram template`
- `displays linked tasks backlinks, links a task in same project, and unlinks a task`
- `disables editing, toolbar, and link mutations when project is archived`
- `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/note_editor_screen_test.dart; Pop-Location`
Expected: FAIL (`note_editor_screen.dart` does not exist).

- [ ] **Step 3: Implement `NoteActionsSheet` and `NoteEditorScreen`**

- `note_actions_sheet.dart`:
  - Uses `showNotBottomSheet` (`useRootNavigator: true`).
  - Actions: `Pin`/`Unpin` (hidden when archived), `Move to project` (picker showing active non-current projects + `AppStrings.moveNoteClearsLinksWarning` + Undo toast capturing `ScaffoldMessengerState`), `Copy as Markdown` (`Clipboard.setData` + SnackBar), `Export .md` (writes sanitized `<title>.md` using `path_provider` `getApplicationDocumentsDirectory()` or injected `exportMarkdownFile` callback + SnackBar), and confirmed `Delete` (`showDialog(useRootNavigator: true)`).
- `note_editor_screen.dart`:
  - Calls `notesControllerProvider.notifier.fetchNoteDetail(widget.noteId)` in `initState()` so notes cached only as previews pull full `body_markdown` when online (gracefully falling back to local preview when offline).
  - Watches `noteDetailProvider(widget.noteId)`, `noteLinksProvider(widget.noteId)`, `projectsStreamProvider(includeArchived: true)`, and `projectTasksProvider(note.projectId)`.
  - AppBar: back button, `Saving...`/`Saved` subtle status label, and `⋮` `NotButton(variant: NotButtonVariant.icon)` opening `showNoteActionsSheet`.
  - Mode bar: `NotSegmentedControl<NoteEditorMode>` (`Read` / `Edit` / `Source`) directly below AppBar.
  - Shared `TextEditingController _titleController` and `_bodyController`: switching modes never modifies `_bodyController.text`.
  - Debounced `400ms` `Timer` on edits calling `NotesController.updateNote`; `_flushPendingSave()` called synchronously on `dispose()` (and `PopScope` / mode switch) when dirty.
  - **Read mode:** `SingleChildScrollView` with note title (`headlineMedium`), optional agent/pinned chips, `NotMarkdownView` (with `onWikiLinkTap` resolving matching note title in same project via `projectNotesProvider` and navigating to `AppRoutes.noteDetail(match.id)` or showing `AppStrings.wikiLinkNotFound`), and a `Linked tasks` section listing linked tasks (tap opens `showTaskDetailSheet`, unlink button, `+ Link task` bottom sheet listing unlinked tasks in the same project).
  - **Edit mode:** editable title `NotInput` + expanding multiline `TextField` + pinned `MarkdownToolbar` (hidden when `isReadOnly`).
  - **Source mode:** editable title `NotInput` + expanding multiline `TextField` with `fontFamily: 'monospace'` (read-only when archived).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/note_editor_screen_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/note_actions_sheet.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/notes/note_editor_screen_test.dart
git commit -m "feat(mobile): build NoteEditorScreen with Read/Edit/Source, autosave, and backlinks"
```

---

### Task 6: `NoteCard`, `CreateNoteSheet`, global `NotesScreen`, and `QuickCaptureSheet` Note mode

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/note_card.dart`
- Create: `apps/mobile/lib/features/notes/ui/create_note_sheet.dart`
- Create: `apps/mobile/lib/features/notes/ui/notes_screen.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart`
- Test: `apps/mobile/test/features/notes/notes_screen_test.dart`
- Test: `apps/mobile/test/features/tasks/quick_capture_sheet_test.dart`

**Interfaces:**

- Consumes: `recentNotesProvider`, `allNoteLinkCountsProvider`, `projectsStreamProvider`, `notesControllerProvider`, `syncEngineProvider`, `showNoteActionsSheet`, `AppRoutes.noteDetail`
- Produces:
  - `class NoteCard extends StatelessWidget`
  - `Future<NoteDetail?> showCreateNoteSheet(BuildContext context, {String? initialProjectId})`
  - `class NotesScreen extends ConsumerStatefulWidget`
  - `QuickCaptureSheet` supporting `Task` and `Note` capture to `General` by default

- [ ] **Step 1: Write the failing `NotesScreen` and `QuickCaptureSheet` Note-mode tests**

- Create `apps/mobile/test/features/notes/notes_screen_test.dart`:
  - `renders loading, error with retry, and empty state with Create note CTA`
  - `displays NoteCard with preview, project badge, diagram badge, linked task count, and agent badge`
  - `filters notes by search query and All, Pinned, With diagrams, Agent chips and clears filters`
  - `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`
- Extend `apps/mobile/test/features/tasks/quick_capture_sheet_test.dart`:
  - `switches to Note mode and creates a note in General without requiring project selection`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/notes_screen_test.dart test/features/tasks/quick_capture_sheet_test.dart; Pop-Location`
Expected: FAIL (`notes_screen.dart` does not exist).

- [ ] **Step 3: Implement `NoteCard`, `CreateNoteSheet`, `NotesScreen`, and `QuickCaptureSheet` Note mode**

- `note_card.dart`: neutral `NotCard(size: NotCardSize.sm)` with title (`titleMedium`), 2-line muted `bodyPreview`, trailing `⋮` `NotButton(variant: NotButtonVariant.icon)` (`Semantics(container: true)`), and `Wrap` of chips: optional project badge, pinned badge (`LucideIcons.pin`), `Diagram` badge when `bodyPreview.contains('```mermaid')`, linked-tasks count badge, and `agent` badge when `createdBy == 'agent'`.
- `create_note_sheet.dart`: `showNotBottomSheet` with `Note title` `NotInput`, optional project selector defaulting to `initialProjectId` or `General` inbox (never blocks creation), creates note via `NotesController.createNote`, pops sheet, and navigates to `AppRoutes.noteDetail(created.id)`.
- `notes_screen.dart`: `48dp` header row (`NotBrandMark(size: 28, withBackground: true)` + `AppStrings.navNotes` + total count `NotBadge`), `NotSearchBar`, `NotFilterBar` (`All`, `Pinned`, `With diagrams`, `Agent`), pull-to-refresh, `NoteCard` list (`onTap` -> `GoRouter.maybeOf(context)?.push(AppRoutes.noteDetail(note.id))`, `onLongPress` -> `showNoteActionsSheet`).
- `quick_capture_sheet.dart`: add `NotSegmentedControl` (`Task` | `Note`, default `Task`) so users can capture either a task or a note to `General` in under 5 seconds (R6).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/notes_screen_test.dart test/features/tasks/quick_capture_sheet_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/note_card.dart apps/mobile/lib/features/notes/ui/create_note_sheet.dart apps/mobile/lib/features/notes/ui/notes_screen.dart apps/mobile/lib/features/tasks/ui/quick_capture_sheet.dart apps/mobile/test/features/notes/notes_screen_test.dart apps/mobile/test/features/tasks/quick_capture_sheet_test.dart
git commit -m "feat(mobile): add global NotesScreen, NoteCard, CreateNoteSheet, and QuickCapture Note mode"
```

---

### Task 7: Project `Notes` tab on `ProjectBoardScreen` and live Linked Notes in `TaskDetailSheet`

**Files:**

- Modify: `apps/mobile/lib/features/tasks/providers/board_ui_providers.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/project_board_screen.dart`
- Modify: `apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart`
- Test: `apps/mobile/test/features/tasks/project_board_screen_test.dart`
- Test: `apps/mobile/test/features/tasks/task_detail_sheet_test.dart`

**Interfaces:**

- Consumes: `projectNotesProvider`, `taskLinksProvider`, `allNoteLinkCountsProvider`, `notesControllerProvider`, `NoteCard`, `showNoteActionsSheet`, `showCreateNoteSheet`, `AppRoutes.noteDetail`
- Produces:
  - `enum ProjectSection { board, notes }`
  - `@Riverpod(keepAlive: true) class ActiveProjectSection` in `board_ui_providers.dart`
  - `ProjectBoardScreen` with `Board` / `Notes` switcher
  - `TaskDetailSheet` live linked-notes list with `Create note` (`createNoteFromTask`), `Link note`, tap-to-open, and unlink

- [ ] **Step 1: Write the failing board Notes tab and TaskDetailSheet linked-notes tests**

- In `apps/mobile/test/features/tasks/project_board_screen_test.dart`:
  - Add `'switches to Notes tab and renders project notes with search and empty state'`.
- In `apps/mobile/test/features/tasks/task_detail_sheet_test.dart`:
  - Update the linked-notes test to verify linked notes render from `taskLinksProvider` + `projectNotesProvider`, `Create note` calls `NotesController.createNoteFromTask`, `Link note` links an existing note in the same project, unlink calls `unlinkTaskAndNote`, and all mutations are disabled when `isReadOnly`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/project_board_screen_test.dart test/features/tasks/task_detail_sheet_test.dart; Pop-Location`
Expected: FAIL (`tabNotes` switcher and live linked-notes UI not implemented).

- [ ] **Step 3: Implement `ProjectSection` switcher and live Linked Notes**

- Add `ProjectSection` and `@Riverpod(keepAlive: true) class ActiveProjectSection` to `board_ui_providers.dart`, run `mise run mobile:gen`.
- In `project_board_screen.dart`:
  - Reset `activeProjectSectionProvider` to `ProjectSection.board` in `initState()`.
  - Add a compact `NotSegmentedControl<ProjectSection>` (`Board` | `Notes` with `LucideIcons.kanban` / `LucideIcons.notebookPen`) below the AppBar.
  - When `ProjectSection.notes` is selected, render `NotSearchBar` + `projectNotesProvider(widget.projectId)` list of `NoteCard`s + empty state with `Create note` CTA (hidden when archived).
- In `task_detail_sheet.dart`:
  - Replace `AppStrings.linkedNotesPlaceholder` with reactive `taskLinksProvider(widget.taskId)` joined with `projectNotesProvider(widget.projectId)`.
  - Render each linked note as a tappable `NotCard` / row (tap pops sheet and pushes `AppRoutes.noteDetail(note.id)`) with an unlink icon button when `!effectiveReadOnly`.
  - Render `Create note` button (prompts for title or uses task title default, calls `notesControllerProvider.notifier.createNoteFromTask`, pops sheet, pushes `AppRoutes.noteDetail(result.note.id)`) and `Link note` button (opens bottom sheet listing unlinked notes in the same project).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/tasks/project_board_screen_test.dart test/features/tasks/task_detail_sheet_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/tasks/providers/board_ui_providers.dart apps/mobile/lib/features/tasks/ui/project_board_screen.dart apps/mobile/lib/features/tasks/ui/task_detail_sheet.dart apps/mobile/test/features/tasks/project_board_screen_test.dart apps/mobile/test/features/tasks/task_detail_sheet_test.dart
git commit -m "feat(mobile): add project Notes tab and live task-note linking in TaskDetailSheet"
```

---

### Task 8: Wire `/notes` and `/notes/:noteId` into `app_router.dart`, update `TASK.md`, and run all gates

**Files:**

- Modify: `apps/mobile/lib/core/router/app_routes.dart`
- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Modify: `apps/mobile/test/core/router/app_router_test.dart`
- Modify: `TASK.md`

**Interfaces:**

- Consumes: `NotesScreen`, `NoteEditorScreen`, `showCreateNoteSheet`, `activeProjectSectionProvider`, `recentNotesProvider`, `allNoteLinkCountsProvider`
- Produces: `/notes` tab rendering `NotesScreen`, root-level `/notes/:noteId` route rendering `NoteEditorScreen`, contextual `+` on `/notes` and project `Notes` tab

- [ ] **Step 1: Wire routes and add router tests**

- Add `static String noteDetail(String noteId) => '/notes/$noteId';` in `app_routes.dart`.
- In `app_router.dart`:
  - Replace `/notes` placeholder with `const NotesScreen()`.
  - Add top-level `GoRoute(path: '/notes/:noteId', builder: (context, state) => NoteEditorScreen(noteId: state.pathParameters['noteId']!))` outside `StatefulShellRoute` so the editor renders full-screen without `NotFloatingNav`.
  - Update contextual `+` builder:
    - On `/notes` tab: `(AppStrings.createNote, () => showCreateNoteSheet(context))`
    - On `/projects/:projectId` when `ref.read(activeProjectSectionProvider) == ProjectSection.notes` (and not archived): `(AppStrings.createNote, () => showCreateNoteSheet(context, initialProjectId: projectId))`
- Update `app_router_test.dart` with `recentNotesProvider` and `allNoteLinkCountsProvider` overrides, and add test `'navigates from Notes tab to NoteEditorScreen without floating nav'`.
- Update `TASK.md` marking completed Phase 2 mobile items with today's date (`2026-12-26`).

- [ ] **Step 2: Run all mobile quality gates**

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
git add apps/mobile/lib/core/router/app_routes.dart apps/mobile/lib/core/router/app_router.dart apps/mobile/test/core/router/app_router_test.dart TASK.md
git commit -m "feat(mobile): wire NotesScreen and NoteEditorScreen routes and update TASK.md"
```
