# Dart API Client (`packages/api-client-dart`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create `packages/api-client-dart`, generate a standalone Dio + plain-DTO Dart client from `packages/api-spec/openapi.json` using `swagger_parser`, wire it into `apps/mobile`, and connect generation + drift checks into `mise.toml`.

**Architecture:** `packages/api-client-dart` is a pure Dart package (`name: not_api_client`, `publish_to: none`, Dart SDK `^3.14.4`) with `dio: ^5.11.1` as its sole runtime dependency and `swagger_parser` as its generator dev dependency. Using `generation.http_client: dio` and `generation.serializer: plain` produces self-contained, committed Dart code with zero `build_runner`, zero `retrofit`, and zero uncommitted `*.g.dart`/`*.freezed.dart` artifacts (`AGENTS.md` rules 4 and 22). `apps/mobile` consumes it via a path dependency (`../../packages/api-client-dart`).

**Tech Stack:** Dart 3.14.4, Flutter 3.50.4, `dio: ^5.11.1`, `swagger_parser: ^2.4.0` (OpenAPI 3.1.2 support verified via Context7), `lints` (or `flutter_lints` where appropriate), `mise`.

**Spec:** [PRODUCT.md](../../PRODUCT.md) (R8), [TASK.md](../../TASK.md) (Phase 1 Backend: OpenAPI export and Dart client), [AGENTS.md](../../AGENTS.md) (§4 monorepo structure, §5 commands, §6 quality gates, §7 rules 4, 22, 27, 34).

## Global Constraints

- Chat in Bahasa Indonesia; all code, identifiers, commits, PR descriptions, and docs in en-US (`AGENTS.md` rule 34).
- Zero manual edits to generated files under `packages/api-client-dart/lib/src/` (`AGENTS.md` rule 4).
- Zero `build_runner` output (`*.g.dart`, `*.freezed.dart`) committed (`AGENTS.md` rule 22).
- `packages/api-client-dart/lib/` is committed so `apps/mobile` builds cleanly without running the generator first (`AGENTS.md` rule 22).
- Zero code comments in hand-authored files, zero emojis, zero AI attribution (`AGENTS.md` rules 24, 32).
- Confirm new dependency addition (`swagger_parser` dev dep in `packages/api-client-dart`, `dio` runtime dep already used in `apps/mobile`) when approving this plan.
- Branch: create `feat/api-client-dart` from `main` (`9083deb`); never commit directly to `main`.

## Review Focus

1. **OpenAPI 3.1.2 compatibility with `swagger_parser` (`packages/api-spec/openapi.json`)**: `packages/api-spec/openapi.json` uses OpenAPI `3.1.2` with Zod-generated `anyOf`/nullable schemas, `enum: ["true", "false"]` query params, and `401`/`403`/`404`/`409`/`422`/`429` error responses. Generation must succeed cleanly without syntax errors or invalid Dart types -> Task 1 verification.
2. **Generated client matches every REST route and excludes `/mcp` and `/api/auth/*`**: generated client must expose operations for Projects, Tasks (including `/tasks/active`, move, duplicate, reorder), Notes, and Links, and must NOT expose `/mcp` or `/api/auth/*` -> Task 2 smoke test.
3. **`dart analyze` and `dart format` cleanliness on generated output**: generated code must pass `dart analyze` inside `packages/api-client-dart` and `flutter analyze` inside `apps/mobile` without errors -> Tasks 1 and 3 verification.
4. **JSON `snake_case` wire fidelity**: `fromJson`/`toJson` on generated DTOs must serialize `snake_case` keys (`project_id`, `expected_version`, `next_cursor`, `body_preview`, `body_markdown`, `created_by_label`) matching `packages/api-spec/openapi.json` -> Task 2 unit test.
5. **Reproducible generation & drift check**: running `mise run gen` twice must produce identical output (`git diff --exit-code packages/api-spec packages/api-client-dart`) -> Task 3 verification.

---

### Task 1: Scaffold `packages/api-client-dart` and Generate Client from OpenAPI Spec

**Files:**

- Create: `packages/api-client-dart/pubspec.yaml`
- Create: `packages/api-client-dart/analysis_options.yaml`
- Create: `packages/api-client-dart/swagger_parser.yaml`
- Create: `packages/api-client-dart/lib/not_api_client.dart`
- Generated (committed): `packages/api-client-dart/lib/src/**`
- Generated (committed): `packages/api-client-dart/pubspec.lock`

**Interfaces:**

- Consumes: `packages/api-spec/openapi.json` (OpenAPI 3.1.2)
- Produces: pure Dart package `not_api_client` exporting generated API client and DTOs from `package:not_api_client/not_api_client.dart`

- [x] **Step 1: Create branch `feat/api-client-dart` from `main` and scaffold package files**

Create `packages/api-client-dart/`:

- `pubspec.yaml`: `name: not_api_client`, `publish_to: none`, `environment: { sdk: '^3.14.4' }`, `dependencies: { dio: ^5.11.1 }`, `dev_dependencies: { swagger_parser: ^2.4.0, lints: ^6.0.0, test: ^1.25.0 }` (install via `dart pub add` inside `packages/api-client-dart` after creating minimal `pubspec.yaml`).
- `analysis_options.yaml`: includes `package:lints/recommended.yaml` and excludes `lib/src/**` only if needed for upstream lint noise (keep `dart analyze` strict on errors/warnings across all generated files).
- `swagger_parser.yaml`:

  ```yaml
  swagger_parser:
    schema_path: ../api-spec/openapi.json
    output_directory: lib/src
    generation:
      http_client: dio
      serializer: plain
      generate_docs: false
  ```

- [x] **Step 2: Install dependencies and generate the Dart client**

Run:

```bash
dart pub get --directory=packages/api-client-dart
dart run swagger_parser --directory=packages/api-client-dart
```
Expected: exit 0, generates pure Dart Dio client and plain DTOs into `packages/api-client-dart/lib/src/` with zero `*.g.dart` or `*.freezed.dart` files.

- [x] **Step 3: Export generated client from `packages/api-client-dart/lib/not_api_client.dart`**

Re-export the generated entrypoint (`export 'src/exports.dart';` or the exact barrel file emitted by `swagger_parser`). Verify no `*.g.dart` or `*.freezed.dart` files exist.

- [x] **Step 4: Run `dart analyze` on `packages/api-client-dart`**

Run: `dart analyze packages/api-client-dart`
Expected: `No issues found!` (zero errors, zero warnings).

- [x] **Step 5: Commit**

```bash
git add packages/api-client-dart
git commit -m "feat(api-client-dart): scaffold package and generate standalone Dio client from OpenAPI spec"
```

---

### Task 2: Add Contract & Serialization Smoke Tests in `packages/api-client-dart`

**Files:**

- Create: `packages/api-client-dart/test/client_smoke_test.dart`

**Interfaces:**

- Consumes: `package:not_api_client/not_api_client.dart`, `package:dio/dio.dart`
- Produces: automated regression test verifying generated client construction, `snake_case` JSON round-trips, pagination envelope, and route coverage without network calls

- [x] **Step 1: Write `packages/api-client-dart/test/client_smoke_test.dart`**

Test using a custom Dio `HttpClientAdapter` (no live network):

- Instantiates the generated root API client with `Dio(BaseOptions(baseUrl: 'http://localhost:3001'))`.
- Calls a representative read operation (e.g. projects list) and verifies path `/projects`, query params (`include_archived`, `limit`, `cursor`), and `snake_case` response parsing (`items`, `next_cursor`, `is_inbox`, `created_by_label`, `version`).
- Verifies note summary DTO exposes `body_preview` (not `body_markdown`) and task/project DTOs round-trip `snake_case` keys accurately through `fromJson`/`toJson`.
- Verifies generated API surface contains Projects, Tasks (including active), Notes, and Links operations and excludes `/mcp` and `/api/auth/*`.

- [x] **Step 2: Run tests and analyzer**

Run:

```bash
dart test --directory=packages/api-client-dart
dart analyze packages/api-client-dart
```
Expected: all tests PASS, analyzer clean.

- [x] **Step 3: Commit**

```bash
git add packages/api-client-dart/test/client_smoke_test.dart
git commit -m "test(api-client-dart): add Dio adapter smoke tests for generated routes and snake_case DTOs"
```

---

### Task 3: Wire Path Dependency in `apps/mobile`, Update `mise.toml`, and Sync `TASK.md`

**Files:**

- Modify: `apps/mobile/pubspec.yaml`
- Modify: `apps/mobile/pubspec.lock`
- Modify: `mise.toml`
- Modify: `TASK.md`
- Modify: `docs/plans/2026-12-25-api-client-dart.md`

**Interfaces:**

- Consumes: `packages/api-client-dart` path dependency
- Produces:
  - `apps/mobile` depends on `not_api_client: { path: ../../packages/api-client-dart }`
  - `mise.toml` tasks:
    - `mobile:api-gen`: runs `dart run swagger_parser` in `packages/api-client-dart`
    - `gen`: depends on `["api:spec", "mobile:api-gen"]`
    - `dart-client:analyze` / `dart-client:test` (or wired into `mobile:analyze`/`test`)
    - Note on CI (`ci.yml`): keep Linux Bun CI fast and unchanged unless Flutter/Dart is added to `mise.toml` `[tools]` (document that local `mise run gen` + `dart-client:test` verifies drift while CI checks `packages/api-spec` drift).

- [x] **Step 1: Add path dependency in `apps/mobile/pubspec.yaml` and run `flutter pub get`**

Use `flutter pub add 'not_api_client:{"path":"../../packages/api-client-dart"}'` (or add under `dependencies` if PowerShell quoting fails, then run `flutter pub get`).

- [x] **Step 2: Update `mise.toml` tasks and `TASK.md`**

- Add `mobile:api-gen`, `dart-client:analyze`, and `dart-client:test` tasks in `mise.toml`.
- Update `gen` description and `depends = ["api:spec", "mobile:api-gen"]`.
- Tick `OpenAPI export and Dart client` in `TASK.md` (date `2026-12-25`).

- [x] **Step 3: Verify determinism, analysis, tests, and full existing gates**

Run in order (checking `$LASTEXITCODE` after each):

1. `dart run swagger_parser` in `packages/api-client-dart` -> `git diff --exit-code packages/api-client-dart/lib/src` (idempotent!)
2. `dart analyze packages/api-client-dart`
3. `dart test` in `packages/api-client-dart`
4. `flutter analyze` in `apps/mobile`
5. `flutter test` in `apps/mobile`
6. `bun run lint` (Biome + `@shadcn/lint`)
7. `mise run api:spec` -> `git diff --exit-code packages/api-spec`

Expected: all exit 0, zero failures, zero drift.

- [x] **Step 4: Commit**

```bash
git add apps/mobile/pubspec.yaml apps/mobile/pubspec.lock mise.toml TASK.md docs/plans/2026-12-25-api-client-dart.md
git commit -m "chore(mobile): wire not_api_client path dependency, mise tasks, and TASK.md"
```
