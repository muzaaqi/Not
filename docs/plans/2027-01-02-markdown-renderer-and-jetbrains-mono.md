# Mobile Markdown Renderer and JetBrains Mono Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade the Flutter Markdown renderer in `apps/mobile` to cover all 13 identified gaps (code block header/copy, syntax highlighting, inline code pill, selectable text, horizontal-scroll tables, token spacing, GitHub callouts, wiki-link aliases, interactive read-mode checklists, `#heading` anchor jump, tap-to-zoom attachment viewer, LaTeX math, and `HtmlBlockSyntax` hardening) and bundle **JetBrains Mono** (standard, with ligatures) enabled by default and toggleable in Settings.

**Architecture:** Keep `NotMarkdownView` modular by splitting code blocks, callouts, math syntax, checklist toggling, and fullscreen image viewing into focused files under `apps/mobile/lib/features/notes/`. Expose JetBrains Mono through `NotTypography.monoFamily` + `NotTypography.monoStyle(...)` driven by a persisted Riverpod `codeLigaturesSettingProvider` (default `true`) wired to **Settings -> Appearance**. No API or database schema changes are required.

**Tech Stack:** Flutter, Dart, Riverpod 3 (`@riverpod` codegen), `flutter_markdown_plus`, `markdown`, `flutter_secure_storage`, `lucide_icons_flutter`, `material_ui`, plus two new pure-Dart/Flutter packages pending user confirmation: `highlight` (`^0.7.0`) for syntax highlighting and `flutter_math_fork` (`^0.7.4`) for offline LaTeX math.

**Spec:** User-approved 13-item Markdown renderer audit plus JetBrains Mono (standard with ligatures, not Nerd Font / not NL) with ligatures enabled by default and toggleable in Settings.

## Global Constraints

- Zero code comments, zero AI attribution, zero emojis in source code, commits, and docs (`AGENTS.md`).
- Chat in Bahasa Indonesia; all code, identifiers, commit messages, and UI strings (`AppStrings`) in English (en-US).
- Theme comes strictly from `ColorScheme` + `NotColors` + `NotSpacing` + `NotRadius` + `NotTypography` (`AGENTS.md` Rules 20, 23). Zero `Color(0x...)` or hex literals inside widgets; text contrast >= 4.5:1; touch targets >= 48 dp; respect `MediaQuery.disableAnimationsOf(context)`.
- Raw HTML (both inline and block) is never rendered (`AGENTS.md` Rule 21).
- Never commit `*.g.dart` or `*.freezed.dart` (`AGENTS.md` Rule 22).
- Confirm new pub dependencies (`highlight`, `flutter_math_fork`) and font asset download source with the user before installing.
- Quality gates: `dart run build_runner build`, `flutter analyze`, `flutter test`, `dart format --set-exit-if-changed`.

## Review Focus

1. **Dollar-sign false positives in math syntax (`$100` or `$5 and $10`):** Inline `$...$` must require non-space after opening `$` and before closing `$`, and must ignore escaped `\$` or code spans so prose prices never render as math.
2. **Checklist index alignment with fenced code blocks:** `toggleMarkdownChecklistAt` must skip `- [ ]` lines inside ` ``` ` or `~~~` fenced code blocks so tapping a checklist item toggles the exact matching line in source Markdown.
3. **Invalid LaTeX or unknown code language:** Malformed LaTeX (`\invalid{`) and unrecognized fenced language tags (` ```foo `) must fall back gracefully to monospace plain text without throwing or blanking the note.
4. **SelectionArea + interactive widgets inside Markdown:** Wrapping `NotMarkdownView` in `SelectionArea` must not break taps on `[[wiki links]]`, copy buttons on code blocks, checklist toggles, or image zoom taps.
5. **Raw HTML block injection (`<div>`, `<script>`, `<iframe>`):** Stripping both `HtmlBlockSyntax` and `InlineHtmlSyntax` must render raw HTML safely as inert escaped text or skip execution entirely.

---

### Task 1: Bundle JetBrains Mono and Add Ligatures Setting

**Files:**

- Create: `apps/mobile/assets/fonts/JetBrainsMono-Regular.ttf`
- Create: `apps/mobile/assets/fonts/JetBrainsMono-Medium.ttf`
- Create: `apps/mobile/assets/fonts/JetBrainsMono-SemiBold.ttf`
- Create: `apps/mobile/assets/fonts/JetBrainsMono-Bold.ttf`
- Modify: `apps/mobile/pubspec.yaml`
- Modify: `apps/mobile/lib/core/theme/not_typography.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Create: `apps/mobile/lib/core/settings/code_ligatures_provider.dart`
- Modify: `apps/mobile/lib/features/settings/ui/settings_screen.dart`
- Modify: `apps/mobile/lib/features/settings/ui/app_update_sheet.dart`
- Test: `apps/mobile/test/core/settings/code_ligatures_provider_test.dart`

**Interfaces:**

- Consumes: `FlutterSecureStorage` pattern from `apps/mobile/lib/core/settings/swipe_actions_provider.dart`.
- Produces:
  - `NotTypography.monoFamily = 'JetBrainsMono'`.
  - `NotTypography.monoStyle(TextStyle? base, {bool enableLigatures = true, Color? color, Color? backgroundColor}): TextStyle`.
  - `@Riverpod(keepAlive: true) class CodeLigaturesSetting extends _$CodeLigaturesSetting` (`bool build() => true`, `void setEnabled(bool enabled)`).
  - `AppStrings.settingsCodeLigaturesTitle`, `AppStrings.settingsCodeLigaturesSubtitle`.

- [ ] **Step 1: Download and bundle JetBrains Mono TTF weights (400, 500, 600, 700)**

Place `JetBrainsMono-{Regular,Medium,SemiBold,Bold}.ttf` (standard JetBrains Mono from the official JetBrains/JetBrainsMono release, NOT `NL` and NOT Nerd Font) in `apps/mobile/assets/fonts/` and declare the `JetBrainsMono` font family in `apps/mobile/pubspec.yaml`.

- [ ] **Step 2: Write failing tests for `NotTypography.monoStyle` and `codeLigaturesSettingProvider`**

Test in `apps/mobile/test/core/settings/code_ligatures_provider_test.dart`:

- Default state of `codeLigaturesSettingProvider` is `true`.
- `setEnabled(false)` updates state to `false`.
- `NotTypography.monoStyle(base, enableLigatures: true)` sets `fontFamily == 'JetBrainsMono'` and `FontFeature.enable('liga')` + `FontFeature.enable('calt')`.
- `NotTypography.monoStyle(base, enableLigatures: false)` sets `FontFeature.disable('liga')` + `FontFeature.disable('calt')`.

- [ ] **Step 3: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/settings/code_ligatures_provider_test.dart; Pop-Location`
Expected: FAIL (missing provider and `monoStyle`).

- [ ] **Step 4: Implement `NotTypography.monoStyle`, `codeLigaturesSettingProvider`, Settings switch, and `AppUpdateSheet` monospace**

- Update `NotTypography.monoFamily` and add `NotTypography.monoStyle(...)`.
- Create `apps/mobile/lib/core/settings/code_ligatures_provider.dart` (persisting key `'code_ligatures_enabled'` via `FlutterSecureStorage`, default `true`).
- Add `SwitchListTile` for **Code ligatures** under **Appearance** in `apps/mobile/lib/features/settings/ui/settings_screen.dart` with subtitle preview (`-> => != ===`) styled with `NotTypography.monoStyle`.
- Update `code` in `apps/mobile/lib/features/settings/ui/app_update_sheet.dart` to use `NotTypography.monoStyle(textTheme.bodySmall, enableLigatures: ref.watch(codeLigaturesSettingProvider), color: scheme.onSurface, backgroundColor: scheme.surfaceContainerHighest)`.
- Run `dart run build_runner build` in `apps/mobile`.

- [ ] **Step 5: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/core/settings/code_ligatures_provider_test.dart test/features/settings/app_update_sheet_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile
git commit -m "feat(mobile): bundle JetBrains Mono and add code ligatures setting"
```

---

### Task 2: Hardening (`HtmlBlockSyntax`), Token Spacing, Selectable Text, and Scrollable Tables

**Files:**

- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/not_markdown_view_test.dart`

**Interfaces:**

- Consumes: `NotTypography.monoStyle`, `codeLigaturesSettingProvider` from Task 1.
- Produces:
  - `NotMarkdownView` hardened against both `HtmlBlockSyntax` and `InlineHtmlSyntax`.
  - `NotMarkdownView` wrapped in `SelectionArea` for Read-mode text selection.
  - Horizontal-scrollable table wrapper (`SingleChildScrollView(scrollDirection: Axis.horizontal)`) via custom `'table'` builder or `tableColumnWidth`.
  - Explicit `NotSpacing` tokens for `blockSpacing`, `listIndent`, `pPadding`, and `h1Padding`–`h6Padding`.

- [ ] **Step 1: Write failing widget tests in `apps/mobile/test/features/notes/not_markdown_view_test.dart`**

Assert:

- `NotMarkdownView` is wrapped in a `SelectionArea`.
- Raw HTML block (`<div><script>alert(1)</script></div>`) is not rendered as an HTML element.
- A wide 6-column GFM table renders inside a horizontal `SingleChildScrollView` without RenderFlex overflow at 320px width.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/not_markdown_view_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 3: Implement hardening, `SelectionArea`, spacing tokens, and scrollable tables in `not_markdown_view.dart`**

- Filter `syntax is! md.HtmlBlockSyntax` in `blockSyntaxes`.
- Wrap `MarkdownBody` in `SelectionArea`.
- Set `blockSpacing: NotSpacing.md`, `listIndent: NotSpacing.lg`, `h1Padding`–`h6Padding` with `NotSpacing`, and `tableColumnWidth: const IntrinsicColumnWidth()`.
- Add a lightweight `_ScrollableTableBuilder` for `'table'` that wraps the rendered `Table` in `SingleChildScrollView(scrollDirection: Axis.horizontal)`.

- [ ] **Step 4: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/features/notes/not_markdown_view_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile/lib/features/notes/ui/not_markdown_view.dart apps/mobile/test/features/notes/not_markdown_view_test.dart
git commit -m "feat(mobile): harden raw HTML blocks, add SelectionArea, spacing tokens, and scrollable tables"
```

---

### Task 3: Code Block Header (Language + Copy), Inline Code Pill, and Syntax Highlighting

**Files:**

- Modify: `apps/mobile/pubspec.yaml` (add `highlight` via `flutter pub add highlight` after user confirmation)
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `codeCopied`, `copyCodeLabel`, `plainCodeLabel`)
- Create: `apps/mobile/lib/features/notes/ui/markdown_code_block.dart`
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/markdown_code_block_test.dart`

**Interfaces:**

- Consumes: `NotTypography.monoStyle`, `codeLigaturesSettingProvider` from Task 1.
- Produces:
  - `MarkdownCodeBlock({required String code, String? language, required bool enableLigatures})` widget with header bar (normalized uppercase language label + 48dp accessible copy button with check confirmation + `Clipboard.setData`) and syntax-highlighted `Text.rich` using theme-derived semantic colors (`scheme.primary`, `scheme.secondary`, `scheme.tertiary`, `scheme.error`, `notColors.success`, `notColors.warning`, `scheme.onSurface`, `scheme.onSurfaceVariant`).
  - Inline `'code'` builder in `NotMarkdownView` rendering a padded rounded pill (`NotRadius.sm`, horizontal `NotSpacing.xs`, `NotTypography.monoStyle`).

- [ ] **Step 1: Add `highlight` dependency (after user confirmation)**

Run: `Push-Location apps/mobile; flutter pub add highlight; Pop-Location`

- [ ] **Step 2: Write failing widget tests in `apps/mobile/test/features/notes/markdown_code_block_test.dart`**

Assert:

- Fenced ` ```dart ` block renders header label `DART`, syntax-highlighted `TextSpan` children, and a copy button that copies raw code to `Clipboard` and switches icon to `LucideIcons.check`.
- Unknown language (` ```unknownlang `) falls back cleanly to plain monospace text without throwing.
- `enableLigatures: false` disables `'liga'` and `'calt'` on the rendered code style.
- Inline backtick `` `const x = 1` `` renders with `JetBrainsMono` inside a rounded container pill.

- [ ] **Step 3: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_code_block_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 4: Implement `MarkdownCodeBlock` and wire it + inline code pill into `NotMarkdownView`**

- Build `MarkdownCodeBlock` with token-based highlight palette (`_buildHighlightTheme(ColorScheme, NotColors)` — zero hex literals).
- Update `_MermaidCodeBlockBuilder` in `not_markdown_view.dart` to pass `codeClass` (`language-<lang>`) and `enableLigatures` to `MarkdownCodeBlock` (keeping `language-mermaid` routed to `DiagramView`).
- Add `_InlineCodeBuilder` for `'code'` elements outside `'pre'`.

- [ ] **Step 5: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_code_block_test.dart test/features/notes/not_markdown_view_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile
git commit -m "feat(mobile): add syntax-highlighted code blocks with copy header and inline code pills"
```

---

### Task 4: GitHub Callouts and Wiki-Link Aliases (`[[Target|Alias]]`)

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/markdown_callout.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (callout labels: `Note`, `Tip`, `Important`, `Warning`, `Caution`)
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/markdown_callout_and_wikilink_test.dart`

**Interfaces:**

- Consumes: `NotColors`, `NotSpacing`, `NotRadius`, `LucideIcons`.
- Produces:
  - `enum MarkdownCalloutType { note, tip, important, warning, caution }` and `MarkdownCalloutCard` widget with tinted soft background, left accent border, semantic icon, explicit label (never color-only), and body text.
  - Upgraded `_WikiLinkSyntax` supporting `[[Target]]` and `[[Target|Display Alias]]` (`target` stored in attribute `data-target`, `display` as text content).

- [ ] **Step 1: Write failing tests in `apps/mobile/test/features/notes/markdown_callout_and_wikilink_test.dart`**

Assert:

- `> [!WARNING]\n> Check migrations` renders `Warning` label + `LucideIcons.triangleAlert` + `Check migrations` body (and strips `[!WARNING]` marker).
- All 5 callout types (`NOTE`, `TIP`, `IMPORTANT`, `WARNING`, `CAUTION`) render their distinct icon and label; ordinary `> Quote` remains a standard blockquote.
- `[[Architecture Doc|Arch]]` displays `Arch` and invokes `onWikiLinkTap('Architecture Doc')` on tap; `[[Architecture Doc]]` displays `Architecture Doc` and invokes `onWikiLinkTap('Architecture Doc')`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_callout_and_wikilink_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 3: Implement `markdown_callout.dart` and upgrade `_WikiLinkSyntax` / `_WikiLinkBuilder`**

- Add `_CalloutBlockBuilder` on `'blockquote'` in `not_markdown_view.dart`: inspect leading `[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)]` marker; if present, render `MarkdownCalloutCard`, otherwise return `null` to let default blockquote render.
- Update `_WikiLinkSyntax` regex to `r'\[\[([^|\[\]]+)(?:\|([^\[\]]+))?\]\]'` and pass `target` in `element.attributes['data-target']`.

- [ ] **Step 4: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_callout_and_wikilink_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile
git commit -m "feat(mobile): add GitHub callouts and wiki-link alias support in Markdown view"
```

---

### Task 5: Interactive Checklists in Read Mode & Internal Heading Anchor Links (`#section`)

**Files:**

- Create: `apps/mobile/lib/features/notes/data/markdown_checklist_helper.dart`
- Modify: `apps/mobile/lib/features/notes/data/markdown_outline_parser.dart` (add GitHub-style `slugifyMarkdownHeading(String heading)`)
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Modify: `apps/mobile/lib/features/notes/ui/note_editor_screen.dart`
- Test: `apps/mobile/test/features/notes/markdown_checklist_and_anchor_test.dart`

**Interfaces:**

- Consumes: `parseMarkdownHeadings` in `markdown_outline_parser.dart`, `_readScrollController` and `_scheduleSave` in `note_editor_screen.dart`.
- Produces:
  - `String toggleMarkdownChecklistAt(String markdown, int checkboxIndex)` (skips fenced ` ``` ` and `~~~` code blocks).
  - `String slugifyMarkdownHeading(String title)`.
  - `NotMarkdownView` optional callbacks: `ValueChanged<int>? onChecklistToggle`, `ValueChanged<String>? onAnchorTap`.

- [ ] **Step 1: Write failing tests in `apps/mobile/test/features/notes/markdown_checklist_and_anchor_test.dart`**

Assert:

- `toggleMarkdownChecklistAt` flips `- [ ] One\n- [x] Two` at index 0 to `- [x] One\n- [x] Two`, and at index 1 to `- [ ] One\n- [ ] Two`.
- `toggleMarkdownChecklistAt` ignores `- [ ] Fake` inside a fenced code block and toggles the real `- [ ] Real` after it when `checkboxIndex == 0`.
- `slugifyMarkdownHeading('2. API & Auth Setup!')` returns `'2-api-auth-setup'`.
- Tapping a rendered checkbox in `NotMarkdownView` calls `onChecklistToggle(0)`; tapping `[Jump](#api-setup)` calls `onAnchorTap('api-setup')`.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_checklist_and_anchor_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 3: Implement checklist helper, heading slugifier, and wire into `NotMarkdownView` + `NoteEditorScreen`**

- Track sequential checkbox index per build in `NotMarkdownView` inside `checkboxBuilder`; wrap icon in an accessible tap target (`Semantics` + `GestureDetector`) calling `onChecklistToggle`.
- In `_handleLinkTap`, detect `href.startsWith('#')` and invoke `onAnchorTap(href.substring(1))`.
- In `NoteEditorScreen`, wire `onChecklistToggle` (disabled when `isReadOnly`) to update `_bodyController.text = toggleMarkdownChecklistAt(...)` + `_scheduleSave()`, and wire `onAnchorTap` to locate matching heading via `parseMarkdownHeadings` + `slugifyMarkdownHeading` and scroll `_readScrollController` (respecting `MediaQuery.disableAnimationsOf(context)`).

- [ ] **Step 4: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_checklist_and_anchor_test.dart test/features/notes/note_editor_screen_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile
git commit -m "feat(mobile): add read-mode interactive checklists and heading anchor navigation"
```

---

### Task 6: Fullscreen Tap-to-Zoom Image Viewer for Attachments

**Files:**

- Create: `apps/mobile/lib/features/notes/ui/markdown_image_viewer.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `closeImageViewerLabel`)
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/markdown_image_viewer_test.dart`

**Interfaces:**

- Consumes: `Uint8List` bytes loaded by `_AuthenticatedAttachmentImage` in `not_markdown_view.dart`.
- Produces:
  - `Future<void> showMarkdownImageViewer(BuildContext context, {required Uint8List bytes, required String altLabel})` presenting a fullscreen dialog with `InteractiveViewer(minScale: 0.8, maxScale: 4.0)` and a 48dp accessible Close button.

- [ ] **Step 1: Write failing widget test in `apps/mobile/test/features/notes/markdown_image_viewer_test.dart`**

Assert:

- Tapping a loaded `/attachments/img.png` image in `NotMarkdownView` opens the fullscreen dialog containing an `InteractiveViewer` and a Close button; tapping Close dismisses the dialog.

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_image_viewer_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 3: Implement `markdown_image_viewer.dart` and wrap loaded attachment image in `InkWell`/`GestureDetector`**

- Implement `showMarkdownImageViewer` using `showDialog<void>(useRootNavigator: true, ...)` with `scheme.scrim` backdrop, `InteractiveViewer`, and `NotButton(variant: NotButtonVariant.icon, icon: LucideIcons.x, semanticLabel: AppStrings.closeImageViewerLabel, ...)`.
- Wrap `Image.memory` in `_AuthenticatedAttachmentImage` with `GestureDetector(onTap: () => showMarkdownImageViewer(context, bytes: bytes, altLabel: widget.altLabel))`.

- [ ] **Step 4: Run tests and commit**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_image_viewer_test.dart; Pop-Location`
Expected: PASS.

```powershell
git add apps/mobile
git commit -m "feat(mobile): add fullscreen pinch-to-zoom viewer for note attachment images"
```

---

### Task 7: Offline LaTeX / Math Rendering (`$...$` & `$$...$$`) and Final Gates

**Files:**

- Modify: `apps/mobile/pubspec.yaml` (add `flutter_math_fork` via `flutter pub add flutter_math_fork` after user confirmation)
- Create: `apps/mobile/lib/features/notes/ui/markdown_math_syntax.dart`
- Modify: `apps/mobile/lib/features/notes/ui/not_markdown_view.dart`
- Test: `apps/mobile/test/features/notes/markdown_math_test.dart`

**Interfaces:**

- Consumes: `NotTypography.monoStyle`, `NotSpacing`, `scheme.onSurface`.
- Produces:
  - `InlineMathSyntax` (`$...$`, rejecting leading/trailing spaces and escaped `\$`) producing `<math_inline>` elements.
  - `BlockMathSyntax` (`$$...$$`) producing `<math_block>` elements.
  - `MarkdownMathBuilder` rendering via `Math.tex(...)` with `onErrorFallback` returning monospace raw TeX text.

- [ ] **Step 1: Add `flutter_math_fork` dependency (after user confirmation)**

Run: `Push-Location apps/mobile; flutter pub add flutter_math_fork; Pop-Location`

- [ ] **Step 2: Write failing tests in `apps/mobile/test/features/notes/markdown_math_test.dart`**

Assert:

- Inline `$E = mc^2$` and block `$$\sum_{i=1}^n i$$` render `Math` widgets without error.
- Currency prose `Price is $5 and $10 or \$100` does NOT render any `Math` widget.
- Malformed TeX `$\invalidcommand{` falls back gracefully to monospace text without throwing.

- [ ] **Step 3: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/notes/markdown_math_test.dart; Pop-Location`
Expected: FAIL.

- [ ] **Step 4: Implement `markdown_math_syntax.dart` and register syntaxes + builders in `not_markdown_view.dart`**

- Register `BlockMathSyntax` in `blockSyntaxes` and `InlineMathSyntax` in `inlineSyntaxes` (after inline code so `` `$x$` `` stays code).
- Register `'math_inline'` and `'math_block'` builders using `Math.tex` with `textStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurface)` and horizontal scroll on `math_block` for wide equations.

- [ ] **Step 5: Run full mobile quality gates and commit**

Run:

```powershell
Push-Location apps/mobile; dart run build_runner build; if ($LASTEXITCODE -eq 0) { flutter analyze --no-fatal-infos --no-fatal-warnings }; if ($LASTEXITCODE -eq 0) { flutter test test/features/notes test/core/settings test/features/settings/app_update_sheet_test.dart }; Pop-Location
```

Expected: All tests PASS, 0 analyzer errors.

```powershell
git add apps/mobile
git commit -m "feat(mobile): add offline LaTeX math rendering in Markdown view"
```
