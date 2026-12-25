# Mobile Theme and Reusable UI Kit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the reusable Flutter design system (`lib/core/theme/`) and shadcn-inspired primitive widget library (`lib/core/widgets/`) in `apps/mobile`, using bundled offline `Plus Jakarta Sans` + `Noto Sans` fonts, `lucide_icons_flutter`, exact Light/Dark `DESIGN.md` tokens, and all layout/accessibility decisions from the Home prototype review.

**Architecture:** All tokens live in `lib/core/theme/` (`ColorScheme` + `NotColors` `ThemeExtension`, `NotTypography`, `NotSpacing`/`NotRadius`/`NotSizes`). All UI primitives live in `lib/core/widgets/` with explicit variant enums modeled on shadcn (`NotButton`, `NotCard`, `NotBadge`, `NotInput`, `NotSearchBar`, `NotFilterBar`, `NotProgressBar`, `NotSegmentedControl`, `NotEmptyState`, `NotBottomSheet`, `NotFloatingNav`, `NotOfflineBanner`, `NotUndoToast`), using standard `package:flutter/material.dart` and zero hardcoded hex colors or ad hoc text styles inside widgets.

**Tech Stack:** Flutter (`package:flutter/material.dart`), `flutter_riverpod` (for `NotSyncStatusBanner` wrapper), `lucide_icons_flutter: ^4.0.5` (confirmed by pilot), locally bundled static `.ttf` fonts (`Plus Jakarta Sans` + `Noto Sans` in `apps/mobile/assets/fonts/`), `flutter_test`.

**Spec:** [DESIGN.md](../../DESIGN.md) (§1-§8), [AGENTS.md](../../AGENTS.md) (§7 rules 18-27), [docs/design-notes/2026-12-25-home-prototype-feedback.md](../design-notes/2026-12-25-home-prototype-feedback.md), and `packages/ui/src/components/*.tsx` (31 installed shadcn `base-luma` reference primitives).

## shadcn Reference Mapping (`packages/ui/src/components/`)

Read the matching `.tsx` file before implementing each Flutter widget so variants, spacing, border weights, and accessibility states stay aligned across web, desktop, and mobile:

- `NotButton` -> `button.tsx`
- `NotCard` -> `card.tsx`
- `NotBadge` -> `badge.tsx`
- `NotProgressBar` -> `progress.tsx`
- `NotInput` -> `input.tsx`, `textarea.tsx`, `label.tsx`
- `NotSearchBar` -> `input-group.tsx`, `input.tsx`
- `NotFilterBar` -> `toggle-group.tsx`, `toggle.tsx`
- `NotSegmentedControl` -> `tabs.tsx`
- `NotEmptyState` -> `empty.tsx`
- `NotBottomSheet` -> `drawer.tsx`, `sheet.tsx`, `dialog.tsx`
- `NotOfflineBanner` -> `alert.tsx`
- `NotUndoToast` -> `sonner.tsx`

## Global Constraints

- **No hardcoded colors or ad hoc text styles inside widgets:** Every widget reads `Theme.of(context).colorScheme`, `context.notColors`, and `Theme.of(context).textTheme` (AGENTS.md rule 20).
- **Two-font hierarchy (offline bundled):** `PlusJakartaSans` (600, 700) for display/headline/title styles; `NotoSans` (400, 500, 600, 700) for body, labels, chips, nav items, and tabular numbers (DESIGN.md §3).
- **Neutral cards, purposeful color:** `NotCard` uses neutral `card` (`surfaceContainerLow`) with `1 px` `border` (`outlineVariant`) and zero elevation shadows. Deep Slate blue `primary` highlights focal elements, CTAs, active markers, and progress fill; status hues live inside `NotBadge`; teal (`agentSoft`/`agent`) is reserved strictly for agent items (DESIGN.md §2.2).
- **Minimum touch target `48 dp`:** Every tappable button, search clear control, filter chip, nav item, and detached `+` button exposes at least `48 x 48 dp` hit area (DESIGN.md §4, AGENTS.md rule 23).
- **Never convey status by color alone:** Every status/agent badge and active state carries a label or Lucide icon (DESIGN.md §2.2, §8).
- **Zero emojis as interface icons:** Use `LucideIcons.*` exclusively (AGENTS.md rule 24).
- **Respect reduce motion:** Animations use `150-250 ms` `Curves.easeOut`, animate transform/opacity only, and collapse to `Duration.zero` when `MediaQuery.disableAnimationsOf(context)` is true (DESIGN.md §7).
- **Copy hygiene and zero comments:** All UI copy lives in `AppStrings` (en-US, no ampersands, no em dashes, no emojis). Zero code comments in Dart source files.
- **Equal Light and Dark modes + `1.3x` system font scaling:** Every widget is verified in both Light and Dark themes and at `TextScaler.linear(1.3)` on a `360 px` narrow phone viewport (DESIGN.md §3, §8).

## Review Focus

1. **System font scaling (`1.3x`) on narrow `360 px` screens:** `NotFloatingNav` (3 stacked icon+label tabs inside the pill + detached `56 dp` `+` button), `NotSegmentedControl`, `NotBadge`, and `NotOfflineBanner` must never throw `RenderFlex overflowed` at `360 px` width with `TextScaler.linear(1.3)`. -> Tested in Task 3, Task 4, and Task 6.
2. **WCAG AA contrast (`>= 4.5:1`) in both Light and Dark modes:** Exact hex values in `NotTheme.light()` and `NotTheme.dark()` (especially Dark mode where `primary` switches to pastel `#C8D3EA` with dark `#11161F` foreground) must mathematically pass `>= 4.5:1` for all text/surface pairs. -> Tested in Task 1.
3. **Zero container/border on `NotEmptyState` and explicit labels on `NotInput`:** `NotEmptyState` must sit directly on the page background centered both vertically and horizontally (no `NotCard` or bordered box wrapper), and `NotInput` must render a visible label above the input field rather than relying only on placeholder text. -> Tested in Task 3 and Task 4.
4. **Loading/disabled double-tap protection and icon-only TalkBack labels:** `NotButton` in `isLoading: true` or `onPressed: null` must ignore taps and announce disabled state; `NotButtonVariant.icon` and detached `+` button in `NotFloatingNav` must require/expose non-empty `Semantics` labels. -> Tested in Task 2 and Task 4.
5. **Reduce-motion compliance and keyboard-safe bottom sheets:** Animated controls (`NotFloatingNav`, `NotSegmentedControl`, `NotProgressBar`) must switch to `Duration.zero` when `disableAnimations` is true, and `showNotBottomSheet` must pad by `MediaQuery.viewInsetsOf(context).bottom` so inputs remain visible above the soft keyboard. -> Tested in Task 4 and Task 6.

---

## File Structure Map

```
apps/mobile/
├── pubspec.yaml                                         (modify: add lucide_icons_flutter and flutter.fonts declarations)
├── assets/
│   └── fonts/
│       ├── PlusJakartaSans-SemiBold.ttf                 (add: static 600)
│       ├── PlusJakartaSans-Bold.ttf                     (add: static 700)
│       ├── NotoSans-Regular.ttf                         (add: static 400)
│       ├── NotoSans-Medium.ttf                          (add: static 500)
│       ├── NotoSans-SemiBold.ttf                        (add: static 600)
│       └── NotoSans-Bold.ttf                            (add: static 700)
├── lib/
│   └── core/
│       ├── strings/
│       │   └── app_strings.dart                         (modify: add nav/search/filter labels if missing)
│       ├── theme/
│       │   ├── not_tokens.dart                          (create: NotSpacing, NotRadius, NotSizes, NotDuration)
│       │   ├── not_colors.dart                          (create: NotColors ThemeExtension + light/dark ColorScheme)
│       │   ├── not_typography.dart                      (create: PlusJakartaSans + NotoSans TextTheme)
│       │   ├── not_theme.dart                           (create: NotTheme.light/dark + BuildContext extension)
│       │   └── theme.dart                               (create: barrel export)
│       └── widgets/
│           ├── not_button.dart                          (create: NotButton + NotButtonVariant)
│           ├── not_card.dart                            (create: NotCard flat neutral surface)
│           ├── not_badge.dart                           (create: NotBadge + NotBadgeVariant)
│           ├── not_progress_bar.dart                    (create: NotProgressBar)
│           ├── not_input.dart                           (create: NotInput with visible label and focus ring)
│           ├── not_search_bar.dart                      (create: NotSearchBar with clear control)
│           ├── not_filter_bar.dart                      (create: NotFilterOption + NotFilterBar)
│           ├── not_segmented_control.dart               (create: NotSegment + NotSegmentedControl)
│           ├── not_empty_state.dart                     (create: containerless centered NotEmptyState)
│           ├── not_bottom_sheet.dart                    (create: NotBottomSheetFrame + showNotBottomSheet)
│           ├── not_floating_nav.dart                    (create: split-pill NotFloatingNav + NotNavDestination)
│           ├── not_offline_banner.dart                  (create: NotOfflineBanner + NotSyncStatusBanner)
│           ├── not_undo_toast.dart                      (create: showNotUndoToast)
│           └── widgets.dart                             (create: barrel export)
└── test/
    └── core/
        ├── theme/
        │   └── not_theme_test.dart
        └── widgets/
            ├── not_primitives_test.dart
            ├── not_controls_test.dart
            ├── not_navigation_and_overlays_test.dart
            ├── not_sync_feedback_test.dart
            └── ui_kit_resilience_test.dart
```

---

### Task 1: `lucide_icons_flutter`, Bundled Offline Fonts, and Theme Layer (`lib/core/theme/`)

**Files:**

- Modify: `apps/mobile/pubspec.yaml`
- Create: `apps/mobile/assets/fonts/*.ttf` (6 official Google Fonts static `.ttf` files)
- Create: `apps/mobile/lib/core/theme/not_tokens.dart`
- Create: `apps/mobile/lib/core/theme/not_colors.dart`
- Create: `apps/mobile/lib/core/theme/not_typography.dart`
- Create: `apps/mobile/lib/core/theme/not_theme.dart`
- Create: `apps/mobile/lib/core/theme/theme.dart`
- Test: `apps/mobile/test/core/theme/not_theme_test.dart`

**Interfaces:**

- Produces:
  - `abstract final class NotSpacing` (`xs = 4`, `sm = 8`, `md = 12`, `lg = 16`, `xl = 24`, `xxl = 32`), `NotRadius` (`sm = 8`, `md = 12`, `base = 14`, `card = 24`, `pill = 999`), `NotSizes` (`minTouchTarget = 48`, `floatingNavHeight = 64`, `detachedAddSize = 56`), `NotDuration` (`fast = 150ms`, `normal = 220ms`, `toast = 5s`)
  - `@immutable class NotColors extends ThemeExtension<NotColors>` (`primarySoft`, `primarySoftForeground`, `tile1`, `tile2`, `tile3`, `tileForeground`, `success`, `successForeground`, `successSoft`, `successSoftForeground`, `warning`, `warningForeground`, `warningSoft`, `warningSoftForeground`, `agent`, `agentForeground`, `agentSoft`, `agentSoftForeground`)
  - `abstract final class NotTypography` (`headingFamily = 'PlusJakartaSans'`, `bodyFamily = 'NotoSans'`, `buildTextTheme(ColorScheme)`)
  - `abstract final class NotTheme` (`static ThemeData light()`, `static ThemeData dark()`)
  - `extension NotThemeContext on BuildContext` (`NotColors get notColors`, `ColorScheme get colorScheme`, `TextTheme get textTheme`)

- [ ] **Step 1: Add `lucide_icons_flutter` via Flutter CLI and bundle static font files**

Run inside `apps/mobile`:

```powershell
flutter pub add lucide_icons_flutter
```
Download the 6 official static `.ttf` weights (`PlusJakartaSans-SemiBold.ttf`, `PlusJakartaSans-Bold.ttf`, `NotoSans-Regular.ttf`, `NotoSans-Medium.ttf`, `NotoSans-SemiBold.ttf`, `NotoSans-Bold.ttf`) into `apps/mobile/assets/fonts/` and register both font families under `flutter.fonts:` in `apps/mobile/pubspec.yaml`.

- [ ] **Step 2: Write the failing test `apps/mobile/test/core/theme/not_theme_test.dart`**

Assert:

- `NotTheme.light()` and `NotTheme.dark()` both attach `NotColors` `ThemeExtension` and verify exact `DESIGN.md` primary colors (`Color(0xFF3A5A8C)` light, `Color(0xFFC8D3EA)` dark) and agent colors (`Color(0xFF207070)` light, `Color(0xFF65D2D2)` dark).
- `textTheme.headlineMedium?.fontFamily == 'PlusJakartaSans'` and `textTheme.bodyMedium?.fontFamily == 'NotoSans'`.
- `NotColors.lerp(NotColors.light, NotColors.dark, 0.5)` returns a valid interpolated `NotColors`.
- **WCAG AA contrast ratio >= 4.5:1 (Review Focus #2)** computed via relative luminance formula for all key Light and Dark pairs (`onSurface` on `surface`, `onSurfaceVariant` on `surface`, `onPrimary` on `primary`, `primarySoftForeground` on `primarySoft`, `successSoftForeground` on `successSoft`, `warningSoftForeground` on `warningSoft`, `agentSoftForeground` on `agentSoft`, `onError` on `error`).

- [ ] **Step 3: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/core/theme/not_theme_test.dart`
Expected: FAIL because `lib/core/theme/` files do not exist.

- [ ] **Step 4: Implement `not_tokens.dart`, `not_colors.dart`, `not_typography.dart`, `not_theme.dart`, and `theme.dart`**

Map every sRGB hex from `DESIGN.md` §2.3 and §2.5 verbatim; configure `useMaterial3: true`, `scaffoldBackgroundColor: scheme.surface`, flat card theme, and tabular figure style helper for stat counters.

- [ ] **Step 5: Verify GREEN, format, and analyze**

Run in `apps/mobile`: `dart format --set-exit-if-changed lib test; flutter test test/core/theme/not_theme_test.dart; flutter analyze`
Expected: PASS, 0 format diffs, 0 analyzer issues.

- [ ] **Step 6: Commit**

```powershell
git add apps/mobile/pubspec.yaml apps/mobile/pubspec.lock apps/mobile/assets/fonts apps/mobile/lib/core/theme apps/mobile/test/core/theme
git commit -m "feat(mobile): add bundled fonts, lucide icons, and DESIGN.md Light/Dark theme"
```

---

### Task 2: Action and Surface Primitives (`NotButton`, `NotCard`, `NotBadge`, `NotProgressBar`)

**Files:**

- Create: `apps/mobile/lib/core/widgets/not_button.dart`
- Create: `apps/mobile/lib/core/widgets/not_card.dart`
- Create: `apps/mobile/lib/core/widgets/not_badge.dart`
- Create: `apps/mobile/lib/core/widgets/not_progress_bar.dart`
- Test: `apps/mobile/test/core/widgets/not_primitives_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `lucide_icons_flutter`.
- Produces:
  - `enum NotButtonVariant { primary, secondary, ghost, destructive, icon }`
  - `class NotButton extends StatelessWidget` (`label`, `icon`, `variant`, `onPressed`, `isLoading`, `expand`, `semanticLabel`)
  - `class NotCard extends StatelessWidget` (`child`, `padding`, `onTap`, `onLongPress`, `semanticLabel`)
  - `enum NotBadgeVariant { neutral, todo, doing, done, agent, primarySoft }`
  - `class NotBadge extends StatelessWidget` (`label`, `icon`, `variant`)
  - `class NotProgressBar extends StatelessWidget` (`value`, `semanticLabel`)

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/widgets/not_primitives_test.dart`**

Test:

- All 5 `NotButtonVariant` render with height >= `48.0` dp; tapping fires `onPressed`; `isLoading: true` shows `CircularProgressIndicator` and ignores taps; `onPressed: null` disables taps; `NotButtonVariant.icon` renders `Semantics` with `semanticLabel` (Review Focus #4).
- `NotCard` uses `Theme.of(context).colorScheme.surfaceContainerLow`, has `0` elevation, and fires `onTap` and `onLongPress`.
- `NotBadge` renders both leading `Icon` and `Text` label across `todo`, `doing`, `done`, `agent`, and `neutral` variants.
- `NotProgressBar` clamps out-of-range values (`-0.2 -> 0%`, `1.4 -> 100%`) and exposes percentage semantics.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/widgets/not_primitives_test.dart`
Expected: FAIL because widget files do not exist.

- [ ] **Step 3: Implement `not_button.dart`, `not_card.dart`, `not_badge.dart`, and `not_progress_bar.dart`**

Use `ConstrainedBox(constraints: const BoxConstraints(minWidth: NotSizes.minTouchTarget, minHeight: NotSizes.minTouchTarget))` on `NotButton`, `NotRadius.card` (`24`) with `1 px` `outlineVariant` border on `NotCard`, `NotRadius.pill` on `NotBadge`, and `AnimatedFractionallySizedBox` (collapsing to `Duration.zero` under reduce-motion) on `NotProgressBar`.

- [ ] **Step 4: Verify GREEN, format, and analyze**

Run: `dart format --set-exit-if-changed lib test; flutter test test/core/widgets/not_primitives_test.dart; flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/widgets/not_button.dart apps/mobile/lib/core/widgets/not_card.dart apps/mobile/lib/core/widgets/not_badge.dart apps/mobile/lib/core/widgets/not_progress_bar.dart apps/mobile/test/core/widgets/not_primitives_test.dart
git commit -m "feat(mobile): add NotButton, NotCard, NotBadge, and NotProgressBar primitives"
```

---

### Task 3: Input, Search, Filter, and Segmented Controls (`NotInput`, `NotSearchBar`, `NotFilterBar`, `NotSegmentedControl`)

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `searchHint`, `clearSearchLabel`, `navProjects`, `navActive`, `navNotes`, `quickAddLabel` if absent)
- Create: `apps/mobile/lib/core/widgets/not_input.dart`
- Create: `apps/mobile/lib/core/widgets/not_search_bar.dart`
- Create: `apps/mobile/lib/core/widgets/not_filter_bar.dart`
- Create: `apps/mobile/lib/core/widgets/not_segmented_control.dart`
- Test: `apps/mobile/test/core/widgets/not_controls_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `AppStrings`, `lucide_icons_flutter`.
- Produces:
  - `class NotInput extends StatelessWidget` (`label`, `controller`, `hintText`, `helperText`, `errorText`, `maxLines`, `onChanged`, `onSubmitted`, `autofocus`, `textInputAction`)
  - `class NotSearchBar extends StatelessWidget` (`controller`, `hintText`, `onChanged`, `onClear`)
  - `class NotFilterOption<T>` (`value`, `label`, `icon`) and `class NotFilterBar<T> extends StatelessWidget` (`options`, `selected`, `onSelected`)
  - `class NotSegment<T>` (`value`, `label`, `icon`) and `class NotSegmentedControl<T> extends StatelessWidget` (`segments`, `selected`, `onChanged`)

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/widgets/not_controls_test.dart`**

Test:

- `NotInput` renders visible `label` above the `TextField` (Review Focus #3), displays `errorText` when set, and forwards text changes.
- `NotSearchBar` hides clear button when empty, shows clear button (`48 x 48` target) once text is typed, and clears controller + calls `onClear` when tapped.
- `NotFilterBar` renders all options, marks selected chip with `Semantics(selected: true)` + check/bold cue, and calls `onSelected` on tap.
- `NotSegmentedControl` renders 3 segments (`Read`, `Edit`, `Source`) with `48 dp` height, switches active selection on tap, and does not overflow at `360 px` with `1.3x` text scale (Review Focus #1).

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/widgets/not_controls_test.dart`
Expected: FAIL because control widget files do not exist.

- [ ] **Step 3: Update `app_strings.dart` and implement `not_input.dart`, `not_search_bar.dart`, `not_filter_bar.dart`, and `not_segmented_control.dart`**

Ensure `NotInput` uses `2 px` `colorScheme.primary` focus border (`NotRadius.md`), `NotSearchBar` wraps `ValueListenableBuilder<TextEditingValue>` so the clear icon toggles reactively without parent rebuilds, and `NotSegmentedControl` checks `MediaQuery.disableAnimationsOf(context)`.

- [ ] **Step 4: Verify GREEN, format, and analyze**

Run: `dart format --set-exit-if-changed lib test; flutter test test/core/strings test/core/widgets/not_controls_test.dart; flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/core/widgets/not_input.dart apps/mobile/lib/core/widgets/not_search_bar.dart apps/mobile/lib/core/widgets/not_filter_bar.dart apps/mobile/lib/core/widgets/not_segmented_control.dart apps/mobile/test/core/widgets/not_controls_test.dart
git commit -m "feat(mobile): add NotInput, NotSearchBar, NotFilterBar, and NotSegmentedControl"
```

---

### Task 4: Split Floating Navigation, Containerless Empty State, and Bottom Sheet (`NotFloatingNav`, `NotEmptyState`, `NotBottomSheet`)

**Files:**

- Create: `apps/mobile/lib/core/widgets/not_floating_nav.dart`
- Create: `apps/mobile/lib/core/widgets/not_empty_state.dart`
- Create: `apps/mobile/lib/core/widgets/not_bottom_sheet.dart`
- Test: `apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `NotButton`, `lucide_icons_flutter`.
- Produces:
  - `class NotNavDestination` (`label`, `icon`) and `class NotFloatingNav extends StatelessWidget` (`destinations`, `selectedIndex`, `onSelect`, `onAddPressed`, `addSemanticLabel`)
  - `class NotEmptyState extends StatelessWidget` (`icon`, `title`, `description`, `actionLabel`, `onAction`)
  - `class NotBottomSheetFrame extends StatelessWidget` (`title`, `child`) and `Future<T?> showNotBottomSheet<T>({required BuildContext context, String? title, required WidgetBuilder builder})`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart`**

Test:

- `NotFloatingNav`: renders 3 tabs (`Projects`, `Active`, `Notes`) with **icon above label** inside the floating pill and a **detached** circular `+` button (`>= 48 dp`, `Semantics(label: addSemanticLabel)`) beside the pill; tapping each tab fires `onSelect(index)`, tapping `+` fires `onAddPressed`; holds up at `360 px` with `1.3x` text scaling without overflow (Review Focus #1, #4).
- `NotEmptyState`: renders centered icon above title, description, and CTA button directly on the scaffold background with **zero `NotCard` or bordered box wrapper** (Review Focus #3), and fires `onAction` when tapped.
- `showNotBottomSheet`: opens modal sheet with drag handle, `PlusJakartaSans` title, child content, and keyboard `viewInsets.bottom` padding (Review Focus #5), and closes cleanly when popped.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/widgets/not_navigation_and_overlays_test.dart`
Expected: FAIL because widget files do not exist.

- [ ] **Step 3: Implement `not_floating_nav.dart`, `not_empty_state.dart`, and `not_bottom_sheet.dart`**

Implement Apple Music split-pill geometry: `Row` containing `Expanded` floating pill (`surfaceContainerLow`, `1 px` `outlineVariant` border, `NotRadius.pill`, subtle drop shadow) + `SizedBox(width: 10)` + circular `56 x 56` `primary` `+` button with matching soft shadow. Respect `MediaQuery.disableAnimationsOf(context)` on active pill transitions.

- [ ] **Step 4: Verify GREEN, format, and analyze**

Run: `dart format --set-exit-if-changed lib test; flutter test test/core/widgets/not_navigation_and_overlays_test.dart; flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/widgets/not_floating_nav.dart apps/mobile/lib/core/widgets/not_empty_state.dart apps/mobile/lib/core/widgets/not_bottom_sheet.dart apps/mobile/test/core/widgets/not_navigation_and_overlays_test.dart
git commit -m "feat(mobile): add split-pill NotFloatingNav, containerless NotEmptyState, and NotBottomSheet"
```

---

### Task 5: Offline Sync Banner and Undo Toast (`NotOfflineBanner`, `NotUndoToast`)

**Files:**

- Create: `apps/mobile/lib/core/widgets/not_offline_banner.dart`
- Create: `apps/mobile/lib/core/widgets/not_undo_toast.dart`
- Test: `apps/mobile/test/core/widgets/not_sync_feedback_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `AppStrings`, `SyncStatus`, `syncStatusProvider`, `syncEngineProvider`, `NotButton`.
- Produces:
  - `class NotOfflineBanner extends StatelessWidget` (`status`, `onRetry`)
  - `class NotSyncStatusBanner extends ConsumerWidget` (watches `syncStatusProvider` and delegates retry to `syncEngineProvider.retryFailed()`)
  - `ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotUndoToast(BuildContext context, {required String message, required VoidCallback onUndo, Duration duration = NotDuration.toast})`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/widgets/not_sync_feedback_test.dart`**

Test:

- `NotOfflineBanner`: renders nothing (`SizedBox.shrink`) when online with zero pending/failed/conflict items and `lastError == null`; shows offline icon + `AppStrings.offlineBanner` + pending count when `isOnline == false`; shows `AppStrings.retry` button and invokes `onRetry` when `failedCount > 0` or `lastError != null`; shows conflict message when `conflictCount > 0`.
- `showNotUndoToast`: shows floating snackbar with message + `AppStrings.undo` action, invokes `onUndo` on tap, and defaults duration to 5 seconds.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/widgets/not_sync_feedback_test.dart`
Expected: FAIL because widget files do not exist.

- [ ] **Step 3: Implement `not_offline_banner.dart` and `not_undo_toast.dart`**

Use `warningSoft`/`warningSoftForeground` for offline or conflict banners and `errorContainer`/`error` tokens for failed sync errors; keep `NotOfflineBanner` pure and stateless so UI/tests can inject any `SyncStatus`, with `NotSyncStatusBanner` as a thin Riverpod wrapper.

- [ ] **Step 4: Verify GREEN, format, and analyze**

Run: `dart format --set-exit-if-changed lib test; flutter test test/core/widgets/not_sync_feedback_test.dart; flutter analyze`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/widgets/not_offline_banner.dart apps/mobile/lib/core/widgets/not_undo_toast.dart apps/mobile/test/core/widgets/not_sync_feedback_test.dart
git commit -m "feat(mobile): add NotOfflineBanner, NotSyncStatusBanner, and NotUndoToast"
```

---

### Task 6: Barrel Exports and Cross-Mode / `1.3x` Resilience Gate

**Files:**

- Create: `apps/mobile/lib/core/widgets/widgets.dart`
- Test: `apps/mobile/test/core/widgets/ui_kit_resilience_test.dart`

**Interfaces:**

- Consumes: All widgets from Tasks 2-5 and themes from Task 1.
- Produces: Single import `package:not_mobile/core/widgets/widgets.dart` and `package:not_mobile/core/theme/theme.dart`.

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/widgets/ui_kit_resilience_test.dart`**

Mount a showcase harness rendering every exported primitive (`NotButton`, `NotCard`, `NotBadge`, `NotProgressBar`, `NotInput`, `NotSearchBar`, `NotFilterBar`, `NotSegmentedControl`, `NotEmptyState`, `NotOfflineBanner`, `NotFloatingNav`) across **all 4 combinations**:

- `NotTheme.light()` + `360 x 800` + `TextScaler.linear(1.3)`
- `NotTheme.dark()` + `360 x 800` + `TextScaler.linear(1.3)`
- `NotTheme.light()` + `disableAnimations: true`
- `NotTheme.dark()` + `disableAnimations: true`
  Assert zero `FlutterError` layout overflows (`RenderFlex overflowed`) and clean pump/settle (Review Focus #1, #5).

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/widgets/ui_kit_resilience_test.dart`
Expected: FAIL because `widgets.dart` barrel does not exist.

- [ ] **Step 3: Create `apps/mobile/lib/core/widgets/widgets.dart` barrel export**

Export all 13 widget files cleanly in alphabetical order.

- [ ] **Step 4: Run full mobile quality gates**

Run from repo root / `apps/mobile`:

```powershell
Push-Location apps/mobile
dart format --set-exit-if-changed lib test
flutter test
flutter analyze
Pop-Location
```
Expected: All existing 47 core tests + all new UI kit tests PASS, `flutter analyze` zero issues, `dart format` zero changes.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/widgets/widgets.dart apps/mobile/test/core/widgets/ui_kit_resilience_test.dart
git commit -m "feat(mobile): add UI kit barrel export and Light/Dark 1.3x scale resilience tests"
```
