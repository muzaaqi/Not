# Mobile Remaining MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete all remaining Android MVP items: Settings screen (`/settings`) with Account/Sign-out, Theme switcher (`System`/`Light`/`Dark`), Swipe Actions configuration, and Agent API Keys management (create, show-once copy, revoke); Sample project on first run; Offline banner and retry polish; and Android release checks (`minSdk`, `flutter_secure_storage` Android options, baseline quality verification).

**Architecture:** Build a focused `features/settings/` module (`data/api_keys_repository.dart` over the authenticated `Dio` client calling Better Auth's `/api/auth/api-key/{list,create,delete}` endpoints, `providers/settings_providers.dart` including persistent `ThemeModeSetting`, and `ui/settings_screen.dart` at root-level `/settings`). Add an idempotent `SampleProjectSeeder` triggered once on first authenticated run when only `General` exists, polish `NotOfflineBanner` retry behavior, and lock Android release settings (`minSdk = 23`, `AndroidOptions`).

**Tech Stack:** Flutter 3.50 (`package:material_ui/material_ui.dart`), Riverpod 3 (`@riverpod` codegen), Dio, `flutter_secure_storage: ^11.2.0`, `go_router`, `lucide_icons_flutter`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R1, R2, R8, R9, sections 6, 10), [DESIGN.md](../../DESIGN.md) (sections 2.6, 4, 6, 8), [TASK.md](../../TASK.md) (Phase 1 & Phase 3 MVP items).

## Global Constraints

- Import `package:material_ui/material_ui.dart` (never `package:flutter/material.dart`).
- Use `NotTokens` and `NotTheme` exclusively; no raw hex colors or ad-hoc text styles.
- API keys are shown ONCE immediately after creation (never stored locally, never logged, copyable via `Clipboard` with a clear warning).
- All user-facing strings live in `AppStrings` and `AppStrings.allValues` (en-US, no ampersands, no em dashes, no emojis as UI icons).
- Minimum touch target `48dp`, TalkBack `Semantics` on all icon-only controls, reduce-motion respected, `360x800` at `1.3x` font scale verified in Light and Dark modes.
- Zero code comments, zero AI attribution, do not commit `*.g.dart` or `*.freezed.dart`.

## Review Focus

1. **API key show-once security:** Newly created raw keys (`not_...`) must appear only inside a one-time modal dialog, never be persisted to `FlutterSecureStorage` or Drift, and never appear in subsequent `listApiKeys()` rows. (Pinned in Tasks 1 and 2.)
2. **Idempotent sample project seeding:** Seeding must run at most once per user (tracked by account-scoped key `not_sample_seeded_<userId>`) and ONLY when no non-inbox projects exist; deleting the sample project must never re-create it on next launch. (Pinned in Task 4.)
3. **Offline resilience in Settings:** Opening `/settings` while offline must still let the user change Theme, edit Swipe Actions, and Sign Out; the Agent API Keys section must show a clean offline/error state with `Retry` instead of crashing. (Pinned in Task 2.)
4. **Offline banner retry coverage:** `NotOfflineBanner` must show a working `Retry` button for both `failedCount > 0` (`retryFailed()`) and `lastError != null` (`syncNow()`), and hide cleanly when online with zero pending/failed/conflict items. (Pinned in Task 5.)
5. **Android release readiness:** `minSdk = 23` in `build.gradle.kts`, explicit `AndroidOptions` on `FlutterSecureStorage`, and release HTTPS enforcement in `ApiConfig` verified by tests. (Pinned in Task 6.)

---

### Task 1: Settings data layer (`ThemeModeSetting`, `ApiKeysRepository`, `AppStrings`)

**Files:**

- Create: `apps/mobile/lib/core/settings/theme_mode_provider.dart`
- Create: `apps/mobile/lib/features/settings/data/api_key_model.dart`
- Create: `apps/mobile/lib/features/settings/data/api_keys_repository.dart`
- Create: `apps/mobile/lib/features/settings/providers/settings_providers.dart`
- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Modify: `apps/mobile/lib/main.dart`
- Test: `apps/mobile/test/features/settings/api_keys_repository_test.dart`

**Interfaces:**

- Consumes: `dioProvider`, `FlutterSecureStorage`, `ApiError`
- Produces:
  - `@Riverpod(keepAlive: true) class ThemeModeSetting` (`ThemeMode build()`, `void setThemeMode(ThemeMode mode)`)
  - `ApiKeySummary` (`id`, `name`, `start`, `createdAt`, `expiresAt`, `enabled`) and `CreatedApiKey` (`summary`, `rawKey`)
  - `ApiKeysRepository` (`listKeys()`, `createKey({required String name, int expiresInDays = 90})`, `revokeKey(String keyId)`)
  - `apiKeysProvider` (`FutureProvider`) and `@Riverpod(keepAlive: true) class ApiKeysController`

- [ ] **Step 1: Write the failing `ApiKeysRepository` tests**

Create `apps/mobile/test/features/settings/api_keys_repository_test.dart`:

- `listKeys parses Better Auth /api/auth/api-key/list response`
- `createKey sends name and not_ prefix and returns one-time rawKey`
- `revokeKey posts keyId to /api/auth/api-key/delete`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/settings/api_keys_repository_test.dart; Pop-Location`
Expected: FAIL (`api_keys_repository.dart` does not exist).

- [ ] **Step 3: Implement `ThemeModeSetting`, `ApiKeysRepository`, providers, `AppStrings`, and wire `MainApp`**

- Create `theme_mode_provider.dart` persisting `system`/`light`/`dark` via `FlutterSecureStorage` (safe try/catch in tests) and wire `themeMode: ref.watch(themeModeSettingProvider)` in `main.dart`.
- Create `api_key_model.dart` (plain immutable classes or Freezed) and `api_keys_repository.dart` calling `/api/auth/api-key/list`, `/api/auth/api-key/create` (with `prefix: 'not_'`), and `/api/auth/api-key/delete`.
- Add `settings_providers.dart` (`apiKeysRepositoryProvider`, `apiKeysProvider`, `@Riverpod(keepAlive: true) class ApiKeysController`).
- Add Settings strings to `AppStrings` and `allValues`: `settingsTitle`, `settingsAccountSection`, `settingsAppearanceSection`, `settingsThemeSystem`, `settingsThemeLight`, `settingsThemeDark`, `settingsSwipeSection`, `settingsProjectSwipeRight`, `settingsProjectSwipeLeft`, `settingsNoteSwipeRight`, `settingsNoteSwipeLeft`, `swipeActionNone`, `settingsApiKeysSection`, `settingsApiKeysDescription`, `createApiKey`, `apiKeyNameLabel`, `apiKeyNameHint`, `apiKeyNameRequired`, `apiKeyCreatedTitle`, `apiKeyCreatedWarning`, `copyApiKey`, `apiKeyCopied`, `revokeApiKey`, `revokeApiKeyConfirmTitle`, `revokeApiKeyConfirmBody`, `apiKeyRevoked`, `emptyApiKeysTitle`, `emptyApiKeysBody`, `errorLoadApiKeys`, `doneLabel`.
- Run `mise run mobile:gen`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/features/settings/api_keys_repository_test.dart test/core/strings/app_strings_test.dart test/main_app_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/settings/theme_mode_provider.dart apps/mobile/lib/features/settings/ apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/main.dart apps/mobile/test/features/settings/api_keys_repository_test.dart
git commit -m "feat(mobile): add ThemeModeSetting, ApiKeysRepository, and Settings strings"
```

---

### Task 2: Build `SettingsScreen` (`/settings`)

**Files:**

- Create: `apps/mobile/lib/features/settings/ui/settings_screen.dart`
- Test: `apps/mobile/test/features/settings/settings_screen_test.dart`

**Interfaces:**

- Consumes: `authControllerProvider`, `themeModeSettingProvider`, `projectSwipeActionsProvider`, `noteSwipeActionsProvider`, `apiKeysProvider`, `apiKeysControllerProvider`, `NotSegmentedControl`, `NotCard`, `NotButton`, `NotBadge`, `NotEmptyState`, `showNotBottomSheet`
- Produces: `class SettingsScreen extends ConsumerWidget`

- [ ] **Step 1: Write the failing `SettingsScreen` widget tests**

Create `apps/mobile/test/features/settings/settings_screen_test.dart`:

- `displays signed-in user profile and confirms sign out`
- `switches ThemeMode between System, Light, and Dark`
- `updates Project and Note swipe action settings`
- `creates an Agent API key, displays raw key once with copy, and revokes an existing key`
- `renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/settings/settings_screen_test.dart; Pop-Location`
Expected: FAIL (`settings_screen.dart` does not exist).

- [ ] **Step 3: Implement `SettingsScreen`**

Create `apps/mobile/lib/features/settings/ui/settings_screen.dart`:

- Full-screen `Scaffold` with `AppBar(title: Text(AppStrings.settingsTitle))` and `ListView` with bottom `SafeArea` padding.
- **Account section:** user name + email card + confirmed `Sign out` destructive button (`useRootNavigator: true`).
- **Appearance section:** `NotSegmentedControl<ThemeMode>` (`System`, `Light`, `Dark`).
- **Swipe actions section:** 4 clean tappable rows opening a bottom sheet picker (`Project swipe right`, `Project swipe left`, `Note swipe right`, `Note swipe left`), wired directly to `projectSwipeActionsProvider` and `noteSwipeActionsProvider`.
- **Agent API keys section:** lists existing keys (`name`, `start` prefix mask, expiry date, revoke button with confirmation dialog) + `Create API key` button (sheet for key name -> calls `createKey` -> shows one-time `AlertDialog` displaying raw `not_...` key with `Copy` button and `apiKeyCreatedWarning`), plus clean offline/error state with `Retry`.

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/settings/settings_screen_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/settings/ui/settings_screen.dart apps/mobile/test/features/settings/settings_screen_test.dart
git commit -m "feat(mobile): build SettingsScreen with theme, swipe actions, and Agent API keys"
```

---

### Task 3: Wire `/settings` in `app_router.dart` and `ProjectsScreen` header

**Files:**

- Modify: `apps/mobile/lib/core/router/app_router.dart`
- Modify: `apps/mobile/lib/features/projects/ui/projects_screen.dart`
- Modify: `apps/mobile/test/core/router/app_router_test.dart`
- Modify: `apps/mobile/test/features/projects/projects_screen_test.dart`

**Interfaces:**

- Consumes: `SettingsScreen`, `AppRoutes.settings`
- Produces: Root-level `/settings` route accessible from the `ProjectsScreen` header gear icon

- [ ] **Step 1: Wire `/settings` route and update `ProjectsScreen` header button**

- Add root-level `GoRoute(path: AppRoutes.settings, builder: (_, _) => const SettingsScreen())` in `app_router.dart`.
- In `projects_screen.dart`, replace the header `LucideIcons.logOut` button with `LucideIcons.settings` (`semanticLabel: AppStrings.settingsTitle`) pushing `AppRoutes.settings` (sign-out now lives in `SettingsScreen`).
- Update `projects_screen_test.dart` and add router test `'navigates from Projects header settings button to SettingsScreen'` in `app_router_test.dart`.

- [ ] **Step 2: Run tests to verify they pass**

Run: `Push-Location apps/mobile; flutter test test/core/router/app_router_test.dart test/features/projects/projects_screen_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 3: Commit**

```bash
git add apps/mobile/lib/core/router/app_router.dart apps/mobile/lib/features/projects/ui/projects_screen.dart apps/mobile/test/core/router/app_router_test.dart apps/mobile/test/features/projects/projects_screen_test.dart
git commit -m "feat(mobile): wire /settings route from ProjectsScreen header"
```

---

### Task 4: Sample project on first run (`SampleProjectSeeder`)

**Files:**

- Create: `apps/mobile/lib/features/projects/data/sample_project_seeder.dart`
- Modify: `apps/mobile/lib/main.dart`
- Test: `apps/mobile/test/features/projects/sample_project_seeder_test.dart`

**Interfaces:**

- Consumes: `ProjectsRepository`, `TasksRepository`, `NotesRepository`, `FlutterSecureStorage`
- Produces: `class SampleProjectSeeder` with `Future<bool> seedIfFirstRun({required String userId})`

- [ ] **Step 1: Write the failing `SampleProjectSeeder` tests**

Create `apps/mobile/test/features/projects/sample_project_seeder_test.dart`:

- `seeds sample project with tasks, subtasks, and linked Mermaid note on first run when only General exists`
- `does not re-seed on subsequent runs or when user already has custom projects`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/features/projects/sample_project_seeder_test.dart; Pop-Location`
Expected: FAIL (`sample_project_seeder.dart` does not exist).

- [ ] **Step 3: Implement `SampleProjectSeeder` and trigger once after authentication**

- Create `sample_project_seeder.dart`: checks `not_sample_seeded_$userId` in storage; if absent and `projectsRepository.watchProjects(includeArchived: true).first` has no non-inbox projects, creates `"Getting Started"` project, 3 tasks (1 Todo with 2 subtasks, 1 Doing, 1 Done), and 1 linked note (via `createNoteFromTask`) containing a Mermaid flowchart and `[[wiki link]]`, then writes the flag.
- Trigger idempotently from `MainApp` when `authControllerProvider` transitions to `AuthenticatedState` (guarded with `_seededUserIds` set in memory).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/features/projects/sample_project_seeder_test.dart test/main_app_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/projects/data/sample_project_seeder.dart apps/mobile/lib/main.dart apps/mobile/test/features/projects/sample_project_seeder_test.dart
git commit -m "feat(mobile): add idempotent SampleProjectSeeder on first authenticated run"
```

---

### Task 5: Offline banner and retry polish

**Files:**

- Modify: `apps/mobile/lib/core/widgets/not_offline_banner.dart`
- Test: `apps/mobile/test/core/widgets/not_offline_banner_test.dart`

**Interfaces:**

- Consumes: `SyncStatus`, `syncStatusProvider`, `syncEngineProvider`
- Produces: `NotOfflineBanner` showing `Retry` for both `failedCount > 0` and `lastError != null`

- [ ] **Step 1: Write/extend failing `NotOfflineBanner` test**

Create `apps/mobile/test/core/widgets/not_offline_banner_test.dart`:

- `shows Retry button on both failedCount > 0 and lastError != null and hides when healthy`
- `shows offline pending count when offline with pending changes`

- [ ] **Step 2: Run test to verify it fails**

Run: `Push-Location apps/mobile; flutter test test/core/widgets/not_offline_banner_test.dart; Pop-Location`
Expected: FAIL (`Retry` button not shown when `lastError != null` and `failedCount == 0`).

- [ ] **Step 3: Polish `NotOfflineBanner` and `NotSyncStatusBanner`**

- Show `Retry` button when `hasFailedOps || hasLastError` (calling `retryFailed()` when `hasFailedOps`, else `syncNow()`).

- [ ] **Step 4: Run test to verify it passes**

Run: `Push-Location apps/mobile; flutter test test/core/widgets/not_offline_banner_test.dart; Pop-Location`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/widgets/not_offline_banner.dart apps/mobile/test/core/widgets/not_offline_banner_test.dart
git commit -m "fix(mobile): show retry action on all sync error banner states"
```

---

### Task 6: Android release checks, `TASK.md` updates, and full quality gates

**Files:**

- Modify: `apps/mobile/android/app/build.gradle.kts`
- Modify: `apps/mobile/lib/core/storage/storage_providers.dart`
- Modify: `apps/mobile/lib/core/settings/swipe_actions_provider.dart`
- Modify: `apps/mobile/lib/core/settings/theme_mode_provider.dart`
- Modify: `TASK.md`

**Interfaces:**

- Produces: Release-safe Android configuration (`minSdk = 23`, `AndroidOptions(resetOnError: true)`), verified debug APK build, and updated `TASK.md`.

- [ ] **Step 1: Configure `minSdk = 23` and explicit `AndroidOptions`**

- In `apps/mobile/android/app/build.gradle.kts`, set `minSdk = 23` (required by `flutter_secure_storage` v11 Android Keystore).
- Pass `AndroidOptions(resetOnError: true)` to `FlutterSecureStorage` in `storage_providers.dart`, `swipe_actions_provider.dart`, and `theme_mode_provider.dart`.
- Update `TASK.md` ticking off `Flutter UI shell`, `Android release checks`, `Empty states, sample project on first run`, `Offline banner and retry`, `Dark mode, edge-to-edge, back gesture, TalkBack labels, system font scale`, and `Agent badge in the UI` with `2026-12-26`.

- [ ] **Step 2: Run full quality gates and Android debug build**

Run:

```powershell
Push-Location apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug --dart-define=MOBILE_API_BASE_URL=https://not.muzone.my.id
Pop-Location
```

Expected: `0 changed`, `No issues found!`, all tests pass, debug APK builds cleanly.

- [ ] **Step 3: Commit**

```bash
git add apps/mobile/android/app/build.gradle.kts apps/mobile/lib/core/storage/storage_providers.dart apps/mobile/lib/core/settings/ TASK.md
git commit -m "chore(mobile): finalize Android release checks and update TASK.md for MVP"
```
