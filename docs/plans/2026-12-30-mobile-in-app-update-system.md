# Mobile In-App Update System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enable the Flutter Android app to check GitHub Releases for newer stable or beta versions, download the APK in-app with live progress and cancellation, verify SHA-256 integrity, and launch the Android Package Installer natively via MethodChannel — with zero new Flutter dependencies and optional release keystore signing support.

**Architecture:** Native Android capabilities (`getAppVersion`, `canRequestPackageInstalls`, `openUnknownSourcesSettings`, and `installApk` with `FileProvider` and SHA-256 verification) live in `MainActivity.kt` on channel `id.my.muzone.not_mobile/app_update`, mirroring the existing `sensitive_clipboard`, `share`, and `intents` channels. A dedicated unauthenticated `Dio` instance in `AppUpdateRepository` queries `https://api.github.com/repos/muzaaqi/Not/releases?per_page=10` (cached for 12 hours), validates download URLs against the official release origin, and streams APKs into `<cacheDir>/updates/`. State is managed via a `@Riverpod(keepAlive: true)` `AppUpdateController` surfaced in Settings and a non-blocking startup check in `AppShell`.

**Tech Stack:** Flutter, Dart, Riverpod 3 (`@riverpod` codegen), Dio (already installed), `path_provider` (already installed), `flutter_secure_storage` (already installed), `flutter_markdown_plus` (already installed), Kotlin / Android `FileProvider` / `MessageDigest` (`SHA-256`), Gradle (`build.gradle.kts`).

**Spec:** User request: in-app Android update system (Opsi 2: download APK in-app with progress bar + launch Android installer, using Kotlin MethodChannel, optional release keystore configuration, and direct GitHub Releases API with 12-hour cache), governed by `AGENTS.md` (Rules 18-27, 32-34) and `DESIGN.md`.

## Global Constraints

- **Zero new Flutter dependencies:** Reuse existing `dio`, `path_provider`, `flutter_secure_storage`, and `flutter_markdown_plus`; implement version reading, SHA-256 verification, and APK install intent in Kotlin MethodChannel.
- **Strict origin & path security:** Only accept APK download URLs starting with `https://github.com/muzaaqi/Not/releases/download/`; never attach Not API bearer tokens/cookies to GitHub requests; Kotlin `installApk` must canonicalize `filePath` and reject any path outside `cacheDir/updates/`.
- **SHA-256 verification:** When GitHub Releases API exposes `assets[].digest` (`sha256:<hex>`), verify the downloaded APK inside Kotlin `installApk` before launching the installer and abort on mismatch.
- **Signing key hygiene:** Never commit `key.properties`, `*.jks`, or `*.keystore`; fall back to debug signing in `build.gradle.kts` when `key.properties` is absent so local dev/CI builds stay green.
- **Mobile architecture & UI (AGENTS.md Rules 18-25):** Riverpod 3 codegen only (`@riverpod`), no business logic in widgets, theme tokens only (`NotColors`, `NotSpacing`, `NotRadius`), touch targets >= 48 dp, Markdown rendered without raw HTML, en-US strings centralized in `AppStrings` (and included in `AppStrings.allValues`), zero emojis as UI icons.
- **Zero code comments, zero AI attribution, zero emojis:** All code, identifiers, commits, and docs in en-US.

## Review Focus

1. **Path traversal on `installApk` MethodChannel:** Passing a `filePath` containing `..` or pointing outside `cacheDir/updates/` must be rejected in Kotlin with `INVALID_PATH` before resolving `FileProvider`. (Pinned in Task 2)
2. **Untrusted download host / redirect spoof:** A GitHub release payload containing an APK URL outside `https://github.com/muzaaqi/Not/releases/download/` (e.g., `http://` or another host) must be ignored/rejected by `AppUpdateRepository`. (Pinned in Task 3)
3. **SemVer prerelease ordering:** `0.1.0-beta.1 < 0.1.0-beta.2 < 0.1.0-beta.10 < 0.1.0 < 0.2.0-beta.1`, and `includePrereleases = false` must ignore prerelease tags even if newer than current stable. (Pinned in Task 3)
4. **Download cancellation & stale APK cleanup:** Cancelling an in-flight download must abort via `CancelToken`, delete the partial `.apk` file, and return the controller to `available` state cleanly without unhandled exceptions. (Pinned in Task 3 & Task 4)
5. **Missing `REQUEST_INSTALL_PACKAGES` permission flow:** On Android 8+ when `canRequestPackageInstalls()` returns `false`, `downloadAndInstall()` must transition to a permission-required state offering a direct button to `openUnknownSourcesSettings()` instead of crashing or failing silently. (Pinned in Task 4 & Task 5)

## File Structure

- **Modify:** `.gitignore` — ignore `apps/mobile/android/key.properties`, `*.jks`, `*.keystore`.
- **Modify:** `apps/mobile/android/app/build.gradle.kts` — load optional `key.properties` for release signing (fallback to debug).
- **Modify:** `apps/mobile/android/app/src/main/AndroidManifest.xml` — add `REQUEST_INSTALL_PACKAGES` permission and `androidx.core.content.FileProvider` declaration.
- **Create:** `apps/mobile/android/app/src/main/res/xml/file_paths.xml` — expose `<cache-path name="updates" path="updates/" />`.
- **Modify:** `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt` — register `id.my.muzone.not_mobile/app_update` MethodChannel (`getAppVersion`, `canRequestPackageInstalls`, `openUnknownSourcesSettings`, `installApk`).
- **Create:** `apps/mobile/lib/core/platform/app_update_platform.dart` — Dart MethodChannel bridge and testable interface.
- **Create:** `apps/mobile/lib/features/settings/data/app_update_model.dart` — `SemVer`, `InstalledAppVersion`, `AppReleaseInfo`, `AppUpdateState`.
- **Create:** `apps/mobile/lib/features/settings/data/app_update_repository.dart` — GitHub Releases fetcher, URL allowlist, APK downloader with progress/cancellation, and 12h cache storage.
- **Create:** `apps/mobile/lib/features/settings/providers/app_update_providers.dart` — `@riverpod` `appUpdatePlatform`, `appUpdateRepository`, `appUpdateController`.
- **Create:** `apps/mobile/lib/features/settings/ui/app_update_sheet.dart` — bottom sheet showing version diff, release notes, download progress, cancel, permission prompt, and install CTA.
- **Modify:** `apps/mobile/lib/core/strings/app_strings.dart` — add en-US update strings (and append to `allValues`).
- **Modify:** `apps/mobile/lib/features/settings/ui/settings_screen.dart` — add App updates section (current version, Check for updates, Include beta releases toggle).
- **Modify:** `apps/mobile/lib/core/router/app_shell.dart` — trigger non-blocking startup check (`checkForUpdates(force: false)`) and show update prompt when available.
- **Tests:** `apps/mobile/test/features/settings/app_update_repository_test.dart`, `apps/mobile/test/features/settings/app_update_controller_test.dart`, `apps/mobile/test/features/settings/app_update_sheet_test.dart`.

---

### Task 1: Configure Optional Release Keystore Signing and Android FileProvider

**Files:**

- Modify: `.gitignore`
- Modify: `apps/mobile/android/app/build.gradle.kts`
- Modify: `apps/mobile/android/app/src/main/AndroidManifest.xml`
- Create: `apps/mobile/android/app/src/main/res/xml/file_paths.xml`

**Interfaces:**

- Produces:
  - FileProvider authority `${applicationId}.fileprovider` exposing `<cache-path name="updates" path="updates/" />`.
  - Release signing config automatically loaded from `apps/mobile/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) when present, with safe fallback to `debug`.

- [ ] **Step 1: Add keystore files to root `.gitignore`**

Append to `.gitignore`:

- `apps/mobile/android/key.properties`
- `*.jks`
- `*.keystore`

- [ ] **Step 2: Configure optional release signing in `apps/mobile/android/app/build.gradle.kts`**

Import `java.io.FileInputStream` and `java.util.Properties`, load `rootProject.file("key.properties")` if it exists, define `signingConfigs.create("release")` when loaded, and set `buildTypes.release.signingConfig` to `release` if available else `debug`.

- [ ] **Step 3: Add `REQUEST_INSTALL_PACKAGES` and `FileProvider` to AndroidManifest and `file_paths.xml`**

1. Create `apps/mobile/android/app/src/main/res/xml/file_paths.xml` containing `<paths><cache-path name="updates" path="updates/" /></paths>`.
2. In `apps/mobile/android/app/src/main/AndroidManifest.xml`, add `<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />` and `<provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.fileprovider" android:exported="false" android:grantUriPermissions="true">` referencing `@xml/file_paths`.

- [ ] **Step 4: Commit**

```bash
git add .gitignore apps/mobile/android/app/build.gradle.kts apps/mobile/android/app/src/main/AndroidManifest.xml apps/mobile/android/app/src/main/res/xml/file_paths.xml
git commit -m "chore(mobile): configure optional release signing and FileProvider for APK updates"
```

---

### Task 2: Add Kotlin `app_update` MethodChannel and Dart `AppUpdatePlatform` Bridge

**Files:**

- Modify: `apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt`
- Create: `apps/mobile/lib/core/platform/app_update_platform.dart`
- Test: `apps/mobile/test/core/platform/app_update_platform_test.dart`

**Interfaces:**

- Produces:
  - Kotlin MethodChannel `id.my.muzone.not_mobile/app_update` with methods:
    - `getAppVersion` -> `Map<String, Any>` (`versionName`, `versionCode`)
    - `canRequestPackageInstalls` -> `Boolean`
    - `openUnknownSourcesSettings` -> `Boolean`
    - `installApk` (`filePath: String`, `expectedSha256: String?`) -> `Boolean` (errors: `INVALID_ARGS`, `INVALID_PATH`, `FILE_NOT_FOUND`, `CHECKSUM_MISMATCH`, `INSTALL_FAILED`)
  - Dart `AppUpdatePlatform` abstract interface + `MethodChannelAppUpdatePlatform` implementation.

- [ ] **Step 1: Write failing unit tests for `MethodChannelAppUpdatePlatform`**

Create `apps/mobile/test/core/platform/app_update_platform_test.dart` using `TestDefaultBinaryMessengerBinding` to assert:

1. `getAppVersion()` parses `versionName` and `versionCode` from channel response.
2. `canRequestPackageInstalls()` returns `true`/`false` from channel response.
3. `installApk(filePath: ..., expectedSha256: ...)` forwards arguments and maps `PlatformException(code: 'CHECKSUM_MISMATCH')` to `AppUpdateInstallException(reason: AppUpdateInstallFailure.checksumMismatch)` and `PlatformException(code: 'INVALID_PATH')` to `AppUpdateInstallException(reason: AppUpdateInstallFailure.invalidPath)`.

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/core/platform/app_update_platform_test.dart`
Expected: FAIL because `app_update_platform.dart` does not exist yet.

- [ ] **Step 3: Implement `MainActivity.kt` channel handler and `app_update_platform.dart`**

1. In `MainActivity.kt`, add `APP_UPDATE_CHANNEL = "id.my.muzone.not_mobile/app_update"` handler:
   - `getAppVersion`: read `packageManager.getPackageInfo(packageName, 0)` (using `PackageInfoFlags.of(0)` on API 33+ and `longVersionCode` on API 28+).
   - `canRequestPackageInstalls`: `Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()`.
   - `openUnknownSourcesSettings`: start `Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))` on API 26+.
   - `installApk`: canonicalize `File(filePath)` and `File(cacheDir, "updates")`, reject if `!canonicalFile.path.startsWith(canonicalUpdatesDir.path + File.separator)` (`INVALID_PATH`), reject if `!canonicalFile.isFile` (`FILE_NOT_FOUND`), compute lowercase hex SHA-256 via `MessageDigest.getInstance("SHA-256")` when `expectedSha256` is non-blank and reject with `CHECKSUM_MISMATCH` if unequal, resolve `FileProvider.getUriForFile(this, "$packageName.fileprovider", canonicalFile)`, and launch `Intent(Intent.ACTION_VIEW)` with `setDataAndType(uri, "application/vnd.android.package-archive")` and `FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK`.
2. Create `apps/mobile/lib/core/platform/app_update_platform.dart` implementing `AppUpdatePlatform`, `MethodChannelAppUpdatePlatform`, `InstalledAppVersion`, `AppUpdateInstallFailure`, and `AppUpdateInstallException`.

- [ ] **Step 4: Run test to verify pass**

Run: `cd apps/mobile; flutter test test/core/platform/app_update_platform_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/android/app/src/main/kotlin/id/my/muzone/not_mobile/MainActivity.kt apps/mobile/lib/core/platform/app_update_platform.dart apps/mobile/test/core/platform/app_update_platform_test.dart
git commit -m "feat(mobile): add Android app_update MethodChannel with SHA-256 verification"
```

---

### Task 3: Implement SemVer, Release Models, and `AppUpdateRepository`

**Files:**

- Create: `apps/mobile/lib/features/settings/data/app_update_model.dart`
- Create: `apps/mobile/lib/features/settings/data/app_update_repository.dart`
- Test: `apps/mobile/test/features/settings/app_update_repository_test.dart`

**Interfaces:**

- Consumes: `InstalledAppVersion` from `app_update_platform.dart`.
- Produces:
  - `SemVer.tryParse(String raw)` and `compareTo(SemVer other)` (handles leading `v`, `+build` metadata, numeric prerelease identifiers `beta.2 < beta.10`, and `prerelease < stable`).
  - `AppReleaseInfo` (`tagName`, `version`, `name`, `notes`, `downloadUrl`, `sha256`, `sizeBytes`, `isPrerelease`, `publishedAt`).
  - `AppUpdateRepository` with `fetchLatestRelease({ required bool includePrereleases })`, `downloadApk({ required AppReleaseInfo release, required void Function(int received, int total) onProgress, CancelToken? cancelToken })`, `readLastCheckedAt()`, `writeLastCheckedAt(DateTime)`, `readIncludePrereleases()`, `writeIncludePrereleases(bool)`, `readDismissedTag()`, `writeDismissedTag(String?)`.

- [ ] **Step 1: Write failing tests for SemVer and `AppUpdateRepository`**

Create `apps/mobile/test/features/settings/app_update_repository_test.dart` asserting:

1. `SemVer` ordering: `0.1.0-beta.1 < 0.1.0-beta.2 < 0.1.0-beta.10 < 0.1.0 < 0.2.0-beta.1`, and `v0.1.0+5` parses cleanly.
2. `fetchLatestRelease(includePrereleases: false)` skips draft and prerelease entries and picks the highest valid `.apk` release.
3. `fetchLatestRelease(includePrereleases: true)` selects `v0.1.0-beta.2` over `v0.1.0-beta.1` and extracts `sha256` from `digest: "sha256:abcd..."`.
4. `fetchLatestRelease` ignores assets whose `browser_download_url` does not start with `https://github.com/muzaaqi/Not/releases/download/`.
5. `downloadApk` cleans stale `.apk` files in `<tempDir>/updates/`, writes to `<tempDir>/updates/not-update-<sanitizedTag>.apk`, and removes partial files when `CancelToken` cancels mid-download.

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/features/settings/app_update_repository_test.dart`
Expected: FAIL because model and repository files do not exist yet.

- [ ] **Step 3: Implement `app_update_model.dart` and `app_update_repository.dart`**

1. `app_update_model.dart`: immutable `SemVer`, `AppReleaseInfo`, `AppUpdatePhase` (`idle`, `checking`, `upToDate`, `available`, `downloading`, `permissionRequired`, `installing`, `error`), and `AppUpdateState`.
2. `app_update_repository.dart`:
   - Uses a standalone `Dio` (base headers `Accept: application/vnd.github+json`, no Not auth interceptors) injectable for tests.
   - Enforces `allowedDownloadPrefix = 'https://github.com/muzaaqi/Not/releases/download/'`.
   - Uses injectable `Directory Function()` for updates cache dir (defaulting to `getTemporaryDirectory()` -> `updates/`).
   - Stores preference/cache keys (`not_update_last_checked_at`, `not_update_include_prereleases`, `not_update_dismissed_tag`) via injectable `FlutterSecureStorage` wrapper.

- [ ] **Step 4: Run test to verify pass**

Run: `cd apps/mobile; flutter test test/features/settings/app_update_repository_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/settings/data/app_update_model.dart apps/mobile/lib/features/settings/data/app_update_repository.dart apps/mobile/test/features/settings/app_update_repository_test.dart
git commit -m "feat(mobile): add SemVer parser and GitHub Releases AppUpdateRepository"
```

---

### Task 4: Implement `AppUpdateController` Riverpod Provider

**Files:**

- Create: `apps/mobile/lib/features/settings/providers/app_update_providers.dart`
- Test: `apps/mobile/test/features/settings/app_update_controller_test.dart`

**Interfaces:**

- Consumes: `AppUpdatePlatform`, `AppUpdateRepository`, `AppUpdateState`.
- Produces: `appUpdatePlatformProvider`, `appUpdateRepositoryProvider`, `appUpdateControllerProvider` with methods `checkForUpdates({ bool force = false })`, `setIncludePrereleases(bool enabled)`, `dismissCurrentRelease()`, `downloadAndInstall()`, `cancelDownload()`, `openPermissionSettings()`.

- [ ] **Step 1: Write failing tests for `AppUpdateController`**

Create `apps/mobile/test/features/settings/app_update_controller_test.dart` using `ProviderContainer` with mocked `AppUpdatePlatform` and `AppUpdateRepository` asserting:

1. Auto-check (`force: false`) skips network call when `lastCheckedAt` is less than 12 hours ago; manual check (`force: true`) always queries GitHub.
2. Auto-check suppresses prompt when `latest.tagName == dismissedTag`; manual check still surfaces `available`.
3. `downloadAndInstall()` transitions to `permissionRequired` when `canRequestPackageInstalls()` returns `false`, without downloading.
4. `downloadAndInstall()` streams progress (`downloading`), calls `installApk(filePath: ..., expectedSha256: ...)` (`installing`), and handles `cancelDownload()` by returning to `available`.
5. `CHECKSUM_MISMATCH` transitions state to `error` with a clear user-facing error message.

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/features/settings/app_update_controller_test.dart`
Expected: FAIL because `app_update_providers.dart` does not exist yet.

- [ ] **Step 3: Implement `app_update_providers.dart` and run `mise run mobile:gen`**

Implement `@Riverpod(keepAlive: true)` providers in `apps/mobile/lib/features/settings/providers/app_update_providers.dart`, run `mise run mobile:gen` to generate `app_update_providers.g.dart` (not committed).

- [ ] **Step 4: Run test to verify pass**

Run: `cd apps/mobile; flutter test test/features/settings/app_update_controller_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/settings/providers/app_update_providers.dart apps/mobile/test/features/settings/app_update_controller_test.dart
git commit -m "feat(mobile): add AppUpdateController Riverpod provider"
```

---

### Task 5: Build Update Sheet UI, Settings Section, and Startup Check in `AppShell`

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Create: `apps/mobile/lib/features/settings/ui/app_update_sheet.dart`
- Modify: `apps/mobile/lib/features/settings/ui/settings_screen.dart`
- Modify: `apps/mobile/lib/core/router/app_shell.dart`
- Test: `apps/mobile/test/features/settings/app_update_sheet_test.dart`

**Interfaces:**

- Consumes: `appUpdateControllerProvider`, `AppUpdateState`, `AppStrings`, `NotButton`, `NotCard`, `NotColors`, `NotSpacing`, `NotRadius`.
- Produces: `showAppUpdateSheet(BuildContext context)` modal sheet, **App updates** section in `SettingsScreen`, and non-blocking startup check in `AppShell`.

- [ ] **Step 1: Add en-US update copy to `AppStrings` (and `allValues`)**

Add strings in `apps/mobile/lib/core/strings/app_strings.dart` (and append every new constant to `allValues`):

- `appUpdatesSection = 'App updates'`
- `appVersionLabel = 'Version'`
- `checkForUpdates = 'Check for updates'`
- `checkingForUpdates = 'Checking for updates...'`
- `includeBetaReleases = 'Include beta releases'`
- `includeBetaReleasesSubtitle = 'Get early pre-release builds from GitHub.'`
- `updateAvailableTitle = 'Update available'`
- `appUpToDate = 'You are on the latest version.'`
- `downloadAndInstall = 'Download and install'`
- `downloadingUpdate = 'Downloading update...'`
- `installingUpdate = 'Opening installer...'`
- `installPermissionTitle = 'Allow app installs'`
- `installPermissionBody = 'Enable Install unknown apps for Not in Android settings, then try again.'`
- `openAndroidSettings = 'Open settings'`
- `updateChecksumFailed = 'Downloaded file failed integrity verification.'`
- `updateCheckFailed = 'Could not check for updates right now.'`
- `updateDownloadFailed = 'Could not download the update.'`
- `later = 'Later'`

- [ ] **Step 2: Write failing widget tests for `AppUpdateSheet`**

Create `apps/mobile/test/features/settings/app_update_sheet_test.dart` testing:

1. `available` state renders current vs latest version, Markdown release notes (no raw HTML), **Download and install**, and **Later** buttons.
2. `downloading` state renders progress bar, percentage text, and **Cancel** button.
3. `permissionRequired` state renders explanation and **Open settings** button.
4. `error` state renders error message and **Retry** button.
5. Renders cleanly without overflow at `360x800` in Light and Dark at `1.3x` text scale.

- [ ] **Step 3: Run widget test to verify failure**

Run: `cd apps/mobile; flutter test test/features/settings/app_update_sheet_test.dart`
Expected: FAIL because `app_update_sheet.dart` does not exist yet.

- [ ] **Step 4: Implement `app_update_sheet.dart`, wire into `settings_screen.dart` and `app_shell.dart`**

1. Create `apps/mobile/lib/features/settings/ui/app_update_sheet.dart` using `NotSpacing`, `NotRadius`, `NotButton`, `LinearProgressIndicator`, and `MarkdownBody` (strict CommonMark/GFM, no raw HTML).
2. In `apps/mobile/lib/features/settings/ui/settings_screen.dart`, add an **App updates** section showing the installed version, a **Check for updates** button (opens `showAppUpdateSheet` when an update is found, or shows a floating SnackBar when up-to-date or on error), and an **Include beta releases** switch.
3. In `apps/mobile/lib/core/router/app_shell.dart`, trigger `ref.read(appUpdateControllerProvider.notifier).checkForUpdates(force: false)` once in `initState` post-frame callback and open `showAppUpdateSheet(context)` if a newer undismissed release is returned while `mounted`.

- [ ] **Step 5: Run settings & update widget tests**

Run: `cd apps/mobile; flutter test test/features/settings/`
Expected: PASS (all existing settings tests + new update tests pass).

- [ ] **Step 6: Commit**

```bash
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/settings/ui/app_update_sheet.dart apps/mobile/lib/features/settings/ui/settings_screen.dart apps/mobile/lib/core/router/app_shell.dart apps/mobile/test/features/settings/app_update_sheet_test.dart
git commit -m "feat(mobile): add in-app update sheet, Settings section, and startup check"
```

---

### Task 6: Final Verification and Android Debug Build Gate

**Files:**

- Verify all modified files on the feature branch.

- [ ] **Step 1: Format Dart files and run analyzer on touched files**

Run:

- `cd apps/mobile; dart format lib/ test/`
- `cd apps/mobile; flutter analyze lib/core/platform/app_update_platform.dart lib/core/router/app_shell.dart lib/core/strings/app_strings.dart lib/features/settings/`
  Expected: Exit 0 (`No issues found!`).

- [ ] **Step 2: Run unit & widget tests**

Run: `cd apps/mobile; flutter test test/core/platform/ test/features/settings/`
Expected: All tests pass.

- [ ] **Step 3: Build Android debug APK to verify Gradle, `FileProvider`, and Kotlin `MainActivity.kt`**

Run: `cd apps/mobile; flutter build apk --debug`
Expected: `Built build/app/outputs/flutter-apk/app-debug.apk` with exit 0.

- [ ] **Step 4: Run repo lint**

Run: `mise run lint`
Expected: Exit 0.
