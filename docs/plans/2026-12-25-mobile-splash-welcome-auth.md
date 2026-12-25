# Mobile Splash Screen, App Shell, and Welcome/Sign-In Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the first-launch mobile experience in `apps/mobile` following the exact order a user opens the app: Android 12+ and legacy Native Splash Screen using the Ribbon Fold mark, a zero-flicker Flutter bootstrap splash transition, a 3-slide Welcome + sticky Google Sign-In screen, `go_router` auth guard and `AppShell` with `NotFloatingNav`, and `main.dart` wiring to `NotTheme`.

**Architecture:** Native Android splash resources (`values-v31/styles.xml`, `values-night-v31/styles.xml`, `launch_background.xml`, and Ribbon Fold vector drawables) cover cold start with zero extra pub dependencies. Inside Flutter, `appRouterProvider` keeps a single `GoRouter` instance driven by a lightweight `ChangeNotifier` refresh listenable observing `authControllerProvider` so session restoration (`/splash` -> `/welcome` or `/projects`), sign-in, sign-out, and 401 expiry redirect cleanly without rebuilding the navigator. The Welcome screen pairs a 3-slide feature highlight `PageView` (Projects & Boards, Linked Notes & Diagrams, Humans & AI Agents) with a persistent bottom `Sign in with Google` CTA so returning users never have to swipe before signing in.

**Tech Stack:** Flutter (`package:material_ui/material_ui.dart`), `flutter_riverpod` + `riverpod_annotation` (`@riverpod` codegen), `go_router: ^18.2.1`, `lucide_icons_flutter: ^4.0.5`, `NotTheme` + `NotColors` + `lib/core/widgets/widgets.dart`, Android Vector Drawables, `flutter_test`.

**Spec:** [DESIGN.md](../../DESIGN.md) (§1–§8), [AGENTS.md](../../AGENTS.md) (§7 rules 18–27), [PRODUCT.md](../../PRODUCT.md) (auth & offline-first requirements), and [assets/brand/](../../assets/brand/) (Ribbon Fold master SVGs).

## Global Constraints

- **Import `package:material_ui/material_ui.dart`** (never deprecated `package:flutter/material.dart`) across all new Dart files and tests.
- **No hardcoded colors or ad hoc text styles inside widgets:** Every widget reads `context.colorScheme`, `context.notColors`, and `context.textTheme` (AGENTS.md rule 20).
- **Single typeface (`PlusJakartaSans` 400–700)** bundled offline; zero emojis as interface icons (`LucideIcons.*` only).
- **Offline-first startup:** Reading local session state never blocks on network calls; cached authenticated sessions route straight to `/projects`.
- **Copy hygiene and zero comments:** All UI copy lives in `AppStrings` (en-US, no ampersands, no em dashes, no emojis, registered in `AppStrings.allValues`). Zero code comments in hand-authored Dart files.
- **Minimum touch target `48 dp`**, **reduce-motion compliance** (`MediaQuery.disableAnimationsOf(context)`), and **equal Light/Dark + `360 px` `1.3x` text scale** resilience.
- **Never commit `*.g.dart` or `*.freezed.dart`** (generate with `mise run mobile:gen`).

## Review Focus

1. **Offline cold start & zero-stuck `/splash` redirect:** While `authControllerProvider` is loading, router stays on `/splash`; once resolved, cached `AuthenticatedState` routes immediately to `/projects` and `UnauthenticatedState` or `AsyncError` routes to `/welcome` without leaving the user stuck on splash. -> Tested in Task 4.
2. **Sign-in error & cancellation hygiene:** Auth errors (user cancellation, `ApiError`, or unexpected exceptions) display friendly `AppStrings` messages (never raw stack traces or `Exception:` strings) and re-enable the sign-in button for immediate retry. -> Tested in Task 3.
3. **Double-tap protection during sign-in:** When `authControllerProvider` is `AsyncLoading`, the sticky `Sign in with Google` button enters `isLoading: true` and ignores additional taps so duplicate OAuth flows cannot start. -> Tested in Task 3.
4. **Narrow `360 px` + `1.3x` text scale across all 3 Welcome slides and `AppShell` (Light & Dark):** Swiping through all 3 slides on `360 x 800` at `TextScaler.linear(1.3)` must never throw `RenderFlex overflowed`, and the sticky `Sign in with Google` CTA remains visible and tappable on every slide. -> Tested in Task 3 and Task 5.
5. **Single `GoRouter` instance & reduce-motion compliance:** Auth state transitions must trigger `GoRouter.redirect` via `refreshListenable` without recreating the `GoRouter` instance, and `WelcomeSignInScreen` / `SplashScreen` must collapse page transitions and animations when `MediaQuery.disableAnimationsOf(context)` is true. -> Tested in Task 2, Task 3, and Task 4.

---

## File Structure Map

```
apps/mobile/
├── android/app/src/main/
│   ├── AndroidManifest.xml                                 (modify: label="Not", add INTERNET permission)
│   └── res/
│       ├── drawable/
│       │   ├── ic_splash_logo.xml                          (create: Ribbon Fold light vector for splash)
│       │   └── launch_background.xml                       (modify: #F8FAFD + centered ic_splash_logo)
│       ├── drawable-night/
│       │   ├── ic_splash_logo.xml                          (create: Ribbon Fold dark vector for splash)
│       │   └── launch_background.xml                       (create: #0A1018 + centered ic_splash_logo)
│       ├── drawable-v21/
│       │   └── launch_background.xml                       (modify: #F8FAFD + centered ic_splash_logo)
│       ├── values-v31/
│       │   └── styles.xml                                  (create: Android 12+ Light SplashScreen API theme)
│       └── values-night-v31/
│           └── styles.xml                                  (create: Android 12+ Dark SplashScreen API theme)
├── lib/
│   ├── main.dart                                           (modify: MaterialApp.router + NotTheme + connectivity auto-sync)
│   ├── core/
│   │   ├── strings/
│   │   │   └── app_strings.dart                            (modify: add Welcome slide titles, bodies, and a11y strings)
│   │   ├── widgets/
│   │   │   ├── not_brand_mark.dart                         (create: Ribbon Fold CustomPainter widget)
│   │   │   └── widgets.dart                                (modify: export not_brand_mark.dart)
│   │   └── router/
│   │       ├── app_routes.dart                             (create: typed route path constants)
│   │       ├── app_shell.dart                              (create: Scaffold + NotSyncStatusBanner + NotFloatingNav)
│   │       └── app_router.dart                             (create: @riverpod GoRouter + AuthRedirectNotifier)
│   └── features/
│       └── auth/
│           └── ui/
│               ├── splash_screen.dart                      (create: bootstrap splash matching native Android splash)
│               └── welcome_sign_in_screen.dart             (create: 3-slide highlight pager + sticky Google Sign-In)
└── test/
    ├── core/
    │   ├── branding/
    │   │   └── android_splash_config_test.dart             (create: verify Android manifest + v31/legacy splash XML)
    │   └── router/
    │       └── app_router_test.dart                        (create: auth redirect & shell navigation tests)
    ├── features/
    │   └── auth/
    │       ├── splash_and_brand_mark_test.dart             (create: NotBrandMark + SplashScreen widget tests)
    │       └── welcome_sign_in_screen_test.dart            (create: 3-slide pager, sticky CTA, errors, 360px 1.3x)
    └── main_app_test.dart                                  (create: MainApp theme, router, and reconnect sync smoke test)
```

---

### Task 1: Android Native Splash Screen (API 31+ & Legacy) and Manifest Polish

**Files:**

- Modify: `apps/mobile/android/app/src/main/AndroidManifest.xml`
- Create: `apps/mobile/android/app/src/main/res/drawable/ic_splash_logo.xml`
- Create: `apps/mobile/android/app/src/main/res/drawable-night/ic_splash_logo.xml`
- Modify: `apps/mobile/android/app/src/main/res/drawable/launch_background.xml`
- Create: `apps/mobile/android/app/src/main/res/drawable-night/launch_background.xml`
- Modify: `apps/mobile/android/app/src/main/res/drawable-v21/launch_background.xml`
- Create: `apps/mobile/android/app/src/main/res/values-v31/styles.xml`
- Create: `apps/mobile/android/app/src/main/res/values-night-v31/styles.xml`
- Test: `apps/mobile/test/core/branding/android_splash_config_test.dart`

**Interfaces:**

- Produces: Native Android Light (`#F8FAFD`) and Dark (`#0A1018`) splash themes displaying the centered Ribbon Fold vector mark (`ic_splash_logo`), plus `android:label="Not"` and `android.permission.INTERNET` in `AndroidManifest.xml`.

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/branding/android_splash_config_test.dart`**

Read the XML files under `android/app/src/main/` and assert:

- `AndroidManifest.xml` declares `android:label="Not"`, `android:allowBackup="false"`, and `android.permission.INTERNET`.
- `values-v31/styles.xml` sets `android:windowSplashScreenBackground` to `#F8FAFD` and `android:windowSplashScreenAnimatedIcon` to `@drawable/ic_splash_logo`.
- `values-night-v31/styles.xml` sets `android:windowSplashScreenBackground` to `#0A1018` and `android:windowSplashScreenAnimatedIcon` to `@drawable/ic_splash_logo`.
- `drawable/ic_splash_logo.xml` and `drawable-night/ic_splash_logo.xml` exist and contain the Ribbon Fold vector paths (`#3A5A8C` light, `#C8D3EA` dark).
- `drawable/launch_background.xml` and `drawable-night/launch_background.xml` reference `@drawable/ic_splash_logo`.

- [ ] **Step 2: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/core/branding/android_splash_config_test.dart`
Expected: FAIL because `values-v31/styles.xml`, `ic_splash_logo.xml`, and updated manifest values do not exist yet.

- [ ] **Step 3: Implement the Android manifest and splash XML resources**

Update `AndroidManifest.xml` (`android:label="Not"` and `<uses-permission android:name="android.permission.INTERNET" />`). Create `ic_splash_logo.xml` (`288dp x 288dp` viewport with Ribbon Fold scaled cleanly inside the central `160dp` Android 12 safe circle) for light (`#3A5A8C` + `#5D7CAE` `fillAlpha="0.88"`) and night (`#C8D3EA` + `#879FCB` `fillAlpha="0.88"`). Configure `values-v31/styles.xml`, `values-night-v31/styles.xml`, and `launch_background.xml` (light + night + v21).

- [ ] **Step 4: Run test to verify it passes**

Run in `apps/mobile`: `dart format --output=none --set-exit-if-changed lib test; flutter test test/core/branding/android_splash_config_test.dart; flutter analyze`
Expected: PASS, 0 analyzer issues.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/android/app/src/main apps/mobile/test/core/branding/android_splash_config_test.dart
git commit -m "feat(mobile): configure Android 12+ and legacy native Ribbon Fold splash screen"
```

---

### Task 2: `NotBrandMark` Widget and `SplashScreen` Bootstrap View

**Files:**

- Create: `apps/mobile/lib/core/widgets/not_brand_mark.dart`
- Modify: `apps/mobile/lib/core/widgets/widgets.dart`
- Create: `apps/mobile/lib/features/auth/ui/splash_screen.dart`
- Test: `apps/mobile/test/features/auth/splash_and_brand_mark_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `AppStrings`.
- Produces:
  - `class NotBrandMark extends StatelessWidget` (`size = 48`, `withBackground = false`, `semanticLabel`) rendering the exact Ribbon Fold vector via `CustomPainter` using `context.colorScheme` / `context.notColors`.
  - `class SplashScreen extends StatelessWidget` rendering a centered `NotBrandMark(size: 72)` on `context.colorScheme.surface` with `Semantics(label: AppStrings.appName)` and a subtle reduced-motion-safe layout matching the native Android splash.

- [ ] **Step 1: Write the failing test `apps/mobile/test/features/auth/splash_and_brand_mark_test.dart`**

Assert:

- `NotBrandMark` renders `CustomPaint` at the requested `size` in both `withBackground: false` and `withBackground: true` across Light and Dark themes, and exposes `semanticLabel` when provided.
- `SplashScreen` renders centered `NotBrandMark` on `scaffoldBackgroundColor` in both Light and Dark themes and at `360 x 800`, `TextScaler.linear(1.3)`, `disableAnimations: true` with zero layout exceptions.

- [ ] **Step 2: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/features/auth/splash_and_brand_mark_test.dart`
Expected: FAIL because `not_brand_mark.dart` and `splash_screen.dart` do not exist.

- [ ] **Step 3: Implement `not_brand_mark.dart`, export in `widgets.dart`, and implement `splash_screen.dart`**

Use `CustomPainter` drawing the exact Ribbon Fold geometry scaled proportionally from the `1024 x 1024` coordinate space (`rect` pillars + folded cubic diagonal path with `0.88` opacity). When `withBackground: true`, paint a `22%` rounded square in `scheme.primary` with `scheme.onPrimary` pillars and `notColors.primarySoft` (Light) / `scheme.primaryContainer` (Dark) ribbon; when `withBackground: false`, paint `scheme.primary` pillars with `scheme.primary.withValues(alpha: 0.72)` ribbon.

- [ ] **Step 4: Run test to verify it passes**

Run in `apps/mobile`: `dart format --output=none --set-exit-if-changed lib test; flutter test test/features/auth/splash_and_brand_mark_test.dart; flutter analyze`
Expected: PASS, 0 analyzer issues.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/widgets/not_brand_mark.dart apps/mobile/lib/core/widgets/widgets.dart apps/mobile/lib/features/auth/ui/splash_screen.dart apps/mobile/test/features/auth/splash_and_brand_mark_test.dart
git commit -m "feat(mobile): add NotBrandMark Ribbon Fold painter and bootstrap SplashScreen"
```

---

### Task 3: Welcome + Sign-In Screen (3-Slide Highlight Pager + Sticky Google Sign-In)

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart`
- Create: `apps/mobile/lib/features/auth/ui/welcome_sign_in_screen.dart`
- Test: `apps/mobile/test/features/auth/welcome_sign_in_screen_test.dart`

**Interfaces:**

- Consumes: `lib/core/theme/theme.dart`, `lib/core/widgets/widgets.dart`, `AppStrings`, `authControllerProvider`, `ApiError`, `lucide_icons_flutter`.
- Produces:
  - New `AppStrings` constants (all added to `AppStrings.allValues`, zero ampersands, zero em dashes, zero emojis):
    - `welcomeSlide1Title`, `welcomeSlide1Body` (Projects and boards)
    - `welcomeSlide2Title`, `welcomeSlide2Body` (Linked notes and diagrams)
    - `welcomeSlide3Title`, `welcomeSlide3Body` (Built for humans and agents)
    - `welcomeSlideIndicatorLabel` (or concise semantic slide labels)
    - `welcomeSignInHint` (short privacy/sync line below button, e.g. `Syncs across devices. Works offline first.`)
  - `class WelcomeSignInScreen extends ConsumerStatefulWidget`

- [ ] **Step 1: Write the failing test `apps/mobile/test/features/auth/welcome_sign_in_screen_test.dart`**

Test:

- Renders `NotBrandMark`, slide 1 title/body, 3 dot indicators, and the sticky `AppStrings.signInWithGoogle` button immediately on load.
- Swiping left advances to slide 2 (`welcomeSlide2Title`) and slide 3 (`welcomeSlide3Title`), while `AppStrings.signInWithGoogle` stays visible and tappable on every slide (Review Focus #4).
- Tapping `Sign in with Google` invokes `AuthController.signInWithGoogle()`.
- While `authControllerProvider` is `AsyncLoading`, `NotButton` displays `CircularProgressIndicator` and ignores duplicate taps (Review Focus #3).
- When `authControllerProvider` holds an `AsyncError` (`ApiError`, cancellation error, or generic `Exception`), the screen displays a friendly `AppStrings` message (never raw `Exception:` text) and allows tapping `Sign in with Google` again (Review Focus #2).
- Renders cleanly in Light and Dark themes on `360 x 800` at `TextScaler.linear(1.3)` and with `disableAnimations: true` across all 3 slides with zero `FlutterError` overflows (Review Focus #4, #5).

- [ ] **Step 2: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/features/auth/welcome_sign_in_screen_test.dart`
Expected: FAIL because `welcome_sign_in_screen.dart` and new `AppStrings` keys do not exist.

- [ ] **Step 3: Update `app_strings.dart` and implement `welcome_sign_in_screen.dart`**

Design the 3 slide visuals using our own `NotCard`, `NotBadge`, `NotProgressBar`, and `LucideIcons` (mini real-UI previews of a project card, a linked note + Mermaid block card, and an agent-attributed task card — zero generic AI stock illustrations). Keep the `PageView` scrollable vertically inside each slide (`SingleChildScrollView`) so `360 px` at `1.3x` never overflows. Map `AsyncError` cleanly: if `error is ApiError` show `error.message`, if cancellation show `AppStrings.signInCancelled`, else show `AppStrings.signInFailed`. Respect `MediaQuery.disableAnimationsOf(context)` when tapping dot indicators (`jumpToPage` vs `animateToPage`).

- [ ] **Step 4: Run test to verify it passes**

Run in `apps/mobile`: `dart format --output=none --set-exit-if-changed lib test; flutter test test/core/strings test/features/auth/welcome_sign_in_screen_test.dart; flutter analyze`
Expected: PASS, 0 analyzer issues.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/features/auth/ui/welcome_sign_in_screen.dart apps/mobile/test/features/auth/welcome_sign_in_screen_test.dart
git commit -m "feat(mobile): add 3-slide WelcomeSignInScreen with sticky Google Sign-In"
```

---

### Task 4: `go_router` Auth Redirect Guard and `AppShell`

**Files:**

- Create: `apps/mobile/lib/core/router/app_routes.dart`
- Create: `apps/mobile/lib/core/router/app_shell.dart`
- Create: `apps/mobile/lib/core/router/app_router.dart`
- Test: `apps/mobile/test/core/router/app_router_test.dart`

**Interfaces:**

- Consumes: `authControllerProvider`, `AuthState`, `SplashScreen`, `WelcomeSignInScreen`, `NotFloatingNav`, `NotSyncStatusBanner`, `AppStrings`, `go_router`.
- Produces:
  - `abstract final class AppRoutes` (`splash = '/splash'`, `welcome = '/welcome'`, `projects = '/projects'`, `active = '/active'`, `notes = '/notes'`, `settings = '/settings'`)
  - `class AppShell extends StatelessWidget` (`navigationShell`, `onAddPressed`)
  - `@Riverpod(keepAlive: true) GoRouter appRouter(Ref ref)`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/router/app_router_test.dart`**

Test:

- When `authControllerProvider` is loading, initial navigation stays on `/splash` (`SplashScreen`).
- When `authControllerProvider` resolves to `UnauthenticatedState` or `AsyncError`, router redirects to `/welcome` (`WelcomeSignInScreen`) and blocks direct navigation to `/projects` (Review Focus #1).
- When `authControllerProvider` resolves to `AuthenticatedState` (including `isOfflineSession: true`), router redirects from `/splash` or `/welcome` to `/projects` inside `AppShell` with `NotFloatingNav` (Review Focus #1).
- Transitioning from `AuthenticatedState` to `UnauthenticatedState` (sign-out or 401 expiry) redirects to `/welcome` while keeping the **same `GoRouter` instance** (Review Focus #5).
- Tapping `Active` and `Notes` in `NotFloatingNav` switches the active branch inside `AppShell`.

- [ ] **Step 2: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/core/router/app_router_test.dart`
Expected: FAIL because `lib/core/router/` files do not exist.

- [ ] **Step 3: Implement `app_routes.dart`, `app_shell.dart`, and `app_router.dart`, then run `mise run mobile:gen`**

Use a private `_AuthRouterRefreshNotifier extends ChangeNotifier` created inside `appRouter(Ref ref)` with `ref.listen(authControllerProvider, (_, _) => notifier.notify())` and `ref.onDispose(notifier.dispose)` so `appRouterProvider` never rebuilds `GoRouter` on auth changes. Wire `StatefulShellRoute.indexedStack` for `Projects`, `Active`, and `Notes` using clean placeholder `Scaffold`/`NotEmptyState` bodies until each feature screen PR lands. Run `mise run mobile:gen` from repo root to generate `app_router.g.dart`.

- [ ] **Step 4: Run test to verify it passes**

Run in `apps/mobile`: `dart format --output=none --set-exit-if-changed lib test; flutter test test/core/router/app_router_test.dart; flutter analyze`
Expected: PASS, 0 analyzer issues.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/router apps/mobile/test/core/router/app_router_test.dart
git commit -m "feat(mobile): add go_router auth redirect guard and AppShell with NotFloatingNav"
```

---

### Task 5: Wire `main.dart` to `MaterialApp.router`, `NotTheme`, and Reconnect Auto-Sync

**Files:**

- Modify: `apps/mobile/lib/main.dart`
- Test: `apps/mobile/test/main_app_test.dart`

**Interfaces:**

- Consumes: `NotTheme`, `appRouterProvider`, `authControllerProvider`, `connectivityStatusProvider`, `syncEngineProvider`, `AppStrings`.
- Produces: Production `MainApp extends ConsumerWidget` bootstrapped inside `ProviderScope`.

- [ ] **Step 1: Write the failing test `apps/mobile/test/main_app_test.dart`**

Test:

- Pumping `ProviderScope(overrides: [...], child: const MainApp())` attaches `NotTheme.light()` and `NotTheme.dark()` (`ThemeMode.system`), sets `title: AppStrings.appName`, and shows `WelcomeSignInScreen` when unauthenticated or `AppShell` when authenticated.
- When connectivity transitions from offline (`false`) to online (`true`) while authenticated, `syncEngineProvider.syncNow()` is triggered once; when unauthenticated, it is not triggered.

- [ ] **Step 2: Run test to verify it fails**

Run in `apps/mobile`: `flutter test test/main_app_test.dart`
Expected: FAIL because `main.dart` still renders the starter `Hello World!` widget.

- [ ] **Step 3: Implement `apps/mobile/lib/main.dart`**

Replace starter `MainApp` with `ConsumerWidget` reading `appRouterProvider`, configuring `MaterialApp.router` with `NotTheme.light()`, `NotTheme.dark()`, `ThemeMode.system`, `debugShowCheckedModeBanner: false`, and a `ref.listen<AsyncValue<bool>>(connectivityStatusProvider, ...)` that calls `ref.read(syncEngineProvider).syncNow()` on offline-to-online transitions only when `authControllerProvider.value is AuthenticatedState`.

- [ ] **Step 4: Run full mobile quality gates**

Run in `apps/mobile`:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter test
flutter analyze
```
Expected: All existing 79 tests + all new splash/welcome/router/main tests PASS, `flutter analyze` zero issues, `dart format` zero changes, and `git status` confirms zero tracked `*.g.dart` or `*.freezed.dart` files.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/main.dart apps/mobile/test/main_app_test.dart
git commit -m "feat(mobile): wire MainApp to MaterialApp.router, NotTheme, and reconnect sync"
```
