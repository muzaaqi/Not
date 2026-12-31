# FCM Push Notifications (Cloudflare Workers + Flutter Android) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver zero-cost, battery-safe Android push notifications for AI Agent / MCP workspace changes via FCM HTTP v1 API from Cloudflare Workers (using Web Crypto JWT signing, zero `firebase-admin` SDK) and `firebase_messaging` in Flutter, while suppressing pushes when the user has an active foreground WebSocket.

**Architecture:** A new `device_push_tokens` table stores per-user Android FCM tokens (soft-deletable, partial unique index). Human-only endpoints (`POST /devices/push-token`, `DELETE /devices/push-token`) manage token lifecycle on login, token refresh, and sign-out. On Cloudflare Workers, a lightweight Web Crypto FCM HTTP v1 client (`apps/api/src/utils/fcm.ts`) caches Google OAuth2 access tokens in isolate memory (~55 minutes), skips delivery when `RealtimeHub.hasActiveConnections()` is true, sends non-blocking collapsed notifications via `ctx.waitUntil(...)` strictly after MCP DB transaction commits, and auto-soft-deletes dead tokens (`UNREGISTERED` / `INVALID_ARGUMENT`). On Flutter Android, `PushNotificationController` coordinates Firebase init, contextual Android 13+ `POST_NOTIFICATIONS` permission, token sync, and safe `go_router` deep linking + `SyncEngine.syncNow()` on notification tap.

**Tech Stack:** Cloudflare Workers (Web Crypto `crypto.subtle`, `ctx.waitUntil`, Durable Object RPC), ElysiaJS 2 RC, Drizzle ORM 1.0 RC + PostgreSQL (Neon), Zod 4, Bun (`bun test`), Flutter (`firebase_core`, `firebase_messaging`, Riverpod 3 `@riverpod`, `go_router`), Android Gradle (`com.google.gms.google-services`).

**Spec:** User-confirmed FCM Push Notification v1 requirements (agent/MCP events only; thin summary copy with `collapse_key` per project; internal `data: { type, project_id, entity_id }` for deep linking; no note bodies, task descriptions, or human-originated pushes; foreground suppression via `RealtimeHub`), governed by `AGENTS.md` (Rules 1-11, 15, 17-20, 25-34).

## Global Constraints

- **One app, two runtimes (AGENTS.md Rule 11):** Never import `firebase-admin` or Node-only crypto APIs; use standard Web Crypto (`crypto.subtle`) and `fetch` in `apps/api/src/utils/fcm.ts`. Keep `cloudflare:workers` strictly inside `worker.ts`, `worker-app.ts`, and `realtime/durable-object.ts`.
- **Human-only token management:** `POST /devices/push-token` and `DELETE /devices/push-token` enforce `requireHuman: true`; agent `not_` keys receive `403`.
- **Soft delete and partial unique index (AGENTS.md Rules 8-9):** `device_push_tokens` uses `baseColumns` plus `token`, `platform`, `last_seen_at`, and a partial unique index on `token` `WHERE deleted_at IS NULL`. Never hard-delete rows.
- **Privacy & thin payloads:** Push notifications never include Markdown note bodies, task descriptions, or secrets. Display copy is en-US only (`AGENTS.md` Rule 25), concise, and uses Android `tag` / `collapse_key` (`agent:<project_id>:<entity_kind>` or `agent:project:<project_id>`).
- **Non-blocking & post-commit only:** Push dispatch runs only after MCP DB transaction commits, never on `dry_run: true`, and failures never fail or roll back an API/MCP write.
- **Secrets hygiene:** `google-services.json` and Service Account JSON files stay gitignored. FCM credentials (`API_FCM_PROJECT_ID`, `API_FCM_CLIENT_EMAIL`, `API_FCM_PRIVATE_KEY`) are read optionally via `readFcmConfig` and never logged.
- **Zero code comments, zero AI attribution, zero emojis:** All code, identifiers, commits, and docs in en-US.

## Review Focus

1. **Agent key rejected on device token routes:** Calling `POST /devices/push-token` or `DELETE /devices/push-token` with an agent `not_` API key must return `403` before touching the database. (Pinned in Task 2)
2. **Token ownership transfer on shared device:** If user B registers an FCM token previously owned by user A, user A's active row must be soft-deleted (or reassigned atomically inside a transaction) so user A's notifications never leak to user B; `DELETE /devices/push-token` must never delete another user's token. (Pinned in Task 2)
3. **Dead FCM token auto-cleanup & failure isolation:** When FCM responds with `404` (`UNREGISTERED`) or `400` (`INVALID_ARGUMENT` / invalid registration token), `FcmPushSender` invokes `onInvalidToken(token)` to soft-delete it; network/5xx errors are logged and swallowed without failing MCP writes. (Pinned in Task 3 & Task 4)
4. **Foreground suppression & post-commit isolation:** When `RealtimeHub.hasActiveConnections()` returns `true`, push dispatch is skipped; when an MCP transaction rolls back or `dry_run: true`, zero pushes are dispatched. (Pinned in Task 4)
5. **Android permission denial & malformed deep-link resilience:** Denying `POST_NOTIFICATIONS` on Android 13+ or tapping a notification with missing/invalid `project_id`/`type` must never throw, loop permission prompts, or break navigation; sign-out must unregister the active token. (Pinned in Task 5 & Task 6)

## File Structure

- **Modify:** `.gitignore` — commit existing gitignore entries for `google-services.json` and service account keys.
- **Create:** `apps/api/src/db/schema/devices.ts` — Drizzle table `device_push_tokens` with partial unique index.
- **Modify:** `apps/api/src/db/schema/index.ts` — re-export `./devices`.
- **Create:** `apps/api/drizzle/<timestamp>_device_push_tokens/migration.sql` — generated via `mise run db:generate`.
- **Modify:** `apps/api/src/utils/env.ts` — add optional `FcmConfig` and `readFcmConfig(environment)` (normalizing escaped `\n` in private keys).
- **Create:** `apps/api/src/modules/devices/{model,service,index}.ts` — Zod 4 schemas, `DevicesService` (`registerPushToken`, `unregisterPushToken`, `listActiveTokensForUser`, `markTokenInvalid`), and Elysia routes (`POST /devices/push-token`, `DELETE /devices/push-token`).
- **Create:** `apps/api/src/utils/fcm.ts` — runtime-agnostic Web Crypto RS256 JWT signer, isolate-cached Google OAuth2 token provider (55-minute TTL), `FcmPushSender`, and `buildAgentPushMessage(...)`.
- **Modify:** `apps/api/src/realtime/durable-object.ts` & `apps/api/src/worker-app.ts` — add RPC `hasActiveConnections(): Promise<boolean>` to `RealtimeHub` and wire `WorkerPushDispatcher` via `ctx.waitUntil(...)`.
- **Modify:** `apps/api/src/middleware/auth.ts`, `apps/api/src/app.ts`, `apps/api/src/mcp/server.ts`, `apps/api/src/mcp/write-tools.ts` — register `devicesModule` and flush coalesced agent push summaries post-commit.
- **Modify:** `packages/api-spec/openapi.json` & `packages/api-client-dart/` — regenerated via `mise run gen`.
- **Modify:** `apps/mobile/pubspec.yaml`, `apps/mobile/android/settings.gradle.kts`, `apps/mobile/android/app/build.gradle.kts`, `apps/mobile/android/app/src/main/AndroidManifest.xml` — add `firebase_core`, `firebase_messaging`, `com.google.gms.google-services`, `POST_NOTIFICATIONS`, and default notification icon metadata (`@drawable/ic_stat_not`).
- **Create:** `apps/mobile/lib/core/notifications/push_payload.dart` — immutable `PushPayload` parser and pure `resolvePushRoute(PushPayload)` deep-link helper.
- **Create:** `apps/mobile/lib/core/notifications/push_providers.dart` — `@Riverpod(keepAlive: true)` `PushNotificationController` and injectable `PushMessagingGateway` adapter.
- **Modify:** `apps/mobile/lib/core/router/app_shell.dart` & `apps/mobile/lib/features/auth/providers/auth_controller.dart` — watch `pushNotificationControllerProvider` while authenticated and unregister token before sign-out.
- **Tests:** `apps/api/tests/modules/devices.test.ts`, `apps/api/tests/utils/fcm.test.ts`, `apps/api/tests/mcp/write-tools.test.ts`, `apps/mobile/test/core/notifications/push_payload_test.dart`, `apps/mobile/test/core/notifications/push_controller_test.dart`.

---

### Task 1: Add `device_push_tokens` Schema, Migration, and `readFcmConfig` (`apps/api`)

**Files:**

- Modify: `.gitignore`
- Create: `apps/api/src/db/schema/devices.ts`
- Modify: `apps/api/src/db/schema/index.ts`
- Modify: `apps/api/src/utils/env.ts`
- Create: `apps/api/drizzle/<generated>/migration.sql`
- Test: `apps/api/tests/db/schema.test.ts`, `apps/api/tests/utils/env.test.ts`

**Interfaces:**

- Produces:
  - `devicePlatform` pgEnum (`['android']`) and `devicePushTokens` table (`id`, `userId`, `token`, `platform`, `lastSeenAt`, `...baseColumns`, partial unique index `device_push_tokens_active_token_uidx` on `token` `WHERE deleted_at IS NULL`, index on `(user_id, deleted_at)`).
  - `FcmConfig`: `{ projectId: string; clientEmail: string; privateKey: string }`
  - `readFcmConfig(environment: Record<string, string | undefined>): FcmConfig | undefined` (returns `undefined` when none of the 3 vars are set; throws `ConfigError` if partially configured; replaces literal `\\n` with `\n` in `privateKey`).

- [ ] **Step 1: Write failing schema & env tests**

In `apps/api/tests/db/schema.test.ts`, assert `devicePushTokens` defines snake_case columns (`user_id`, `token`, `platform`, `last_seen_at`, shared `baseColumns`) and partial unique index on `token`.
In `apps/api/tests/utils/env.test.ts`, assert `readFcmConfig({})` returns `undefined`, partial vars throw `ConfigError`, and full vars normalize `\\n` in `API_FCM_PRIVATE_KEY`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/db/schema.test.ts tests/utils/env.test.ts`
Expected: FAIL because `devicePushTokens` and `readFcmConfig` do not exist yet.

- [ ] **Step 3: Implement `devices.ts`, export in `schema/index.ts`, add `readFcmConfig`, and generate migration**

1. Create `apps/api/src/db/schema/devices.ts` and export from `apps/api/src/db/schema/index.ts`.
2. Add `FcmConfig` and `readFcmConfig` to `apps/api/src/utils/env.ts`.
3. Run `mise run db:generate -- --name device_push_tokens` and inspect the generated SQL (ensure all identifiers are `snake_case` and partial unique index `WHERE deleted_at IS NULL` is present).

- [ ] **Step 4: Run tests to verify pass**

Run: `bun test --cwd apps/api tests/db/schema.test.ts tests/db/migration.test.ts tests/utils/env.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git checkout -b feat/fcm-push-notifications
git add .gitignore apps/api/src/db/schema/ apps/api/src/utils/env.ts apps/api/drizzle/ apps/api/tests/db/ apps/api/tests/utils/env.test.ts
git commit -m "feat(api): add device_push_tokens schema, migration, and FCM env config"
```

---

### Task 2: Add Human-Only `devices` API Module (`POST`/`DELETE /devices/push-token`) & Regenerate Contract

**Files:**

- Create: `apps/api/src/modules/devices/model.ts`
- Create: `apps/api/src/modules/devices/service.ts`
- Create: `apps/api/src/modules/devices/index.ts`
- Modify: `apps/api/src/app.ts`
- Modify: `packages/api-spec/openapi.json` (generated)
- Modify: `packages/api-client-dart/` (generated)
- Test: `apps/api/tests/modules/devices.test.ts`

**Interfaces:**

- Consumes: `devicePushTokens` from `src/db/schema`, `withAuthenticatedDb` (`{ requireHuman: true }`) from `src/middleware/auth.ts`.
- Produces:
  - `RegisterPushTokenBodySchema`: `{ token: z.string().trim().min(20).max(512), platform: z.enum(['android']).default('android') }`
  - `UnregisterPushTokenBodySchema`: `{ token: z.string().trim().min(20).max(512) }`
  - `PushTokenResponseSchema`: `{ registered: z.literal(true) }` / `{ removed: z.literal(true) }`
  - `DevicesService`: `registerPushToken(db, actor, body)`, `unregisterPushToken(db, userId, token)`, `listActiveTokensForUser(db, userId)`, `markTokenInvalid(db, token)`.
  - `devicesModule(acquireDb, authOptions)` mounted in `src/app.ts`.

- [ ] **Step 1: Write failing unit & route tests in `apps/api/tests/modules/devices.test.ts`**

Test:

1. `POST /devices/push-token` and `DELETE /devices/push-token` reject unauthenticated requests (`401`) and agent `not_` API keys (`403`, Review Focus #1).
2. `POST /devices/push-token` rejects empty/short tokens (`422`).
3. `DevicesService.registerPushToken` is idempotent for the same user and soft-deletes any active row for the same token owned by a different user before inserting (Review Focus #2).
4. `DevicesService.unregisterPushToken` only soft-deletes rows matching `(userId, token)` and leaves other users' tokens untouched (Review Focus #2).

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/modules/devices.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `modules/devices/{model,service,index}.ts`, mount in `app.ts`, and regenerate spec + Dart client**

1. Implement `model.ts`, `service.ts`, and `index.ts` following `AGENTS.md` Rule 5-6 (`snake_case` wire JSON, Zod 4).
2. Mount `devicesModule(acquireDb, options)` in `apps/api/src/app.ts`.
3. Run `mise run gen` to update `packages/api-spec/openapi.json` and `packages/api-client-dart/`.

- [ ] **Step 4: Run tests and Dart client checks**

Run: `bun test --cwd apps/api tests/modules/devices.test.ts tests/app.test.ts; mise run dart-client:analyze; mise run dart-client:test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/devices/ apps/api/src/app.ts apps/api/tests/modules/devices.test.ts packages/api-spec/ packages/api-client-dart/
git commit -m "feat(api): add human-only push token endpoints and regenerate API contract"
```

---

### Task 3: Implement Lightweight Web Crypto FCM HTTP v1 Sender (`apps/api/src/utils/fcm.ts`)

**Files:**

- Create: `apps/api/src/utils/fcm.ts`
- Test: `apps/api/tests/utils/fcm.test.ts`

**Interfaces:**

- Consumes: `FcmConfig` from `src/utils/env.ts`, `RealtimeEventType`, `RealtimeEventAction` from `src/utils/realtime.ts`.
- Produces:
  - `AgentPushSummary`: `{ projectId: string; projectName: string; entityType: RealtimeEventType; action: RealtimeEventAction; toolAction: string; entityId: string; count: number; actorLabel: string; statusAfter?: 'todo' | 'doing' | 'done' }`
  - `FcmPushPayload`: `{ title: string; body: string; collapseKey: string; tag: string; data: { type: RealtimeEventType; action: RealtimeEventAction; project_id: string; entity_id: string } }`
  - `buildAgentPushPayload(summary: AgentPushSummary): FcmPushPayload` (pure en-US copy formatter covering all 17 MCP write tools:
    - Projects: `create_project` -> `created project <projectName>`, `update_project` -> `updated project <projectName>`, `delete_project` -> `deleted project <projectName>` (title `Not`, tag `agent:project:<projectId>`).
    - Tasks: `create_task` -> `added a task` (`added <n> tasks`), `duplicate_task` -> `duplicated a task` (`duplicated <n> tasks`), `update_task` -> `moved a task to <Todo|Doing|Done>` when `statusAfter` is set else `updated a task` (`updated <n> tasks`), `move_task` -> `moved a task to another project`, `reorder_tasks` -> `reordered tasks`, `delete_task` -> `deleted a task` (`deleted <n> tasks`) (title `<projectName>`, tag `agent:<projectId>:task`).
    - Notes: `create_note` -> `added a note` (`added <n> notes`), `update_note` -> `updated a note` (`updated <n> notes`), `append_to_note` -> `appended to a note`, `move_note` -> `moved a note to another project`, `restore_note_revision` -> `restored a note revision`, `delete_note` -> `deleted a note` (`deleted <n> notes`) (title `<projectName>`, tag `agent:<projectId>:note`).
    - Links: `link_task_note` -> `linked a note to a task` (`linked <n> notes to tasks`), `unlink_task_note` -> `unlinked a note from a task` (`unlinked <n> notes from tasks`) (title `<projectName>`, tag `agent:<projectId>:link`).
    - Fallback for unknown `toolAction`: `<actorLabel> updated <projectName>`.)
  - `createFcmClient(config: FcmConfig, options?: { fetchImpl?: typeof fetch; now?: () => number })` with `sendToToken(token: string, payload: FcmPushPayload): Promise<'sent' | 'invalid_token' | 'failed'>` that signs RS256 JWT via `crypto.subtle`, caches Google OAuth2 access token for 55 minutes, and detects `UNREGISTERED` / `INVALID_ARGUMENT` responses.

- [ ] **Step 1: Write failing unit tests in `apps/api/tests/utils/fcm.test.ts`**

Using an ephemeral RSA key generated via `crypto.subtle.generateKey` and a fake `fetchImpl`:

1. `buildAgentPushPayload` formats single and bulk agent copy across all 17 MCP tool actions (including `duplicate_task`, `reorder_tasks`, `update_task` with `statusAfter`, `append_to_note`, `move_note`, `restore_note_revision`, `unlink_task_note`), sets `collapseKey`/`tag`, and never includes note body/task description fields.
2. `createFcmClient.sendToToken` exchanges RS256 JWT for an OAuth2 token once and reuses the cached token across consecutive sends within 55 minutes.
3. Returns `'invalid_token'` on FCM `404` (`UNREGISTERED`) or `400` (`INVALID_ARGUMENT`), and returns `'failed'` (without throwing) on `500` or network errors (Review Focus #3).

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/utils/fcm.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `apps/api/src/utils/fcm.ts`**

Implement PEM PKCS#8 import (`crypto.subtle.importKey`), base64url JWT signing (`RSASSA-PKCS1-v1_5` SHA-256), OAuth2 token cache (`https://oauth2.googleapis.com/token` with scope `https://www.googleapis.com/auth/firebase.messaging`), and FCM HTTP v1 POST (`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`) with Android `priority: 'high'`, `collapse_key`, and `notification.tag`.

- [ ] **Step 4: Run test to verify pass**

Run: `bun test --cwd apps/api tests/utils/fcm.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/fcm.ts apps/api/tests/utils/fcm.test.ts
git commit -m "feat(api): add Web Crypto FCM HTTP v1 sender with OAuth2 token cache"
```

---

### Task 4: Wire Foreground Suppression (`RealtimeHub`) and Post-Commit MCP Push Dispatch

**Files:**

- Modify: `apps/api/src/realtime/durable-object.ts`
- Modify: `apps/api/src/worker-app.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Modify: `apps/api/src/app.ts`
- Modify: `apps/api/src/mcp/server.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Consumes: `DevicesService` (`listActiveTokensForUser`, `markTokenInvalid`), `createFcmClient`, `buildAgentPushPayload`, `readFcmConfig`.
- Produces:
  - `RealtimeHub.hasActiveConnections(): Promise<boolean>` (`this.ctx.getWebSockets().length > 0`).
  - `PushDispatcher`: `{ dispatchAgentSummary(userId: string, summary: AgentPushSummary): Promise<void> | void }` passed through `AuthProviderOptions.pushDispatcher`.
  - Worker implementation in `worker-app.ts`: runs inside `store.ctx.waitUntil(...)`, skips delivery if `await stub.hasActiveConnections()` is `true`, loads active tokens via `withDb(acquireHyperdriveDb, ...)`, sends via `createFcmClient`, and soft-deletes tokens returning `'invalid_token'`.
  - Post-commit flush in `mcp/write-tools.ts`: aggregates pending activity events per `(projectId, eventType, toolAction)` inside `withTransaction` (preserving `statusAfter` when `input.beforeSnapshot?.status !== input.afterSnapshot?.status`), looks up project name once if needed, and calls `pushDispatcher.dispatchAgentSummary(...)` only after transaction commit (never on `dry_run: true`, never on rollback).

- [ ] **Step 1: Write failing tests in `apps/api/tests/mcp/write-tools.test.ts`**

Test:

1. Executing `create_task` via MCP dispatches 1 `AgentPushSummary` (`actorLabel`, `projectId`, `entityType: 'task.changed'`, `action: 'created'`, `toolAction: 'create_task'`, `count: 1`) after transaction commit.
2. `dry_run: true` and rolled-back transactions dispatch zero pushes (Review Focus #4).
3. A throwing `pushDispatcher` does not fail the MCP tool response (Review Focus #3).

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `hasActiveConnections`, `WorkerPushDispatcher`, and post-commit MCP dispatch**

1. Add `hasActiveConnections(): Promise<boolean>` to `RealtimeHub` (`durable-object.ts`) and `RealtimeHubStubLike` (`worker-app.ts`).
2. Add optional `pushDispatcher?: PushDispatcher` to `AuthProviderOptions`, `CreateAppOptions`, `createNotMcpHandler`, and `registerWriteTools`.
3. Wire `workerPushDispatcher` in `worker-app.ts` reading `API_FCM_*` via `readFcmConfig` (lazy, cached per isolate), checking `hasActiveConnections()`, sending to all active tokens for `userId`, and calling `DevicesService.markTokenInvalid` on `'invalid_token'`.

- [ ] **Step 4: Run full API checks and Worker build**

Run: `mise run api:typecheck; mise run api:test; mise run api:build:worker`
Expected: All API tests pass and `Built dist/worker.js` cleanly.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/ apps/api/tests/
git commit -m "feat(api): dispatch collapsed FCM pushes after MCP commits with foreground suppression"
```

---

### Task 5: Configure Mobile Firebase/Android Gradle and Add `PushPayload` Deep-Link Router (TDD)

**Files:**

- Modify: `apps/mobile/pubspec.yaml` (via `flutter pub add firebase_core firebase_messaging`)
- Modify: `apps/mobile/android/settings.gradle.kts`
- Modify: `apps/mobile/android/app/build.gradle.kts`
- Modify: `apps/mobile/android/app/src/main/AndroidManifest.xml`
- Create: `apps/mobile/lib/core/notifications/push_payload.dart`
- Test: `apps/mobile/test/core/notifications/push_payload_test.dart`

**Interfaces:**

- Consumes: `AppRoutes` from `lib/core/router/app_routes.dart`.
- Produces:
  - `PushPayload`: `{ type: String, action: String, projectId: String, entityId: String }` with `PushPayload.tryParse(Map<String, dynamic> data)`.
  - `resolvePushRoute(PushPayload payload): String` (maps `project.changed`/`task.changed`/`link.changed` -> `AppRoutes.projectBoard(projectId)`, `note.changed` -> `AppRoutes.noteDetail(entityId)` when `action != 'deleted'` else `AppRoutes.projectBoard(projectId)`).

- [ ] **Step 1: Add Firebase dependencies via official CLI and configure Android Gradle + Manifest**

1. Run: `cd apps/mobile; flutter pub add firebase_core firebase_messaging`
2. Add `id("com.google.gms.google-services") version "4.4.2" apply false` to `apps/mobile/android/settings.gradle.kts` and apply `id("com.google.gms.google-services")` conditionally when `file("google-services.json").exists()` in `apps/mobile/android/app/build.gradle.kts` (so CI without `google-services.json` still builds cleanly).
3. Add `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` and `<meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_not" />` to `AndroidManifest.xml`.

- [ ] **Step 2: Write failing unit tests in `apps/mobile/test/core/notifications/push_payload_test.dart`**

Test:

1. `PushPayload.tryParse` parses valid `{ type, action, project_id, entity_id }` and returns `null` for missing/empty/malformed fields (Review Focus #5).
2. `resolvePushRoute` returns `/projects/<projectId>` for task/project/link changes and deleted notes, and `/notes/<entityId>` for created/updated notes.

- [ ] **Step 3: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/core/notifications/push_payload_test.dart`
Expected: FAIL.

- [ ] **Step 4: Implement `apps/mobile/lib/core/notifications/push_payload.dart` and verify pass**

Run: `cd apps/mobile; flutter test test/core/notifications/push_payload_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/pubspec.yaml apps/mobile/pubspec.lock apps/mobile/android/ apps/mobile/lib/core/notifications/push_payload.dart apps/mobile/test/core/notifications/push_payload_test.dart
git commit -m "feat(mobile): configure Firebase Android push and add PushPayload router helper"
```

---

### Task 6: Implement Mobile `PushNotificationController` & Lifecycle Wiring (TDD)

**Files:**

- Create: `apps/mobile/lib/core/notifications/push_providers.dart`
- Modify: `apps/mobile/lib/main.dart`
- Modify: `apps/mobile/lib/core/router/app_shell.dart`
- Modify: `apps/mobile/lib/features/auth/providers/auth_controller.dart`
- Test: `apps/mobile/test/core/notifications/push_controller_test.dart`

**Interfaces:**

- Consumes: `PushPayload`, `resolvePushRoute`, `apiClientProvider`, `authControllerProvider`, `syncEngineProvider`, `appRouterProvider`.
- Produces:
  - `PushMessagingGateway` abstract interface + `FirebasePushMessagingGateway` adapter (gracefully no-ops if Firebase is not initialized).
  - `PushTokenRegistrar` coordinator class + `pushNotificationControllerProvider` (`@Riverpod(keepAlive: true)`):
    - On authenticated session: requests Android 13+ notification permission once (if undetermined), reads FCM token, calls `POST /devices/push-token`, and listens to `onTokenRefresh`.
    - On `onMessageOpenedApp` / `getInitialMessage`: triggers `SyncEngine.syncNow()` and navigates via `appRouter.go(route)` for valid `PushPayload`.
    - On sign-out (`AuthController.signOut`): calls `DELETE /devices/push-token` best-effort before clearing session token.

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/core/notifications/push_controller_test.dart`**

Using a fake `PushMessagingGateway`:

1. Authenticated start requests permission once, registers token once, and re-registers on `onTokenRefresh`.
2. Denied permission does not throw or loop prompts (Review Focus #5).
3. Tapping a notification triggers `syncNow()` and navigates to the resolved route; malformed data is safely ignored (Review Focus #5).
4. `unregisterCurrentToken()` calls `DELETE /devices/push-token` on sign-out and swallows network errors so sign-out never blocks (Review Focus #5).

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/core/notifications/push_controller_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `push_providers.dart`, run `mise run mobile:gen`, and wire `main.dart`, `app_shell.dart`, and `auth_controller.dart`**

1. Initialize `Firebase.initializeApp()` safely in `apps/mobile/lib/main.dart` (catch missing config in non-Firebase builds so local/test runs never crash).
2. Implement `push_providers.dart` and run `mise run mobile:gen`.
3. Watch `pushNotificationControllerProvider` in `AppShell.build` and call `unregisterCurrentToken()` inside `AuthController.signOut()` before clearing local auth token.

- [ ] **Step 4: Run tests and format**

Run: `cd apps/mobile; dart format lib/core/notifications/ lib/core/router/app_shell.dart lib/features/auth/providers/auth_controller.dart lib/main.dart test/core/notifications/; flutter test test/core/notifications/`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/ apps/mobile/test/core/notifications/
git commit -m "feat(mobile): add PushNotificationController with token lifecycle and deep-link handling"
```

---

### Task 7: Final Verification Gates & Deployment Readiness

**Files:**

- Verify all modified files across `apps/api`, `packages/api-spec`, `packages/api-client-dart`, and `apps/mobile`.

- [ ] **Step 1: Run full repository checks**

Run:

- `mise run lint`
- `mise run api:typecheck`
- `mise run api:test`
- `mise run api:build:worker`
- `mise run dart-client:analyze`
- `mise run dart-client:test`
- `git diff --exit-code packages/api-spec`
  Expected: All pass (exit 0).

- [ ] **Step 2: Run mobile tests and release/debug APK verification**

Run:

- `cd apps/mobile; flutter test test/core/notifications/ test/core/realtime/`
- `cd apps/mobile; flutter build apk --debug`
  Expected: All tests pass and APK builds with `google-services.json` applied.

- [ ] **Step 3: Pre-deploy production checklist**

1. Apply the new `device_push_tokens` Drizzle migration to Neon (`db-migrate` workflow or `mise run db:migrate`).
2. Confirm `API_FCM_PROJECT_ID`, `API_FCM_CLIENT_EMAIL`, and `API_FCM_PRIVATE_KEY` secrets are set on `not-api`.
3. Deploy Worker (`cd apps/api; bunx wrangler deploy`) and build the next mobile beta APK.
