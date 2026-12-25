# Framework Setup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Scaffold all four app frameworks (`apps/api`, `apps/web`, `apps/desktop`, `apps/mobile`) using each tool's official CLI and align them with the monorepo workspace, without adding non-framework dependencies or touching git yet.

**Architecture:** The existing hand-written API moves outside `apps/` to `legacy/api-v0` as reference so Bun workspaces do not pick it up. Each app is created via its official CLI (`bun create elysia`, `@tanstack/cli create`, `tauri init`, `flutter create`), then adjusted minimally for workspace names, dev ports, and Biome. TanStack Start stays in its default SSR configuration.

**Tech Stack:** mise `2026.12.16`, Bun `1.5.0`, Elysia `2.0.0-rc.11` (`@rc`), TanStack Start (React + Vite + Cloudflare), Tauri CLI `2.13.1`, Flutter `3.50.4` (Android, Kotlin), Biome.

**Spec:** User decisions in conversation (2026-12-24); `AGENTS.md` sections 3, 4, 5, 10, 15.

## Global Constraints

- Framework-only setup: do not install Drizzle, Zod, `@elysia/openapi`, Better Auth, Wrangler, shadcn, Riverpod, Freezed, go_router, or Dio yet.
- Use official CLI scaffold commands from docs first; do not hand-author `package.json` or `pubspec.yaml` dependencies.
- Pin release candidates with `--exact` (`elysia@rc`).
- `apps/web` stays on TanStack Start **default SSR** (do not enable `spa: { enabled: true }` in this plan).
- Dev ports: web `3000`, API `3001`.
- Do not run `git init` or commit; git is deferred until after setup.
- Do not delete `legacy/api-v0`; keep it as read-only reference for porting later.

## Review Focus

1. **Workspace name collision:** if `legacy/api-v0` stays inside `apps/`, Bun workspaces picks it up and collides with `@not/api` -> Task 1 moves it outside `apps/`.
2. **Elysia 1.x instead of 2.x:** `bun create elysia` installs `latest` (`1.4.34`) -> Task 2 explicitly upgrades with `bun add --exact elysia@rc` and asserts the resolved version starts with `2.`.
3. **Biome config conflict:** TanStack CLI with `--toolchain biome` creates `apps/web/biome.json` which can clash with root `biome.json` -> Task 3 reconciles or removes the duplicate after checking it.
4. **Port collision:** both Elysia template and TanStack Start default to port `3000` -> Task 2 configures API dev port to `3001`.
5. **Root lockfile drift:** running `bun install` inside individual app folders creates stray lockfiles -> run `--no-install` where supported and finish with one `bun install` at repo root in Task 6.

---

### Task 1: Pin Bun in `mise.toml` and archive old API

**Files:**

- Modify: `mise.toml`
- Move: `apps/api` -> `legacy/api-v0`
- Modify: `.gitignore` (if needed, ensure `legacy/` is not accidentally ignored or treated as workspace)

**Interfaces:**

- Produces: `mise.toml` pinning `bun = "1.5.0"`; empty slot at `apps/api`; intact reference at `legacy/api-v0`.

- [ ] **Step 1: Update `mise.toml`** to set `bun = "1.5.0"` (leave existing tasks intact for now).
- [ ] **Step 2: Verify mise sees Bun `1.5.0`**
      Run: `mise ls`
      Expected: `bun 1.5.0` listed (run `mise install` if mise reports it missing).
- [ ] **Step 3: Move `apps/api` to `legacy/api-v0`**
      Run: `New-Item -ItemType Directory -Force legacy | Out-Null; Move-Item apps\api legacy\api-v0`
- [ ] **Step 4: Verify** `Test-Path legacy\api-v0\package.json` is `True` and `Test-Path apps\api` is `False`.

---

### Task 2: Scaffold API with Elysia 2 RC (`apps/api`)

**Files:**

- Create (via CLI): `apps/api/`
- Modify: `apps/api/package.json` (set `"name": "@not/api"`), `apps/api/src/index.ts` (listen on port `3001` from `API_PORT` defaulting to `3001`)

**Interfaces:**

- Consumes: empty `apps/api` from Task 1.
- Produces: `@not/api` workspace package running Elysia `2.0.0-rc.11` (exact) on port `3001`.

- [ ] **Step 1: Run official Elysia scaffold CLI**
      Run: `bun create elysia apps/api`
- [ ] **Step 2: Upgrade Elysia to 2 RC (exact)**
      Run: `Set-Location apps\api; bun add --exact elysia@rc`
- [ ] **Step 3: Verify Elysia version is 2.x**
      Run: `(Get-Content apps\api\package.json | ConvertFrom-Json).dependencies.elysia`
      Expected: matches `^2\.` (no `^` or `~` range, exact version like `2.0.0-rc.11`).
- [ ] **Step 4: Adjust for monorepo**
  - Update `"name"` in `apps/api/package.json` to `"@not/api"`.
  - Remove any stray `apps/api/bun.lock` so the root lockfile is the single source of truth.
  - Set `.listen(Number(process.env.API_PORT ?? 3001))` in `apps/api/src/index.ts` so it does not collide with web on `3000`.
- [ ] **Step 5: Verify** `apps/api/src/index.ts` matches the Elysia 2 RC entrypoint cleanly with no type errors (`bunx tsc --noEmit` inside `apps/api`).

---

### Task 3: Scaffold Web with TanStack Start default SSR (`apps/web`)

**Files:**

- Create (via CLI): `apps/web/`
- Modify: `apps/web/package.json` (set `"name": "@not/web"`), reconcile `apps/web/biome.json` with root `biome.json`

**Interfaces:**

- Produces: `@not/web` workspace package using TanStack Start (React, Vite, default SSR, Cloudflare deployment adapter, Tailwind v4 built into standard scaffold, Biome, no demo examples).

- [ ] **Step 1: Run official TanStack CLI**
      Run: `bunx @tanstack/cli@latest create web --target-dir apps/web --framework React --build-tool vite --package-manager bun --no-examples --deployment cloudflare --toolchain biome --no-git --no-intent --no-install`
- [ ] **Step 2: Verify SSR default**
      Inspect `apps/web/vite.config.ts` and confirm `spa: { enabled: true }` is **not** set.
- [ ] **Step 3: Adjust for monorepo**
  - Update `"name"` in `apps/web/package.json` to `"@not/web"`.
  - If `apps/web/biome.json` was generated, check any rules worth keeping, merge into root `biome.json` if needed, and remove the duplicate so one root config governs TS/JS.
  - Remove any stray `apps/web/bun.lock` or `apps/web/.git`.

---

### Task 4: Scaffold Desktop with Tauri 2 CLI (`apps/desktop`)

**Files:**

- Create (via CLI): `apps/desktop/` (`package.json`, `src-tauri/`)
- Modify: `apps/desktop/package.json` (set `"name": "@not/desktop"`)

**Interfaces:**

- Consumes: `apps/web` location and dev URL (`http://localhost:3000`).
- Produces: `@not/desktop` workspace package with `@tauri-apps/cli` (`2.x`) and `src-tauri/tauri.conf.json`.

- [ ] **Step 1: Initialize package and install Tauri CLI**
      Run: `New-Item -ItemType Directory -Force apps\desktop | Out-Null; Set-Location apps\desktop; bun init -y; bun add -D @tauri-apps/cli@latest`
- [ ] **Step 2: Run official `tauri init` non-interactively (or with exact answers)**
  - App name: `Not`
  - Window title: `Not`
  - Web assets (`frontendDist`): `../../web/dist/client` (placeholder until a desktop SPA build mode is wired later)
  - Dev server URL (`devUrl`): `http://localhost:3000`
  - Frontend dev command: `bun run --cwd ../web dev`
  - Frontend build command: `bun run --cwd ../web build`
- [ ] **Step 3: Adjust for monorepo**
  - Update `"name"` in `apps/desktop/package.json` to `"@not/desktop"`.
  - Remove any stray `apps/desktop/bun.lock` and unused `index.ts` generated by `bun init -y` if unneeded.
  - Check `apps/desktop/src-tauri/tauri.conf.json` has identifier `id.my.muzone.not` (update if default is `com.tauri.dev`).
  - Note: do not add `src-tauri` watch ignore to `apps/web/vite.config.ts` unless needed; `src-tauri` lives in `apps/desktop`, outside `apps/web`.

---

### Task 5: Scaffold Mobile with Flutter (`apps/mobile`)

**Files:**

- Create (via CLI): `apps/mobile/`

**Interfaces:**

- Produces: Flutter Android app (`not_mobile`, org `id.my.muzone`, Kotlin, empty template).

- [ ] **Step 1: Run official `flutter create`**
      Run: `flutter create --org id.my.muzone --project-name not_mobile --platforms=android -a kotlin --empty --description "Not: tasks and notes for people and their agents" apps/mobile`
- [ ] **Step 2: Verify structure**
      Confirm `apps/mobile/pubspec.yaml`, `apps/mobile/android/`, and minimal `apps/mobile/lib/main.dart` exist.

---

### Task 6: Root workspace install, verification, and docs note

**Files:**

- Modify: `bun.lock` (regenerated by root `bun install`)
- Modify: `mise.toml` (only if adding `web:dev` / `desktop:dev` / `mobile:run` tasks is desired — keep minimal)

**Interfaces:**

- Consumes: all four scaffolded apps from Tasks 2-5.
- Produces: clean root `node_modules` and `bun.lock` across `@not/api`, `@not/web`, `@not/desktop`, plus verified Flutter analysis.

- [ ] **Step 1: Install workspace dependencies once at root**
      Run: `bun install`
      Expected: exits 0, resolves `@not/api`, `@not/web`, `@not/desktop` without errors.
- [ ] **Step 2: Smoke checks (in order)**
  - `apps/api`: `bun run --cwd apps/api typecheck` (or `bunx tsc --noEmit`) and verify `elysia` is `2.0.0-rc.11`.
  - `apps/web`: `bun run --cwd apps/web build` succeeds in default SSR mode.
  - `apps/desktop`: `bun run --cwd apps/desktop tauri info` prints Tauri CLI `2.x` and Rust toolchain without missing critical deps.
  - `apps/mobile`: `Set-Location apps\mobile; flutter analyze; flutter test` (passes cleanly or note if `--empty` has no test file).
  - Root: `bun run lint` (check if Biome passes across new scaffolds).
- [ ] **Step 3: Summary recap**
      Report exact installed versions, list any warnings or follow-ups (e.g., Tauri desktop will later need a dedicated SPA/static build target since `apps/web` stays SSR by default), and confirm git was not initialized.
