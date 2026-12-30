# Realtime WebSocket Updates (Cloudflare Durable Objects + Mobile) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver real-time updates from the Not API and MCP server to connected Flutter Android clients using Cloudflare Durable Objects with WebSocket Hibernation and RPC broadcasting, while keeping the API runtime-agnostic (Workers + Bun/Docker) and adding zero new Flutter dependencies.

**Architecture:** A SQLite-backed `RealtimeHub` Durable Object (addressed deterministically per user via `env.REALTIME_HUB.getByName("user:<userId>")`) manages hibernatable WebSocket connections with edge-level `ping`/`pong` auto-response (`setWebSocketAutoResponse`, zero compute wake-up). Mutating HTTP routes and MCP write tools emit tiny snake_case invalidation events through a runtime-agnostic `RealtimePublisher` interface (`ctx.waitUntil(stub.broadcast(...))` on Workers; no-op/in-memory on Bun/tests). On mobile, a `dart:io` `WebSocket` client authenticates via `Authorization: Bearer` header (never query string), handles exponential-backoff reconnect and app lifecycle pause/resume, and debounces incoming events (`300ms`) into `SyncEngine.syncNow()`.

**Tech Stack:** Cloudflare Workers, Durable Objects (`new_sqlite_classes`, WebSocket Hibernation API, RPC), Wrangler (`wrangler.jsonc`), ElysiaJS 2 RC, Bun (`bun test`), Flutter/Dart (`dart:io` `WebSocket`, Riverpod 3 `@riverpod`, `connectivity_plus`, `WidgetsBindingObserver`).

**Spec:** User request for real-time WebSocket updates on Cloudflare infrastructure (backend + mobile) grounded in `durable-objects` and `workers-best-practices` skills, governed by `AGENTS.md` (Rules 1-3, 11, 15, 17-20, 26-34).

## Global Constraints

- **One app, two runtimes (AGENTS.md Rule 11):** `apps/api/src/app.ts` and domain modules must never import `cloudflare:workers`. Keep `DurableObject` and `cloudflare:workers` strictly inside `apps/api/src/worker.ts` and `apps/api/src/realtime/durable-object.ts`.
- **SQLite-backed Durable Object for Free plan:** Configure `migrations: [{ tag: "v1", new_sqlite_classes: ["RealtimeHub"] }]` in `apps/api/wrangler.jsonc`, and enable `observability.traces.enabled: true`.
- **No tokens in WebSocket URLs:** Authenticate `GET /realtime` using `Authorization: Bearer <token>` or session `Cookie` via `resolveActor(..., { requireHuman: true })` before forwarding to the Durable Object. Never accept `?token=...`.
- **Thin invalidation events only:** Broadcast only `{ type, action, project_id, entity_id, version, timestamp }` (`snake_case`). Never transmit note bodies, task descriptions, or secrets over WebSocket.
- **Zero new Flutter dependencies:** Use Dart's built-in `dart:io` `WebSocket` behind an injectable interface for unit testing.
- **Zero code comments, zero AI attribution, zero emojis:** All code, identifiers, commits, and docs in en-US.

## Review Focus

1. **Unauthenticated or agent-key WebSocket upgrade:** `GET /realtime` without a valid human session (or with an agent `not_` API key) must return `401` / `403` with `SECURITY_HEADERS` before touching `env.REALTIME_HUB`. (Pinned in Task 2)
2. **Stale/revoked session on reconnect:** If the WebSocket upgrade returns HTTP `401` (or auth state signs out), `RealtimeClient` must stop reconnecting immediately instead of looping infinitely. (Pinned in Task 5)
3. **Hibernation & `ping`/`pong` zero-wake:** `RealtimeHub` must register `setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'))` in its constructor and use `this.ctx.getWebSockets()` during `broadcast` so sockets survive hibernation without losing references. (Pinned in Task 2)
4. **Broadcast failure isolation:** A Durable Object RPC error during `realtimePublisher.publish(...)` must never fail or roll back a successful HTTP or MCP database write. (Pinned in Task 3)
5. **Event storm debouncing & background pause on Android:** Receiving 15 rapid MCP events (e.g., bulk task creation) must coalesce into 1 `SyncEngine.syncNow()` call (`300ms` debounce), and moving the app to `AppLifecycleState.paused` must close the socket cleanly to preserve battery. (Pinned in Task 5 & Task 6)

## File Structure

- **Create:** `apps/api/src/utils/realtime.ts` — runtime-agnostic `RealtimeEvent`, `RealtimePublisher`, `NoopRealtimePublisher`, and helper `safePublishRealtime`.
- **Create:** `apps/api/src/realtime/durable-object.ts` — `RealtimeHub` (`DurableObject`) using WebSocket Hibernation (`acceptWebSocket`, `setWebSocketAutoResponse`, `webSocketMessage`, `webSocketClose`, `webSocketError`, and RPC `broadcast(payload: string)`).
- **Modify:** `apps/api/wrangler.jsonc` — add `durable_objects` binding `REALTIME_HUB`, `migrations` (`new_sqlite_classes: ["RealtimeHub"]`), and `observability.traces.enabled: true`.
- **Modify:** `apps/api/src/worker.ts` — export `RealtimeHub`, handle `GET /realtime` WebSocket upgrade with `resolveActor` (`requireHuman: true`), and wire `WorkerRealtimePublisher` using `ctx.waitUntil(...)`.
- **Modify:** `apps/api/src/app.ts` — accept optional `realtimePublisher` in `CreateAppOptions` and pass it into mutating modules and MCP server.
- **Modify:** `apps/api/src/modules/{projects,tasks,notes,links,agent-activity,trash}/index.ts` and `apps/api/src/mcp/write-tools.ts` — emit invalidation events after successful writes via `safePublishRealtime`.
- **Create:** `apps/mobile/lib/core/realtime/realtime_event.dart` — immutable `RealtimeEvent` parser (`fromJson`).
- **Create:** `apps/mobile/lib/core/realtime/realtime_client.dart` — `dart:io` `WebSocket` manager with Bearer header auth, 45s `ping`, exponential backoff reconnect, and clean `pause()`/`resume()`/`disconnect()`.
- **Create:** `apps/mobile/lib/core/realtime/realtime_providers.dart` — `@Riverpod(keepAlive: true)` `realtimeController` coordinating `AuthController`, `connectivityProvider`, `AppLifecycleListener`, `300ms` debounce, and `SyncEngine.syncNow()`.
- **Modify:** `apps/mobile/lib/core/router/app_shell.dart` — watch/bind `realtimeControllerProvider` while authenticated.
- **Tests:** `apps/api/tests/utils/realtime.test.ts`, `apps/api/tests/realtime/durable-object.test.ts`, `apps/mobile/test/core/realtime/realtime_client_test.dart`, `apps/mobile/test/core/realtime/realtime_controller_test.dart`.

---

### Task 1: Add Runtime-Agnostic `RealtimeEvent` and `RealtimePublisher` (`apps/api`)

**Files:**

- Create: `apps/api/src/utils/realtime.ts`
- Test: `apps/api/tests/utils/realtime.test.ts`

**Interfaces:**

- Produces:
  - `RealtimeEvent`: `{ type: 'project.changed' | 'task.changed' | 'note.changed' | 'link.changed'; action: 'created' | 'updated' | 'deleted' | 'moved' | 'reordered' | 'reverted'; project_id: string; entity_id: string; version?: number; timestamp: string }`
  - `RealtimePublisher`: `{ publishToUser(userId: string, event: RealtimeEvent): Promise<void> | void }`
  - `NoopRealtimePublisher`
  - `safePublishRealtime(publisher: RealtimePublisher | undefined, userId: string, event: RealtimeEvent): void` (catches sync/async errors and logs without throwing).

- [ ] **Step 1: Write failing unit tests in `apps/api/tests/utils/realtime.test.ts`**

Test:

1. `createRealtimeEvent(...)` produces snake_case JSON with ISO UTC `timestamp` and no extra content fields.
2. `safePublishRealtime` invokes `publishToUser` and swallows rejected promises without throwing.

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/utils/realtime.test.ts`
Expected: FAIL because `src/utils/realtime.ts` does not exist yet.

- [ ] **Step 3: Implement `apps/api/src/utils/realtime.ts`**

Implement `RealtimeEvent`, `RealtimePublisher`, `NoopRealtimePublisher`, `createRealtimeEvent`, and `safePublishRealtime` (zero `cloudflare:workers` imports).

- [ ] **Step 4: Run test to verify pass**

Run: `bun test --cwd apps/api tests/utils/realtime.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/realtime.ts apps/api/tests/utils/realtime.test.ts
git commit -m "feat(api): add runtime-agnostic realtime event contract and publisher"
```

---

### Task 2: Implement `RealtimeHub` Durable Object, `wrangler.jsonc`, and `/realtime` Upgrade in `worker.ts`

**Files:**

- Create: `apps/api/src/realtime/durable-object.ts`
- Modify: `apps/api/wrangler.jsonc`
- Modify: `apps/api/src/worker.ts`
- Test: `apps/api/tests/realtime/durable-object.test.ts`

**Interfaces:**

- Consumes: `RealtimeEvent`, `RealtimePublisher` from `src/utils/realtime.ts`, `resolveActor` from `src/middleware/auth.ts`.
- Produces:
  - `RealtimeHub` Durable Object class (exported from `src/worker.ts`) with `fetch(request)` (WebSocket upgrade via `WebSocketPair` + `this.ctx.acceptWebSocket(server)`), `setWebSocketAutoResponse('ping', 'pong')`, `webSocketMessage`, `webSocketClose`, `webSocketError`, and RPC `broadcast(payload: string): Promise<number>`.
  - `GET /realtime` upgrade route in `worker.ts` requiring authenticated human session (`requireHuman: true`), returning `401`/`403` with `SECURITY_HEADERS` on auth failure and `426` if `Upgrade: websocket` header is missing.

- [ ] **Step 1: Write failing unit tests in `apps/api/tests/realtime/durable-object.test.ts`**

Using a lightweight fake `DurableObjectState` (`acceptWebSocket`, `getWebSockets`, `setWebSocketAutoResponse`), test:

1. `broadcastRealtimePayload(sockets, payload)` sends to all open sockets and ignores/closes dead sockets without throwing.
2. `isWebSocketUpgradeRequest(request)` validates `GET` and `Upgrade: websocket` (case-insensitive).
3. `RealtimeHub` helper validates `ping`/`pong` auto-response setup and rejects oversized/unknown client frames cleanly.

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/realtime/durable-object.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `apps/api/src/realtime/durable-object.ts`, update `wrangler.jsonc` and `worker.ts`**

1. In `apps/api/src/realtime/durable-object.ts`:
   - Export pure helpers (`broadcastRealtimePayload`, `isWebSocketUpgradeRequest`) for Bun unit testing alongside `export class RealtimeHub extends DurableObject`.
   - In constructor: `this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'))`.
   - In `fetch(request)`: verify `isWebSocketUpgradeRequest(request)`, create `new WebSocketPair()`, call `this.ctx.acceptWebSocket(server)`, return `new Response(null, { status: 101, webSocket: client })`.
   - In `broadcast(payload: string)`: iterate `this.ctx.getWebSockets()` and call `broadcastRealtimePayload`.
2. In `apps/api/wrangler.jsonc`:
   - Add `"durable_objects": { "bindings": [{ "name": "REALTIME_HUB", "class_name": "RealtimeHub" }] }`.
   - Add `"migrations": [{ "tag": "v1", "new_sqlite_classes": ["RealtimeHub"] }]`.
   - Update `"observability": { "enabled": true, "traces": { "enabled": true } }`.
3. In `apps/api/src/worker.ts`:
   - Re-export `export { RealtimeHub } from './realtime/durable-object'`.
   - Update `fetch: async (request: Request, workerEnv: WorkerEnv, ctx: ExecutionContext)` to:
     - Intercept `GET /realtime`: authenticate via `resolveActor` (`requireHuman: true`), return `401`/`403` with `SECURITY_HEADERS` on failure, `426` if not a WebSocket upgrade, otherwise forward to `workerEnv.REALTIME_HUB.getByName(\`user:${actor.userId}\`).fetch(request)`.
     - Pass a per-request `RealtimePublisher` backed by `ctx.waitUntil(workerEnv.REALTIME_HUB.getByName(\`user:${userId}\`).broadcast(JSON.stringify(event)))` (using AsyncLocalStorage or request-scoped binding holder without leaking across requests).

- [ ] **Step 4: Run tests and verify Worker bundle build**

Run: `bun test --cwd apps/api tests/realtime/durable-object.test.ts; mise run api:typecheck; mise run api:build:worker`
Expected: PASS and `Built dist/worker.js` cleanly exporting `RealtimeHub`.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/realtime/durable-object.ts apps/api/wrangler.jsonc apps/api/src/worker.ts apps/api/tests/realtime/durable-object.test.ts
git commit -m "feat(api): add RealtimeHub Durable Object with WebSocket Hibernation and /realtime upgrade"
```

---

### Task 3: Wire `RealtimePublisher` into HTTP Routes and MCP Write Tools

**Files:**

- Modify: `apps/api/src/app.ts`
- Modify: `apps/api/src/modules/projects/index.ts`
- Modify: `apps/api/src/modules/tasks/index.ts`
- Modify: `apps/api/src/modules/notes/index.ts`
- Modify: `apps/api/src/modules/links/index.ts`
- Modify: `apps/api/src/modules/agent-activity/index.ts`
- Modify: `apps/api/src/modules/trash/index.ts`
- Modify: `apps/api/src/mcp/server.ts`
- Modify: `apps/api/src/mcp/write-tools.ts`
- Modify: `apps/api/src/mcp/project-write-tools.ts`
- Modify: `apps/api/src/mcp/task-write-tools.ts`
- Modify: `apps/api/src/mcp/note-link-write-tools.ts`
- Test: `apps/api/tests/mcp/write-tools.test.ts`

**Interfaces:**

- Consumes: `RealtimePublisher`, `createRealtimeEvent`, `safePublishRealtime` from `src/utils/realtime.ts`.
- Produces: Every mutating HTTP route and MCP write tool (excluding `dry_run: true`) emits a thin `RealtimeEvent` for `actor.userId` after the DB transaction commits.

- [ ] **Step 1: Add failing test in `apps/api/tests/mcp/write-tools.test.ts`**

Verify that executing `create_task` emits `{ type: 'task.changed', action: 'created', project_id, entity_id, version }` via `realtimePublisher`, while `dry_run: true` emits zero events, and a throwing `realtimePublisher` does not fail the tool response.

- [ ] **Step 2: Run test to verify failure**

Run: `bun test --cwd apps/api tests/mcp/write-tools.test.ts`
Expected: FAIL.

- [ ] **Step 3: Wire `realtimePublisher` into `app.ts`, HTTP modules, and MCP write tools**

1. Add `realtimePublisher?: RealtimePublisher` to `CreateAppOptions` and `AuthProviderOptions` (or pass explicitly to modules and `createNotMcpHandler`).
2. Emit `safePublishRealtime(publisher, actor.userId, createRealtimeEvent(...))` right after successful mutations in:
   - Projects routes & MCP project write tools (`project.changed`)
   - Tasks routes & MCP task write tools (`task.changed`)
   - Notes routes & MCP note write tools (`note.changed`)
   - Links routes & MCP link write tools (`link.changed`)
   - Agent activity revert & Trash restore (`reverted` / `updated`)
3. Never emit during `dry_run: true` or before transaction commit.

- [ ] **Step 4: Run full API test suite and typecheck**

Run: `mise run api:typecheck; mise run api:test; mise run api:build:worker`
Expected: All API tests pass (0 failures) and Worker builds cleanly.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/ apps/api/tests/
git commit -m "feat(api): emit realtime invalidation events from HTTP routes and MCP write tools"
```

---

### Task 4: Implement Mobile `RealtimeEvent` and `RealtimeClient` (`dart:io` `WebSocket`)

**Files:**

- Create: `apps/mobile/lib/core/realtime/realtime_event.dart`
- Create: `apps/mobile/lib/core/realtime/realtime_client.dart`
- Test: `apps/mobile/test/core/realtime/realtime_client_test.dart`

**Interfaces:**

- Produces:
  - `RealtimeEvent` (`type`, `action`, `projectId`, `entityId`, `version`, `timestamp`) with `RealtimeEvent.tryParse(String raw)`.
  - `RealtimeSocket` abstract interface + `DartIoRealtimeSocket` adapter around `dart:io` `WebSocket.connect(uri, headers: { 'Authorization': 'Bearer $token' })`.
  - `RealtimeClient` with `Stream<RealtimeEvent> get events`, `connect()`, `pause()`, `resume()`, `disconnect()`, 45s `'ping'` heartbeat, and exponential backoff (`1s..30s`) that stops permanently on `401 Unauthorized`.

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/core/realtime/realtime_client_test.dart`**

Using a fake `RealtimeSocketFactory`:

1. `buildRealtimeWebSocketUri('https://api.not.muzone.my.id')` produces `wss://api.not.muzone.my.id/realtime` (and `http://10.0.2.2:3001` -> `ws://10.0.2.2:3001/realtime`).
2. Connects with `Authorization: Bearer <token>` header (never puts token in URI query string) and emits parsed `RealtimeEvent`s while ignoring `'pong'` frames and malformed JSON.
3. Reconnects with exponential backoff when socket drops unexpectedly.
4. Stops reconnecting immediately on `401` (`RealtimeAuthRejectedException`) or `pause()`/`disconnect()`.

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/core/realtime/realtime_client_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `realtime_event.dart` and `realtime_client.dart`**

Write clean, comment-free Dart using `dart:io` `WebSocket.connect` (zero new dependencies).

- [ ] **Step 4: Run test to verify pass**

Run: `cd apps/mobile; flutter test test/core/realtime/realtime_client_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/realtime/realtime_event.dart apps/mobile/lib/core/realtime/realtime_client.dart apps/mobile/test/core/realtime/realtime_client_test.dart
git commit -m "feat(mobile): add WebSocket RealtimeClient with Bearer auth, heartbeat, and backoff"
```

---

### Task 5: Wire `RealtimeController` Provider and `AppShell` Lifecycle

**Files:**

- Create: `apps/mobile/lib/core/realtime/realtime_providers.dart`
- Modify: `apps/mobile/lib/core/router/app_shell.dart`
- Test: `apps/mobile/test/core/realtime/realtime_controller_test.dart`

**Interfaces:**

- Consumes: `RealtimeClient`, `authControllerProvider`, `connectivityProvider`, `syncEngineProvider`, `tokenStorageProvider`.
- Produces: `realtimeControllerProvider` (`@Riverpod(keepAlive: true)`) that connects when signed in & online, pauses when app backgrounds (`AppLifecycleState.paused`), resumes on foreground (`AppLifecycleState.resumed`), disconnects on sign-out, and coalesces rapid events (`300ms` debounce) into `SyncEngine.syncNow()`.

- [ ] **Step 1: Write failing unit tests in `apps/mobile/test/core/realtime/realtime_controller_test.dart`**

Assert:

1. Emitting 10 rapid `RealtimeEvent`s within 100ms triggers `syncNow()` exactly once after the `300ms` debounce window.
2. Lifecycle transition `paused` calls `client.pause()` and `resumed` calls `client.resume()` + triggers a catch-up `syncNow()`.
3. Auth sign-out calls `client.disconnect()`.

- [ ] **Step 2: Run test to verify failure**

Run: `cd apps/mobile; flutter test test/core/realtime/realtime_controller_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement `realtime_providers.dart`, run `mise run mobile:gen`, and hook into `app_shell.dart`**

1. Implement `realtimeClientProvider` and `realtimeControllerProvider` in `apps/mobile/lib/core/realtime/realtime_providers.dart`.
2. Run `mise run mobile:gen` to generate `realtime_providers.g.dart`.
3. In `apps/mobile/lib/core/router/app_shell.dart`, watch `realtimeControllerProvider` inside `build` and forward `AppLifecycleListener` `onPause` / `onResume` events to `realtimeControllerProvider.notifier`.

- [ ] **Step 4: Run test to verify pass**

Run: `cd apps/mobile; flutter test test/core/realtime/`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/mobile/lib/core/realtime/realtime_providers.dart apps/mobile/lib/core/router/app_shell.dart apps/mobile/test/core/realtime/realtime_controller_test.dart
git commit -m "feat(mobile): wire RealtimeController with 300ms sync debounce and lifecycle handling"
```

---

### Task 6: Final Verification Gates (API, Worker Build, Mobile Tests & Debug APK)

**Files:**

- Verify all modified files across `apps/api` and `apps/mobile`.

- [ ] **Step 1: Run API checks and repo lint**

Run:

- `bunx biome format --write apps/api/src/ apps/api/tests/ docs/plans/2026-12-31-realtime-websocket-cloudflare-mobile.md`
- `mise run lint`
- `mise run api:typecheck`
- `mise run api:test`
- `mise run api:build:worker`
  Expected: All pass (exit 0).

- [ ] **Step 2: Run mobile format, analyzer, tests, and debug APK build**

Run:

- `cd apps/mobile; dart format lib/core/realtime/ lib/core/router/app_shell.dart test/core/realtime/`
- `cd apps/mobile; flutter analyze lib/core/realtime/ lib/core/router/app_shell.dart`
- `cd apps/mobile; flutter test test/core/realtime/`
- `cd apps/mobile; flutter build apk --debug`
  Expected: `No issues found!`, all tests pass, and `app-debug.apk` builds cleanly.
