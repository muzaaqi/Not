# Mobile Home Hub with Global Search Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the empty `Search` bottom navigation tab with a rich **Home** hub (`[Home | Projects | Active | Notes]` + `+`) featuring a top Global Search bar (with `All`/`Tasks`/`Notes` filters), quick stats bento strip, In Progress tasks, Recent Notes, and optional Recent Agent Activity, while moving the Settings icon from `ProjectsScreen` to `HomeScreen`.

**Architecture:** Reuse all existing offline-first Riverpod streams (`projectsStreamProvider`, `activeTasksProvider`, `recentNotesProvider`), `agentActivityProvider`, and `SearchRepository` (wired via `@riverpod` codegen in `lib/features/home/providers/home_search_providers.dart`). Route `AppRoutes.home` (`/home`) as branch 0 of `StatefulShellRoute.indexedStack` (default post-auth destination), keep `Projects`, `Active`, and `Notes` as branches 1–3, and preserve `AppShell.bottomClearance` and pull-to-refresh only on the scrollable feed below the sticky header and search bar.

**Tech Stack:** Flutter, Riverpod 3 (`@riverpod` codegen), go_router (`StatefulShellRoute.indexedStack`), Lucide Icons, `@not` design tokens (`NotTheme`, `NotCard`, `NotBadge`, `NotSearchBar`, `NotFilterChip`, `NotEmptyState`).

**Spec:** User design brief (Header + Settings, Global Search Bar with `All`/`Tasks`/`Notes` filters, Summary/Quick Stats Strip, In Progress max 4 items, Recent Notes max 4 items, optional Recent Agent Activity max 3 items + `"See all"`), `DESIGN.md`, `AGENTS.md`.

## Global Constraints

- **Riverpod 3 with `@riverpod` codegen only** (`AGENTS.md` §7 rule 18): no manual `Provider` or `FutureProvider` inside `ui/`.
- **Theme tokens only** (`AGENTS.md` §7 rule 20, `DESIGN.md`): zero `Color(0x...)` hex literals, zero emojis as UI icons, touch targets >= 48 dp, no cards inside cards, respect `AppShell.bottomClearance`.
- **Copy hygiene** (`AGENTS.md` §7 rule 25): en-US only in `AppStrings`, no ampersands, no em dashes, verified by `app_strings_test.dart`.
- **Pull-to-refresh scoping:** Keep header + `NotSearchBar` fixed above `RefreshIndicator` so overscroll stretches only the scrollable feed/results list.
- **Zero code comments** in hand-authored source files, **zero AI attribution**.

## Review Focus

1. **Offline resilience on Home:** When the device is offline, `HomeScreen` must still render Summary Stats, In Progress tasks, and Recent Notes immediately from local Drift streams without failing the whole page if `agentActivityProvider` errors out.
2. **Search filter switching & stale response guard:** Typing a query and toggling `All` / `Tasks` / `Notes` must pass the selected `type` to `GET /search`, discard out-of-order responses, and return immediately to the Home feed when the search bar is cleared.
3. **Navigation index shift (`0..3`):** Shifting `Projects` from branch 0 to branch 1 must update `app_router.dart` (`isProjectsRoot`, `isActiveTab`, `isNotesTab`, post-login redirect -> `AppRoutes.home`) and contextual `+` actions (`Home` -> Quick Capture, `Projects` -> Create Project, `Active` -> Quick Capture, `Notes` -> Create Note) without breaking deep links (`/projects/:projectId`, `/notes/:noteId`).
4. **Compact viewport (`360x800` at `1.3x` font scale):** The 3-card Quick Stats strip and section headers must not overflow horizontally in Light or Dark mode.
5. **Agent Activity optional visibility:** The Recent Agent Activity section must stay hidden when the list is empty or errored (no noisy error card on Home), and show up to 3 items with `"See all"` navigating to `/settings/agent-activity` when items exist.

---

### Task 1: Strings, Route Constants & `@riverpod` Home Search Provider

**Files:**

- Modify: `apps/mobile/lib/core/strings/app_strings.dart` (add `navHome`, `homeInProgressTitle`, `homeRecentNotesTitle`, `homeRecentAgentActivityTitle`, `seeAll`, `searchFilterTasks`, `searchFilterNotes`, `statsActiveLabel`, `statsProjectsLabel`, `statsNotesLabel`)
- Modify: `apps/mobile/lib/core/router/app_routes.dart` (replace `search = '/search'` with `home = '/home'`)
- Create: `apps/mobile/lib/features/home/providers/home_search_providers.dart` (`@Riverpod(keepAlive: true) SearchRepository searchRepository(Ref ref)` + `@riverpod class HomeSearchController`)
- Run: `mise run mobile:gen`

**Interfaces:**

- Produces:
  - `AppRoutes.home = '/home'`
  - `searchRepositoryProvider` (generated via `@riverpod`)
  - `HomeSearchFilter` enum (`all`, `tasks`, `notes`) with `wireValue` (`'all'`, `'tasks'`, `'notes'`)
  - `homeSearchControllerProvider` exposing `AsyncValue<List<SearchResultItem>>` with `search({required String query, required HomeSearchFilter filter})` and `clear()`

- [ ] **Step 1: Update `app_strings.dart`, `app_routes.dart`, and create `home_search_providers.dart`**

Add all en-US Home strings to `AppStrings` and `AppStrings.allValues`. Replace `AppRoutes.search` with `AppRoutes.home = '/home'`. Create `HomeSearchController` using `@riverpod` codegen with request sequence tracking to discard stale responses.

- [ ] **Step 2: Run Riverpod codegen and string hygiene test**

Run: `mise run mobile:gen` and `cd apps/mobile; flutter test test/core/strings/app_strings_test.dart`
Expected: Codegen succeeds and `app_strings_test.dart` PASS.

- [ ] **Step 3: Commit**

```bash
git add apps/mobile/lib/core/strings/app_strings.dart apps/mobile/lib/core/router/app_routes.dart apps/mobile/lib/features/home/providers/home_search_providers.dart
git commit -m "feat(mobile): add Home hub strings, route, and Riverpod search provider"
```

---

### Task 2: Build `HomeScreen` with Global Search Overlay, Stats Strip, In Progress, Recent Notes & Optional Agent Activity

**Files:**

- Create: `apps/mobile/lib/features/home/ui/home_screen.dart`
- Delete: `apps/mobile/lib/features/search/ui/global_search_screen.dart` (superseded by `HomeScreen`)
- Create: `apps/mobile/test/features/home/home_screen_test.dart`
- Delete: `apps/mobile/test/features/search/global_search_screen_test.dart` (replaced by `home_screen_test.dart`)

**Interfaces:**

- Consumes:
  - `projectsStreamProvider(includeArchived: false)`
  - `activeTasksProvider`
  - `recentNotesProvider(includeArchivedProjects: false)`
  - `agentActivityProvider`
  - `homeSearchControllerProvider`
  - `syncEngineProvider` (for pull-to-refresh)
- Produces:
  - `HomeScreen({super.key, this.onSwitchTab})` where `onSwitchTab` switches bottom nav branch (`1` = Projects, `2` = Active, `3` = Notes).

- [ ] **Step 1: Write failing widget tests in `apps/mobile/test/features/home/home_screen_test.dart`**

Test:

1. Renders Home header with Settings icon, Global Search bar, 3 Quick Stats cards (Active, Projects, Notes counts), In Progress tasks (capped at 4), Recent Notes (capped at 4), and Recent Agent Activity (capped at 3 with `"See all"`).
2. Hides Recent Agent Activity section cleanly when empty or errored (offline resilience).
3. Typing in the Global Search bar switches to search results with `All` / `Tasks` / `Notes` filter chips, passes selected filter `type` to `SearchRepository.search`, and restores the Home feed when cleared.
4. Renders cleanly without overflow at `360x800` in Light and Dark themes at `1.3x` font scale.

- [ ] **Step 2: Run test to verify it fails**

Run: `cd apps/mobile; flutter test test/features/home/home_screen_test.dart`
Expected: FAIL because `home_screen.dart` does not exist yet.

- [ ] **Step 3: Implement `apps/mobile/lib/features/home/ui/home_screen.dart` and remove `global_search_screen.dart`**

Implement `HomeScreen`:

- Fixed header row: `NotBrandMark` + `AppStrings.navHome` + `Settings` icon button (`GoRouter.maybeOf(context)?.push(AppRoutes.settings)`).
- Fixed `NotSearchBar` (`hintText: AppStrings.searchGlobalHint`, 300ms debounce).
- When query is non-empty: render `All` / `Tasks` / `Notes` `NotFilterChip` row + search results list (or loading/error/empty state) with `AppShell.bottomClearance`.
- When query is empty: render `RefreshIndicator` wrapping `ListView` with `AppShell.bottomClearance`:
  1. 3-column Quick Stats bento row (`Active`, `Projects`, `Notes`) using `NotCard(size: NotCardSize.sm)`, each tappable to switch tabs.
  2. **In Progress** section (up to 4 `ActiveTask` cards; tap opens `showTaskDetailSheet`; `"See all"` switches to Active tab).
  3. **Recent Notes** section (up to 4 `NoteSummary` cards; tap pushes `AppRoutes.noteDetail(note.id)`; `"See all"` switches to Notes tab).
  4. **Recent Agent Activity** section (rendered only when `agentActivityProvider` has non-empty data; up to 3 compact rows; `"See all"` pushes `AppRoutes.agentActivity`).

- [ ] **Step 4: Run tests to verify pass**

Run: `cd apps/mobile; flutter test test/features/home/home_screen_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/features/home/ apps/mobile/lib/features/search/ apps/mobile/test/features/home/ apps/mobile/test/features/search/
git commit -m "feat(mobile): build Home hub screen with integrated global search"
```

---

### Task 3: Wire `Home` as Tab 0 in `AppShell`/`AppRouter` & Remove Settings Icon from `ProjectsScreen`

**Files:**

- Modify: `apps/mobile/lib/core/router/app_shell.dart` (destinations: `[Home, Projects, Active, Notes]`)
- Modify: `apps/mobile/lib/core/router/app_router.dart` (redirect authenticated splash/welcome -> `AppRoutes.home`; branch 0 = `HomeScreen`, branch 1 = `ProjectsScreen`, branch 2 = `ActiveTasksScreen`, branch 3 = `NotesScreen`; update `isProjectsRoot`/`isActiveTab`/`isNotesTab` indices)
- Modify: `apps/mobile/lib/features/projects/ui/projects_screen.dart` (remove Settings icon button from AppBar so `ProjectsScreen` is focused strictly on projects)
- Modify: any router or projects widget tests asserting initial location or Settings button on `ProjectsScreen`

- [ ] **Step 1: Update `app_shell.dart`, `app_router.dart`, and `projects_screen.dart`**

Update branch indices (`Home = 0`, `Projects = 1`, `Active = 2`, `Notes = 3`), pass `onSwitchTab: (index) => navigationShell.goBranch(index)` to `HomeScreen`, redirect authenticated users to `AppRoutes.home`, and remove `_openSettings` / Settings icon from `ProjectsScreen`.

- [ ] **Step 2: Run full Flutter analyze, format, and test suite**

Run (from `apps/mobile`):

1. `dart format --set-exit-if-changed .`
2. `flutter analyze`
3. `flutter test`
   Fix any test expectations affected by the new default `/home` route or moved Settings icon, then re-run until 100% green.

- [ ] **Step 3: Commit**

```bash
git add apps/mobile/
git commit -m "feat(mobile): make Home the primary tab and move Settings action from Projects"
```
