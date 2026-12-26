# Mobile Live Markdown Editor and Compact Mode Pill Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade `NoteEditorScreen` with a Bear/Obsidian-style `LiveMarkdownEditingController` for the Edit mode, replace the tall 3-tab `NotSegmentedControl` bar with a compact icon-only mode pill (`Read | Edit | Source`) in the AppBar to reclaim vertical space above the keyboard, and update `PRODUCT.md`, `DESIGN.md`, and `TASK.md` to reflect the finalized UX.

**Architecture:** Introduce `LiveMarkdownEditingController` extending `TextEditingController` with a `livePreviewEnabled` toggle so Edit (styled live preview with active-line syntax reveal) and Source (plain monospace raw Markdown) share the exact same controller instance without mutating `body_markdown` or losing cursor/IME state. Extract `NoteModePill` (compact icon-only pill with `Tooltip` and `Semantics` labels) into the AppBar `actions` beside the overflow menu.

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R4, sections 9, 11, 15), [DESIGN.md](../../DESIGN.md) (sections 3, 4, 5, 6, 8), [TASK.md](../../TASK.md) (Phase 2).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` and `NotTheme` exclusively; no raw hex colors or ad-hoc text styles.
- `LiveMarkdownEditingController.buildTextSpan` MUST preserve exact 1-to-1 character length (`span.toPlainText() == text`) so cursor offsets, selections, and IME composing never drift or crash.
- Switching between `Read`, `Edit`, and `Source` never mutates `body_markdown`.
- Icon-only mode buttons MUST expose `Tooltip` and `Semantics` labels (`AppStrings.noteModeRead`, `AppStrings.noteModeEdit`, `AppStrings.noteModeSource`) and respect minimum touch target height (`NotSizes.minTouchTarget`).
- Zero code comments, zero AI attribution, zero emojis as UI icons, en-US only for docs and strings (no ampersands or em dashes in `AppStrings`).

## Review Focus

1. **Exact 1-to-1 character preservation and IME safety:** `LiveMarkdownEditingController.buildTextSpan` must never drop or insert characters (`span.toPlainText() == text`) and must leave the active IME composing line un-hidden so Android Gboard/autocorrect never glitches. (Pinned in Task 1.)
2. **Active-line syntax reveal vs inactive-line hiding:** Markers (`#`, `**`, `*`, `~~`, `` ` ``, `[[`, `]]`, `> `) hide on inactive lines and reappear cleanly when the cursor moves onto that line, while `livePreviewEnabled = false` renders raw monospace with zero hidden markers. (Pinned in Task 1.)
3. **Narrow AppBar layout (`360x800` at `1.3x` font scale):** AppBar with Back button, status text (`Saving...`/`Saved`), 3-icon `NoteModePill`, and `⋮` overflow button must never overflow in Light or Dark mode across all 3 modes. (Pinned in Task 2.)
4. **Archived and offline preview-only guard:** When `isReadOnly` is true, the `Edit` icon in `NoteModePill` is disabled and cannot enter Edit mode. (Pinned in Task 2.)
5. **Docs consistency:** `PRODUCT.md`, `DESIGN.md`, and `TASK.md` accurately document Live Preview Edit, Raw Source escape hatch, and the compact icon-only AppBar pill. (Pinned in Task 3.)

---

### Task 1: Build `LiveMarkdownEditingController`

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/live_markdown_editing_controller.dart`
- Test: `apps/mobile/test/features/notes/live_markdown_editing_controller_test.dart`

**Interfaces:**

- Consumes: `NotTheme`, `NotTokens`, `TextEditingController`
- Produces: `class LiveMarkdownEditingController extends TextEditingController` with `bool livePreviewEnabled` getter/setter and `buildTextSpan` override

- [ ] **Step 1: Write the failing `LiveMarkdownEditingController` tests**

Create `apps/mobile/test/features/notes/live_markdown_editing_controller_test.dart`:

- `preserves exact 1-to-1 plain text length across headings, inline styles, checklists, wiki links, and mermaid fences` (builds span in a `Builder` widget, asserts `span.toPlainText() == controller.text`)
- `hides markdown markers on inactive lines and reveals them when cursor enters the line` (checks marker span color is `Colors.transparent` on inactive line and `onSurfaceVariant` when cursor is on that line)
- `returns plain unstyled span when livePreviewEnabled is false`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/live_markdown_editing_controller_test.dart; Pop-Location`
Expected: FAIL (`live_markdown_editing_controller.dart` does not exist).

- [ ] **Step 3: Implement `LiveMarkdownEditingController`**

Create `apps/mobile/lib/features/notes/ui/live_markdown_editing_controller.dart`:

- Extend `TextEditingController` with `bool _livePreviewEnabled` (default `true`) and setter calling `notifyListeners()` when changed.
- In `buildTextSpan`:
  - If `!_livePreviewEnabled`, return `super.buildTextSpan(context: context, style: style, withComposing: withComposing)`.
  - Compute active line index from `selection.extentOffset` (and composing line index if `withComposing && value.composing.isValid`).
  - Split `text` preserving `\n` characters so `span.toPlainText() == text` holds unconditionally.
  - Track fenced code blocks (` ``` `): render fence lines dimmed on inactive lines and code body in monospace on `surfaceContainerHighest`.
  - Style headings (`# `, `## `, `### `), blockquotes (`> `), checklists (`- [x] ` / `- [ ] `), and inline tokens (`**bold**`, `*italic*`, `~~strike~~`, `` `code` ``, `[[wiki]]`).
  - On inactive non-composing lines, render syntax markers with `fontSize: 0.01, color: Colors.transparent`; on the active or composing line, render syntax markers in `scheme.onSurfaceVariant`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/notes/live_markdown_editing_controller_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/live_markdown_editing_controller.dart apps/mobile/test/features/notes/live_markdown_editing_controller_test.dart
git commit -m "feat(mobile): add LiveMarkdownEditingController with active-line syntax reveal"
```

---

### Task 2: Add `NoteModePill` in `NoteEditorScreen` AppBar and wire Live Edit

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/note_mode_pill.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Modify: `apps/mobile/test/features/notes/note_editor_screen_test.dart`

**Interfaces:**

- Consumes: `LiveMarkdownEditingController`, `NoteEditorMode`, `NotTokens`, `NotTheme`, `AppStrings`
- Produces: `class NoteModePill extends StatelessWidget` (`required NoteEditorMode selected`, `required ValueChanged<NoteEditorMode> onChanged`, `bool editEnabled = true`)

- [ ] **Step 1: Update `note_editor_screen_test.dart` for compact icon-only pill and Live Edit**

- Update mode-switching taps in `note_editor_screen_test.dart` to target `find.bySemanticsLabel(AppStrings.noteModeEdit)`, `AppStrings.noteModeSource`, and `AppStrings.noteModeRead`.
- Assert `find.byType(NoteModePill)` is inside `AppBar` and `find.byType(NotSegmentedControl<NoteEditorMode>)` finds nothing.
- Assert `360x800` at `1.3x` scale passes with zero overflow in `Read`, `Edit`, and `Source` modes in both Light and Dark themes.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/note_editor_screen_test.dart; Pop-Location`
Expected: FAIL (`NoteModePill` not found / `NotSegmentedControl` still present).

- [ ] **Step 3: Implement `NoteModePill` and integrate into `NoteEditorScreen`**

- Create `note_mode_pill.dart`: compact pill (`NotRadius.full`, `surfaceContainerHighest`, `NotSpacing.xxs` padding) with 3 icon-only items (`LucideIcons.bookOpen`, `LucideIcons.pencil`, `LucideIcons.code`), each wrapped in `Tooltip` + `Semantics(button: true, selected: ..., enabled: ..., label: ...)` with `ConstrainedBox(minWidth: 40, minHeight: NotSizes.minTouchTarget)`. Active item uses `scheme.surface` + subtle ring + `NotShadows.xs`.
- In `note_editor_screen.dart`:
  - Switch `_bodyController` from `TextEditingController` to `LiveMarkdownEditingController`.
  - Remove the `NotSegmentedControl<NoteEditorMode>` padding block below the AppBar.
  - Add `NoteModePill` to `AppBar.actions` right before the `⋮` overflow menu button, and keep `AppBar.title` compact with `overflow: TextOverflow.ellipsis`.
  - Update `_bodyController.livePreviewEnabled = effectiveMode == NoteEditorMode.edit` on mode switches.

- [ ] **Step 4: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/features/notes/note_editor_screen_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/notes/ui/note_mode_pill.dart apps/mobile/lib/features/notes/ui/note_editor_screen.dart apps/mobile/test/features/notes/note_editor_screen_test.dart
git commit -m "feat(mobile): add compact icon-only NoteModePill in AppBar and wire Live Edit"
```

---

### Task 3: Update `PRODUCT.md`, `DESIGN.md`, and `TASK.md` and run all quality gates

**Files:**

- Modify: `PRODUCT.md`
- Modify: `DESIGN.md`
- Modify: `TASK.md`

**Interfaces:**

- Consumes: Finalized `LiveMarkdownEditingController` and `NoteModePill` decisions
- Produces: Synchronized product, design, and task documentation

- [ ] **Step 1: Update documentation**

- `PRODUCT.md`: update section 9 (`Modes`), section 11 (`Note editor`), and append a `2026-12-26` Decision Log entry recording the compact icon-only 3-mode pill (`Read`, `Live Edit`, `Raw Source`) in the Note Editor AppBar and `LiveMarkdownEditingController`.
- `DESIGN.md`: update section 5 (`Note`) and section 6 (`Components`) to reflect the compact icon-only AppBar mode pill instead of a full-width segmented tab bar.
- `TASK.md`: update the completed Phase 2 `Editor: Read, Edit, Source modes` entry to note `LiveMarkdownEditingController` and the compact icon-only AppBar mode pill.

- [ ] **Step 2: Run full quality gates**

Run:

```powershell
bunx biome format --write PRODUCT.md DESIGN.md TASK.md
Push-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
Pop-Location
```

Expected: `0 changed`, `No issues found!`, all tests pass.

- [ ] **Step 3: Commit**

```bash
git add PRODUCT.md DESIGN.md TASK.md
git commit -m "docs: update PRODUCT.md, DESIGN.md, and TASK.md for Live Edit and compact mode pill"
```
