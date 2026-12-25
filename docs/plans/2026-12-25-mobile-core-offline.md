# Mobile Core and Offline-First Data Layer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the complete non-UI Flutter core and offline-first data/state layer in `apps/mobile` (secure token storage, Dio + `not_api_client` wiring, Drift SQLite + outbox sync engine with `409` conflict resolution, centralized en-US strings, and Riverpod 3 + Freezed 3 repositories/controllers for `auth`, `projects`, `tasks`, and `notes`).

**Architecture:** All UI widgets will only read Riverpod 3 (`@riverpod`) providers backed by feature repositories. Repositories read reactively from a local Drift SQLite database (`AppDatabase`) and enqueue mutations into an ordered `outbox_operations` table, which `SyncEngine` drains FIFO against `not_api_client` (`ApiClient`) while preserving optimistic concurrency (`expected_version`) and handling `409` conflicts without silently discarding user edits.

**Tech Stack:** Flutter, Dart `^3.14.4`, Riverpod 3 (`flutter_riverpod`, `riverpod_annotation`, `riverpod_generator`, `riverpod_lint`), Freezed 3 (`freezed_annotation`, `freezed`), Dio (`^5.11.1`), `not_api_client` (`packages/api-client-dart`), `flutter_secure_storage`, `google_sign_in`, `mocktail`, plus **new dependencies pending pilot confirmation before install**: `drift`, `drift_flutter`, `path_provider`, `connectivity_plus`, `uuid`, and dev `drift_dev`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R1-R8, R10), [AGENTS.md](../../AGENTS.md) (§4, §5, §7 rules 18-28), [TASK.md](../../TASK.md) (Phase 1 Mobile).

## Global Constraints

- **No UI screens or theme widgets in this plan:** Scope is strictly `lib/core/{storage,api,database,sync,strings}` and `lib/features/{auth,projects,tasks,notes}/{data,providers}` plus `test/` and `mise.toml`.
- **Confirm new dependencies before installing:** Before running `flutter pub add` in Task 1, wait for pilot confirmation of `drift`, `drift_flutter`, `path_provider`, `connectivity_plus`, `uuid`, and `drift_dev`.
- **Riverpod 3 codegen only (`@riverpod`) and Freezed 3 as `sealed class`:** Zero `StateProvider` or `StateNotifierProvider` (AGENTS.md rule 18).
- **Never commit generated files inside `apps/mobile`:** `*.g.dart` and `*.freezed.dart` are gitignored; generate via `mise run mobile:gen` (AGENTS.md rule 22).
- **Zero code comments by default:** Keep Dart source files self-explanatory with clear naming and zero inline/block/doc comments (global rule).
- **Copy hygiene:** All user-facing strings live in `apps/mobile/lib/core/strings/app_strings.dart`, en-US only, zero em dashes, zero ampersands, zero emojis (AGENTS.md rule 25).
- **Zero secrets in client:** Never embed Google OAuth client secrets or database URLs in Flutter; read `NOT_API_BASE_URL` and optional `NOT_GOOGLE_SERVER_CLIENT_ID` via `--dart-define`.
- **Quality gates:** Every task ends with `flutter analyze`, `dart format --set-exit-if-changed lib test`, and `flutter test` passing with zero warnings.

## Review Focus

1. **Offline session survival vs explicit sign-out wipe:** When the device launches offline with a stored bearer token, `AuthController.build()` must keep the user signed in (not wipe local data on `ApiError.network`); conversely, explicit `signOut()` or a confirmed `401` on a non-offline request must clear both `TokenStorage` and all Drift tables (`clearAllUserData()`) so another account never sees stale local data. -> Tested in Task 6.
2. **Causal outbox ordering and entity blocking:** If outbox op #1 (`create` task `T1`) fails or hits `409`, op #2 (`update` task `T1`) must not fire ahead of it and fail with `404` or overwrite server state, while unrelated op #3 (`update` project `P1`) may still proceed. -> Tested in Task 5.
3. **Pull must never clobber pending local edits:** When `SyncEngine.pullAll()` upserts server rows into Drift, any row that still has a `pending` or `conflict` entry in `outbox_operations` must not be blindly overwritten by older server state. -> Tested in Task 5.
4. **Nullable `PATCH` fields (`icon: null`):** Clearing a project icon offline and replaying the outbox must preserve the explicit `null` using `not_api_client`'s presence record `icon: (value: null)` rather than omitting the key. -> Tested in Task 7.
5. **Client-side `General` inbox and move-link invariants:** Attempting to archive or delete `General` (`isInbox == true`) must fail locally with a domain error instead of enqueuing a doomed outbox op; moving a task or note across projects must soft-delete its local `task_note_links` atomically in the same Drift transaction as the move. -> Tested in Task 7 and Task 8.

---

## File Structure Map

```
apps/mobile/
├── pubspec.yaml                                         (modify: add drift, drift_flutter, path_provider, connectivity_plus, uuid, dev drift_dev)
├── lib/
│   ├── core/
│   │   ├── strings/
│   │   │   └── app_strings.dart                         (create: centralized en-US strings)
│   │   ├── storage/
│   │   │   ├── token_storage.dart                       (create: TokenStorage interface + SecureTokenStorage)
│   │   │   └── storage_providers.dart                   (create: tokenStorageProvider)
│   │   ├── api/
│   │   │   ├── api_config.dart                          (create: ApiConfig from --dart-define)
│   │   │   ├── api_error.dart                           (create: sealed class ApiError + DioException mapper)
│   │   │   ├── auth_interceptor.dart                    (create: bearer header + set-auth-token + 401 handler)
│   │   │   └── api_providers.dart                       (create: dioProvider, apiClientProvider)
│   │   ├── database/
│   │   │   ├── tables.dart                              (create: Drift tables for projects, tasks, notes, links, outbox)
│   │   │   ├── app_database.dart                        (create: AppDatabase + queries + clearAllUserData)
│   │   │   └── database_provider.dart                   (create: appDatabaseProvider)
│   │   └── sync/
│   │       ├── connectivity_provider.dart               (create: isOnlineProvider)
│   │       ├── conflict_resolver.dart                   (create: ConflictResolution + ConflictResolver)
│   │       ├── sync_status.dart                         (create: Freezed SyncStatus)
│   │       ├── sync_engine.dart                         (create: SyncEngine pushOutbox/pullAll/syncNow)
│   │       └── sync_providers.dart                      (create: syncEngineProvider, syncStatusProvider)
│   └── features/
│       ├── auth/
│       │   ├── data/
│       │   │   ├── auth_models.dart                     (create: Freezed AuthUser, AuthState)
│       │   │   └── auth_repository.dart                 (create: GoogleSignIn + Better Auth endpoints)
│       │   └── providers/
│       │       └── auth_controller.dart                 (create: @Riverpod AuthController)
│       ├── projects/
│       │   ├── data/
│       │   │   ├── project_model.dart                   (create: Freezed Project)
│       │   │   └── projects_repository.dart             (create: offline-first ProjectsRepository)
│       │   └── providers/
│       │       └── projects_providers.dart              (create: projectsStreamProvider, ProjectsController)
│       ├── tasks/
│       │   ├── data/
│       │   │   ├── task_model.dart                      (create: Freezed Task, TaskStatus, ActiveTask)
│       │   │   └── tasks_repository.dart                (create: offline-first TasksRepository)
│       │   └── providers/
│       │       └── tasks_providers.dart                 (create: projectTasksProvider, activeTasksProvider, TasksController)
│       └── notes/
│           ├── data/
│           │   ├── note_model.dart                      (create: Freezed NoteSummary, NoteDetail, TaskNoteLink)
│           │   └── notes_repository.dart                (create: offline-first NotesRepository)
│           └── providers/
│               └── notes_providers.dart                 (create: recentNotesProvider, projectNotesProvider, NotesController)
└── test/
    ├── core/
    │   ├── strings/app_strings_test.dart
    │   ├── storage/token_storage_test.dart
    │   ├── api/api_error_test.dart
    │   ├── api/auth_interceptor_test.dart
    │   ├── database/app_database_test.dart
    │   └── sync/sync_engine_test.dart
    └── features/
        ├── auth/auth_controller_test.dart
        ├── projects/projects_repository_test.dart
        ├── tasks/tasks_repository_test.dart
        └── notes/notes_repository_test.dart
mise.toml                                                (modify: add mobile:gen task)
```

---

### Task 1: Dependencies, `mobile:gen` Task, and Centralized Strings

**Files:**

- Modify: `apps/mobile/pubspec.yaml` (via `flutter pub add` after pilot confirmation)
- Modify: `mise.toml` (add `mobile:gen` task)
- Create: `apps/mobile/lib/core/strings/app_strings.dart`
- Test: `apps/mobile/test/core/strings/app_strings_test.dart`

**Interfaces:**

- Produces: `abstract final class AppStrings` with grouped `static const String` constants for auth, sync/offline banner, errors, projects, tasks, and notes; `mise run mobile:gen` command running `dart run build_runner build --delete-conflicting-outputs` inside `apps/mobile`.

- [ ] **Step 1: Confirm new dependencies with pilot and install via official Flutter CLI**

Run inside `apps/mobile`:

```powershell
flutter pub add drift drift_flutter path_provider connectivity_plus uuid
flutter pub add --dev drift_dev
```
Expected: `pubspec.yaml` and `pubspec.lock` updated cleanly with zero version conflicts.

- [ ] **Step 2: Add `mobile:gen` task to `mise.toml`**

Add `[tasks."mobile:gen"]` with `dir = "apps/mobile"` and `run = "dart run build_runner build --delete-conflicting-outputs"`.

- [ ] **Step 3: Write the failing test `apps/mobile/test/core/strings/app_strings_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/strings/app_strings.dart';

void main() {
  test('all AppStrings values are non-empty and follow copy hygiene', () {
    expect(AppStrings.allValues, isNotEmpty);
    for (final value in AppStrings.allValues) {
      expect(value.trim(), isNotEmpty);
      expect(value.contains('—'), isFalse);
      expect(value.contains('&'), isFalse);
    }
  });
}
```

- [ ] **Step 4: Run test to verify it fails**

Run: `flutter test test/core/strings/app_strings_test.dart` (in `apps/mobile`)
Expected: FAIL because `app_strings.dart` does not exist yet.

- [ ] **Step 5: Implement `AppStrings` in `apps/mobile/lib/core/strings/app_strings.dart`**

Define `abstract final class AppStrings` containing en-US strings for app name, auth errors/labels, offline banner (`Offline`, `Pending changes`, `Sync failed`, `Retry`), conflict messages (`Updated on another device`), general project protection (`General cannot be archived or deleted`), and empty states, plus `static const List<String> allValues` listing every constant for test verification.

- [ ] **Step 6: Run tests, format, and analyzer**

Run in `apps/mobile`: `flutter test test/core/strings/app_strings_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS, zero analyzer issues, zero formatting diffs.

- [ ] **Step 7: Commit**

```powershell
git add mise.toml apps/mobile/pubspec.yaml apps/mobile/pubspec.lock apps/mobile/lib/core/strings/app_strings.dart apps/mobile/test/core/strings/app_strings_test.dart
git commit -m "chore(mobile): add offline-first deps, mobile:gen task, and centralized AppStrings"
```

---

### Task 2: Secure Token Storage (`lib/core/storage/`)

**Files:**

- Create: `apps/mobile/lib/core/storage/token_storage.dart`
- Create: `apps/mobile/lib/core/storage/storage_providers.dart`
- Test: `apps/mobile/test/core/storage/token_storage_test.dart`

**Interfaces:**

- Produces:
  - `abstract interface class TokenStorage { Future<String?> readToken(); Future<void> writeToken(String token); Future<void> clearToken(); }`
  - `class SecureTokenStorage implements TokenStorage` wrapping `FlutterSecureStorage` with key `'not_session_bearer_token'`
  - `@Riverpod(keepAlive: true) TokenStorage tokenStorage(Ref ref)`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/storage/token_storage_test.dart`**

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/storage/token_storage.dart';

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late MockFlutterSecureStorage secureStorage;
  late SecureTokenStorage tokenStorage;

  setUp(() {
    secureStorage = MockFlutterSecureStorage();
    tokenStorage = SecureTokenStorage(secureStorage);
  });

  test('writes, reads, and clears bearer token under stable key', () async {
    when(() => secureStorage.write(key: 'not_session_bearer_token', value: 'tok_123'))
        .thenAnswer((_) async {});
    when(() => secureStorage.read(key: 'not_session_bearer_token'))
        .thenAnswer((_) async => 'tok_123');
    when(() => secureStorage.delete(key: 'not_session_bearer_token'))
        .thenAnswer((_) async {});

    await tokenStorage.writeToken('tok_123');
    expect(await tokenStorage.readToken(), 'tok_123');
    await tokenStorage.clearToken();

    verify(() => secureStorage.write(key: 'not_session_bearer_token', value: 'tok_123')).called(1);
    verify(() => secureStorage.delete(key: 'not_session_bearer_token')).called(1);
  });

  test('returns null when stored token is empty or whitespace', () async {
    when(() => secureStorage.read(key: 'not_session_bearer_token'))
        .thenAnswer((_) async => '   ');

    expect(await tokenStorage.readToken(), isNull);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/storage/token_storage_test.dart`
Expected: FAIL because `token_storage.dart` does not exist.

- [ ] **Step 3: Implement `token_storage.dart` and `storage_providers.dart`**

In `token_storage.dart`, implement `TokenStorage` and `SecureTokenStorage` trimming empty tokens to `null` on read and rejecting empty strings on write. In `storage_providers.dart`, define `@Riverpod(keepAlive: true) TokenStorage tokenStorage(Ref ref)`. Run `mise run mobile:gen`.

- [ ] **Step 4: Run tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/core/storage/token_storage_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/storage apps/mobile/test/core/storage
git commit -m "feat(mobile): add secure bearer token storage and provider"
```

---

### Task 3: API Error Mapping, Auth Interceptor, and `ApiClient` Wiring (`lib/core/api/`)

**Files:**

- Create: `apps/mobile/lib/core/api/api_config.dart`
- Create: `apps/mobile/lib/core/api/api_error.dart`
- Create: `apps/mobile/lib/core/api/auth_interceptor.dart`
- Create: `apps/mobile/lib/core/api/api_providers.dart`
- Test: `apps/mobile/test/core/api/api_error_test.dart`
- Test: `apps/mobile/test/core/api/auth_interceptor_test.dart`

**Interfaces:**

- Consumes: `TokenStorage` (`tokenStorageProvider`), `ApiClient` from `package:not_api_client/not_api_client.dart`.
- Produces:
  - `class ApiConfig { const ApiConfig({required this.baseUrl, this.googleServerClientId}); factory ApiConfig.fromEnvironment(); }`
  - `sealed class ApiError implements Exception` with subtypes `UnauthorizedError`, `ForbiddenError`, `NotFoundError`, `ConflictError`, `ValidationError`, `RateLimitedError`, `NetworkError`, `ServerError`, `UnknownApiError`, and `factory ApiError.fromDioException(DioException error)`
  - `class AuthInterceptor extends QueuedInterceptor` accepting `TokenStorage` and `Future<void> Function() onUnauthorized`
  - `@Riverpod(keepAlive: true) Dio dio(Ref ref)` and `@Riverpod(keepAlive: true) ApiClient apiClient(Ref ref)`

- [ ] **Step 1: Write failing tests `api_error_test.dart` and `auth_interceptor_test.dart`**

Cover:

- `ApiError.fromDioException`: maps `401 -> UnauthorizedError`, `403 -> ForbiddenError`, `404 -> NotFoundError`, `409 -> ConflictError` (extracting server `message`), `422 -> ValidationError`, `429 -> RateLimitedError`, `500 -> ServerError`, `DioExceptionType.connectionError` / `connectionTimeout -> NetworkError`.
- `AuthInterceptor`:
  - attaches `Authorization: Bearer tok_abc` when `TokenStorage.readToken()` returns `'tok_abc'`
  - does not overwrite an explicit `Authorization` header already set on the request
  - persists refreshed token when response contains `set-auth-token` header
  - on `401` response, clears `TokenStorage` and invokes `onUnauthorized()` exactly once.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/core/api`
Expected: FAIL because files do not exist.

- [ ] **Step 3: Implement `api_config.dart`, `api_error.dart`, `auth_interceptor.dart`, and `api_providers.dart`**

Configure `Dio(BaseOptions(baseUrl: config.baseUrl, connectTimeout: Duration(seconds: 15), receiveTimeout: Duration(seconds: 20)))` with `AuthInterceptor` attached, and expose `ApiClient(ref.watch(dioProvider))`. Keep `onUnauthorized` hookable via a `VoidCallback`/provider override so `AuthController` can register session invalidation without circular imports.

- [ ] **Step 4: Run codegen, tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/core/api; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/api apps/mobile/test/core/api
git commit -m "feat(mobile): wire Dio, AuthInterceptor, ApiError mapping, and ApiClient providers"
```

---

### Task 4: Offline-First SQLite Database with Drift (`lib/core/database/`)

**Files:**

- Create: `apps/mobile/lib/core/database/tables.dart`
- Create: `apps/mobile/lib/core/database/app_database.dart`
- Create: `apps/mobile/lib/core/database/database_provider.dart`
- Test: `apps/mobile/test/core/database/app_database_test.dart`

**Interfaces:**

- Produces:
  - Drift tables: `LocalProjects`, `LocalTasks`, `LocalNotes`, `LocalTaskNoteLinks`, `OutboxOperations`
  - `enum SyncState { synced, pending, conflict }` (stored as text)
  - `class AppDatabase extends _$AppDatabase` with constructor `AppDatabase([QueryExecutor? executor])`, `schemaVersion => 1`, `beforeOpen` enabling `PRAGMA foreign_keys = ON`, plus typed query/mutation methods (`watchProjects`, `upsertProject`, `watchProjectTasks`, `watchActiveTasks`, `upsertTask`, `watchRecentNotes`, `watchProjectNotes`, `upsertNote`, `watchLinksForTask`, `upsertLink`, `softDeleteLinksForEntity`, `enqueueOutbox`, `listPendingOutbox`, `hasPendingOutboxForEntity`, `markOutboxStatus`, `deleteOutboxOperation`, `clearAllUserData`)
  - `@Riverpod(keepAlive: true) AppDatabase appDatabase(Ref ref)`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/database/app_database_test.dart`**

Using `AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true))`, assert:

- `watchProjects(includeArchived: false)` orders `isInbox == true` first, then `pinnedAt DESC`, then `updatedAt DESC`, and excludes rows with `deletedAt != null` or `archivedAt != null`.
- `watchActiveTasks()` returns only `status == 'doing'` tasks from active, non-archived, non-deleted projects.
- `enqueueOutbox` + `listPendingOutbox()` returns entries in strict `id ASC` FIFO order.
- `clearAllUserData()` empties all five tables cleanly in a single transaction.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/database/app_database_test.dart`
Expected: FAIL because database files do not exist.

- [ ] **Step 3: Implement `tables.dart`, `app_database.dart`, and `database_provider.dart`**

Use `driftDatabase(name: 'not_offline_v1', native: const DriftNativeOptions(databaseDirectory: getApplicationSupportDirectory))` as the default executor when `executor == null`. Ensure `primaryKey => {id}` on UUID tables and `IntColumn get id => integer().autoIncrement()()` on `OutboxOperations`.

- [ ] **Step 4: Run codegen, tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/core/database/app_database_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/database apps/mobile/test/core/database
git commit -m "feat(mobile): add Drift offline-first SQLite schema and outbox queue"
```

---

### Task 5: Connectivity, Conflict Resolver, and Sync Engine (`lib/core/sync/`)

**Files:**

- Create: `apps/mobile/lib/core/sync/connectivity_provider.dart`
- Create: `apps/mobile/lib/core/sync/conflict_resolver.dart`
- Create: `apps/mobile/lib/core/sync/sync_status.dart`
- Create: `apps/mobile/lib/core/sync/sync_engine.dart`
- Create: `apps/mobile/lib/core/sync/sync_providers.dart`
- Test: `apps/mobile/test/core/sync/sync_engine_test.dart`

**Interfaces:**

- Consumes: `AppDatabase`, `ApiClient`, `ApiError`.
- Produces:
  - `@Riverpod(keepAlive: true) Stream<bool> connectivityStatus(Ref ref)`
  - `sealed class ConflictResolution` (`ServerWinsSynced`, `MarkedForManualResolution`, `DroppedDeletedOnServer`) and `class ConflictResolver`
  - `@freezed sealed class SyncStatus` (`isSyncing`, `isOnline`, `pendingCount`, `conflictCount`, `lastSyncedAt`, `lastError`)
  - `class SyncEngine { Future<void> syncNow(); Future<void> pushOutbox(); Future<void> pullAll(); Stream<SyncStatus> watchStatus(); Future<void> retryFailed(); }`
  - `@Riverpod(keepAlive: true) SyncEngine syncEngine(Ref ref)` and `@riverpod Stream<SyncStatus> syncStatus(Ref ref)`

- [ ] **Step 1: Write the failing test `apps/mobile/test/core/sync/sync_engine_test.dart`**

Using in-memory `AppDatabase` + `MockApiClient`, test all five critical scenarios:

- **FIFO push:** Two queued operations execute in order; successful ops update local `version` and `syncState = synced`, then remove the outbox row.
- **Causal entity blocking (Review Focus #2):** When op #1 on task `T1` fails with `409 Conflict`, op #2 on `T1` is skipped while op #3 on project `P1` still succeeds.
- **409 Conflict preservation:** `ConflictResolver` fetches the latest server entity, updates the local cache with the server version, and marks the outbox op `conflict` (preserving `payloadJson` and `lastError`) instead of deleting the user's queued edit.
- **Pull preserves pending local rows (Review Focus #3):** `pullAll()` paginates `cursor` -> `nextCursor` and upserts server rows, but skips overwriting any row that has a `pending` or `conflict` entry in `outbox_operations`.
- **Network offline halt:** `ApiError.network` halts `pushOutbox()` immediately without marking operations permanently failed, and single-flight guard prevents overlapping `syncNow()` runs.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/sync/sync_engine_test.dart`
Expected: FAIL because sync files do not exist.

- [ ] **Step 3: Implement `connectivity_provider.dart`, `conflict_resolver.dart`, `sync_status.dart`, `sync_engine.dart`, and `sync_providers.dart`**

Implement cursor-paginated `pullAll()` (`limit: 100` loop until `nextCursor == null`) and FIFO `pushOutbox()` dispatching by `(entityType, operation)` to the exact `ApiClient` methods.

- [ ] **Step 4: Run codegen, tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/core/sync/sync_engine_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/core/sync apps/mobile/test/core/sync
git commit -m "feat(mobile): add offline sync engine, connectivity stream, and 409 conflict resolver"
```

---

### Task 6: Auth Feature — Data & Providers (`lib/features/auth/`)

**Files:**

- Create: `apps/mobile/lib/features/auth/data/auth_models.dart`
- Create: `apps/mobile/lib/features/auth/data/auth_repository.dart`
- Create: `apps/mobile/lib/features/auth/providers/auth_controller.dart`
- Test: `apps/mobile/test/features/auth/auth_controller_test.dart`

**Interfaces:**

- Consumes: `TokenStorage`, `Dio`, `AppDatabase`, `ApiError`.
- Produces:
  - `@freezed sealed class AuthUser` (`id`, `email`, `name`, `image`)
  - `@freezed sealed class AuthState` (`unauthenticated`, `authenticated(AuthUser user, {bool isOfflineSession})`)
  - `class AuthRepository { Future<AuthUser> signInWithGoogle(); Future<AuthUser?> restoreSession(); Future<void> signOut(); }`
  - `@Riverpod(keepAlive: true) class AuthController extends _$AuthController` (`signInWithGoogle()`, `signOut()`, `handleUnauthorized()`)

- [ ] **Step 1: Write the failing test `apps/mobile/test/features/auth/auth_controller_test.dart`**

Cover:

- `signInWithGoogle()` exchanges Google `idToken` via `POST /api/auth/sign-in/social` with `{ 'provider': 'google', 'idToken': { 'token': idToken } }`, stores `set-auth-token` in `TokenStorage`, and emits `AuthState.authenticated`.
- **Offline session survival (Review Focus #1):** When `TokenStorage.readToken()` returns a token and `GET /api/auth/get-session` throws `NetworkError`, `AuthController.build()` stays `authenticated(..., isOfflineSession: true)` and does NOT clear `TokenStorage` or `AppDatabase`.
- **Explicit `signOut()` and `401` wipe (Review Focus #1):** Calls `POST /api/auth/sign-out` (best-effort), clears `TokenStorage`, calls `AppDatabase.clearAllUserData()`, and transitions to `AuthState.unauthenticated`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/auth/auth_controller_test.dart`
Expected: FAIL because auth feature files do not exist.

- [ ] **Step 3: Implement `auth_models.dart`, `auth_repository.dart`, and `auth_controller.dart`**

Inject an abstract `GoogleIdTokenProvider` (default implementation wrapping `GoogleSignIn.instance`) so `AuthRepository` is 100% unit-testable without native Android channels.

- [ ] **Step 4: Run codegen, tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/features/auth/auth_controller_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/features/auth apps/mobile/test/features/auth
git commit -m "feat(mobile): add Google sign-in auth repository and Riverpod controller"
```

---

### Task 7: Projects Feature — Data & Providers (`lib/features/projects/`)

**Files:**

- Create: `apps/mobile/lib/features/projects/data/project_model.dart`
- Create: `apps/mobile/lib/features/projects/data/projects_repository.dart`
- Create: `apps/mobile/lib/features/projects/providers/projects_providers.dart`
- Test: `apps/mobile/test/features/projects/projects_repository_test.dart`

**Interfaces:**

- Consumes: `AppDatabase`, `SyncEngine`, `Uuid`.
- Produces:
  - `@freezed sealed class Project` (`id`, `name`, `icon`, `isInbox`, `pinnedAt`, `archivedAt`, `createdBy`, `createdByLabel`, `version`, `createdAt`, `updatedAt`, `hasPendingSync`)
  - `class ProjectsRepository { Stream<List<Project>> watchProjects({bool includeArchived = false}); Future<Project> createProject({required String name, String? icon}); Future<void> updateProject({required String projectId, String? name, ({String? value})? icon, bool? pinned, bool? archived}); Future<void> deleteProject(String projectId); }`
  - `@riverpod Stream<List<Project>> projectsStream(Ref ref, {bool includeArchived = false})` and `@riverpod class ProjectsController extends _$ProjectsController`

- [ ] **Step 1: Write the failing test `apps/mobile/test/features/projects/projects_repository_test.dart`**

Cover:

- `createProject` writes immediately to Drift (`syncState = pending`), enqueues a `projects/create` outbox op, and triggers `syncEngine.syncNow()`.
- **Nullable `icon` clearing (Review Focus #4):** `updateProject(projectId: id, icon: (value: null))` clears `icon` in Drift and serializes explicit `{"icon": null}` in `payloadJson` so `SyncEngine` sends `PatchProjectsByProjectIdRequest(icon: (value: null), expectedVersion: ...)`.
- **`General` protection (Review Focus #5):** Calling `updateProject(archived: true)` or `deleteProject` on `isInbox == true` throws `StateError(AppStrings.generalProtectedError)` without modifying Drift or enqueuing an outbox op.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/projects/projects_repository_test.dart`
Expected: FAIL because projects feature files do not exist.

- [ ] **Step 3: Implement `project_model.dart`, `projects_repository.dart`, and `projects_providers.dart`**

Wire Drift row-to-Freezed mapping and optimistic local writes inside `AppDatabase.transaction(...)`.

- [ ] **Step 4: Run codegen, tests, analyzer, and format**

Run: `mise run mobile:gen; flutter test test/features/projects/projects_repository_test.dart; flutter analyze; dart format --set-exit-if-changed lib test`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/features/projects apps/mobile/test/features/projects
git commit -m "feat(mobile): add offline-first projects repository and Riverpod providers"
```

---

### Task 8: Tasks and Notes Features — Data, Links & Providers (`lib/features/{tasks,notes}/`)

**Files:**

- Create: `apps/mobile/lib/features/tasks/data/task_model.dart`
- Create: `apps/mobile/lib/features/tasks/data/tasks_repository.dart`
- Create: `apps/mobile/lib/features/tasks/providers/tasks_providers.dart`
- Create: `apps/mobile/lib/features/notes/data/note_model.dart`
- Create: `apps/mobile/lib/features/notes/data/notes_repository.dart`
- Create: `apps/mobile/lib/features/notes/providers/notes_providers.dart`
- Test: `apps/mobile/test/features/tasks/tasks_repository_test.dart`
- Test: `apps/mobile/test/features/notes/notes_repository_test.dart`

**Interfaces:**

- Consumes: `AppDatabase`, `SyncEngine`, `ApiClient` (for on-demand full note detail fetch when only `bodyPreview` is cached), `Uuid`.
- Produces:
  - `@freezed sealed class Task`, `enum TaskStatus { todo, doing, done }`, `@freezed sealed class ActiveTask`
  - `class TasksRepository` (`watchProjectTasks`, `watchActiveTasks`, `createTask`, `advanceStatus`, `updateTask`, `reorderTasks`, `moveTask`, `duplicateTask`, `deleteTask`)
  - `@freezed sealed class NoteSummary`, `@freezed sealed class NoteDetail`, `@freezed sealed class TaskNoteLink`
  - `class NotesRepository` (`watchRecentNotes`, `watchProjectNotes`, `getNoteDetail`, `watchTaskLinks`, `createNote`, `createNoteFromTask`, `updateNote`, `moveNote`, `linkTaskAndNote`, `unlinkTaskAndNote`, `deleteNote`)
  - Riverpod 3 stream providers and controllers in `tasks_providers.dart` and `notes_providers.dart`

- [ ] **Step 1: Write failing tests `tasks_repository_test.dart` and `notes_repository_test.dart`**

Cover:

- `TasksRepository`: offline `createTask` (gap `position` step `1024`), `advanceStatus` (`todo -> doing -> done`), `watchActiveTasks()` filtering, and **`moveTask` atomically soft-deleting local `task_note_links` and updating subtask `projectId` in the same Drift transaction (Review Focus #5)**.
- `NotesRepository`: `createNoteFromTask` atomically creates local note + link + single `tasks/create_note` outbox op; `getNoteDetail` returns cached `bodyMarkdown` when present or fetches via `ApiClient.getNotesByNoteId` and caches it; `moveNote` soft-deletes local links in the same transaction.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/tasks test/features/notes`
Expected: FAIL because tasks/notes feature files do not exist.

- [ ] **Step 3: Implement models, repositories, and Riverpod 3 providers for `tasks` and `notes`**

Keep repositories strictly offline-first with transactional Drift + outbox writes and best-effort `syncEngine.syncNow()`.

- [ ] **Step 4: Run full mobile verification suite**

Run from repo root:

```powershell
mise run mobile:gen
mise run mobile:analyze
mise run mobile:test
```
And in `apps/mobile`:

```powershell
dart format --set-exit-if-changed lib test
```
Expected: All tests PASS, `flutter analyze` zero issues, `dart format` zero changes.

- [ ] **Step 5: Commit**

```powershell
git add apps/mobile/lib/features/tasks apps/mobile/lib/features/notes apps/mobile/test/features/tasks apps/mobile/test/features/notes
git commit -m "feat(mobile): add offline-first tasks, notes, links repositories and Riverpod providers"
```

---

## External Setup Checklist (Pilot Action)

Required before testing live Google sign-in end-to-end on Android:

1. **Google Cloud Console OAuth Credentials:**
   - Create an **OAuth 2.0 Client ID (Web application)** for Better Auth server verification -> copy Client ID and Client Secret.
   - Create an **OAuth 2.0 Client ID (Android)** with package name `com.example.not_mobile` (or final applicationId) and your **debug SHA-1** (and release SHA-1 later) from `cd apps/mobile/android && ./gradlew signingReport`.
2. **Update root `.env.local`:**
   - Fill `API_GOOGLE_CLIENT_ID` and `API_GOOGLE_CLIENT_SECRET` with the **Web** OAuth client values.
3. **Pass Web Client ID to Flutter at run time (never commit):**
   - `flutter run --dart-define=NOT_API_BASE_URL=http://10.0.2.2:3001 --dart-define=NOT_GOOGLE_SERVER_CLIENT_ID=<web-client-id>`
