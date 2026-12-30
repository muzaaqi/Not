<p align="center">
  <img src="apps/web/public/favicon.svg" alt="Not app icon" width="88" height="88" />
</p>

<h1 align="center">Not</h1>

<p align="center">
  A task, note, and project manager built for humans and their AI agents. Not organizes work into projects with kanban boards, Markdown notes with Mermaid diagrams, bidirectional task-note links, and an OpenAPI and MCP interface so agents can restore project context cleanly.
</p>

<p align="center">
  <a href="https://bun.sh"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Bun.svg?logo=bun&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/Bun.svg?logo=bun&variant=secondary&size=sm&mode=light" alt="Bun" /></picture></a>
  <a href="https://elysiajs.com"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/ElysiaJS.svg?logo=bun&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/ElysiaJS.svg?logo=bun&variant=secondary&size=sm&mode=light" alt="ElysiaJS" /></picture></a>
  <a href="https://flutter.dev"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Flutter.svg?logo=flutter&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/Flutter.svg?logo=flutter&variant=secondary&size=sm&mode=light" alt="Flutter" /></picture></a>
  <a href="https://tanstack.com/start"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/TanStack%20Start.svg?logo=react&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/TanStack%20Start.svg?logo=react&variant=secondary&size=sm&mode=light" alt="TanStack Start" /></picture></a>
  <a href="https://v2.tauri.app"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Tauri.svg?logo=tauri&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/Tauri.svg?logo=tauri&variant=secondary&size=sm&mode=light" alt="Tauri" /></picture></a>
  <a href="https://www.postgresql.org"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/PostgreSQL.svg?logo=postgresql&variant=secondary&size=sm&mode=dark" /><img src="https://shieldcn.dev/badge/PostgreSQL.svg?logo=postgresql&variant=secondary&size=sm&mode=light" alt="PostgreSQL" /></picture></a>
</p>

## Table of Contents

- [Key Features](#key-features)
- [Tech Stack](#tech-stack)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Environment Configuration](#environment-configuration)
- [Running the Project](#running-the-project)
- [Directory Structure](#directory-structure)
- [Deployment](#deployment)
- [Contributing](#contributing)
- [License](#license)

## Key Features

- **Dual-runtime API (`apps/api`):** ElysiaJS 2 RC app factory running on Bun/Docker and Cloudflare Workers (via Hyperdrive) with Zod 4 Standard Schema validation and generated OpenAPI 3.1 contract (`packages/api-spec/openapi.json`).
- **Sync-ready modular schema:** Drizzle ORM 1.0 RC schema partitioned by domain (`base`, `projects`, `tasks`, `notes`, `links`) using `snakeCase.table`, soft delete (`deleted_at`), optimistic concurrency (`version`), actor attribution (`human` or `agent`), and partial unique indexes.
- **Multi-platform clients:** Flutter Android app (`apps/mobile`), TanStack Start default SSR web app (`apps/web`), and Tauri 2 + Vite React 19 offline-first-ready desktop app (`apps/desktop`).
- **Shared design system primitives (`packages/ui`):** `@not/ui` exposes shadcn `base-luma` (`@base-ui/react`) components, Plus Jakarta Sans Variable typography, and Tailwind CSS v4 tokens consumed by both web and desktop.
- **Automated quality gates:** Biome formatting and linting across the repository, `@shadcn/lint` design enforcement on web and desktop, TypeScript strict checking across all workspaces, `riverpod_lint` on Flutter, and OpenAPI drift checks in CI.

## Tech Stack

| Layer                 | Technologies                                                                                                                                                            |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Runtime and Toolchain | Bun `1.5.0` (workspaces), mise                                                                                                                                          |
| API                   | ElysiaJS `2.0.0-rc.11`, `@elysia/openapi`, `@elysia/cors`, Zod 4, `@modelcontextprotocol/server`, Better Auth                                                           |
| Database and ORM      | PostgreSQL (Neon), `postgres` (postgres.js), Drizzle ORM `1.0.0-rc.6`, `drizzle-kit`                                                                                    |
| Web                   | TanStack Start (React 19, Vite 8, default SSR), TanStack Query v5, `@elysia/eden`, Cloudflare Vite plugin                                                               |
| Desktop               | Tauri 2 (`@tauri-apps/cli`), Vite 8, React 19 SPA                                                                                                                       |
| Shared UI             | `@not/ui` (shadcn `base-luma` on `@base-ui/react`, Tailwind CSS v4, Lucide icons, Plus Jakarta Sans)                                                                    |
| Mobile                | Flutter `3.50.4` (Android, Kotlin), Riverpod 3 (`riverpod_generator`, `riverpod_lint`), Freezed 3, `go_router`, Dio, `flutter_markdown_plus`, `mermaid_flutter` `0.8.0` |
| Quality and CI        | Biome, ESLint + `@shadcn/lint`, `bun test`, `flutter analyze`, GitHub Actions                                                                                           |

## Prerequisites

- [mise](https://mise.jdx.dev) (installs pinned Bun `1.5.0`)
- PostgreSQL database (local PostgreSQL or [Neon](https://neon.tech))
- [Flutter SDK](https://docs.flutter.dev/get-started/install) `3.50+` and Android SDK (for `apps/mobile`)
- [Rust toolchain](https://www.rust-lang.org/tools/install) and platform WebView dependencies (for `apps/desktop`)

## Installation

```sh
git clone git@github.com:muzaaqi/Not.git
cd Not
mise install
bun install
```

For the Flutter mobile app:

```sh
cd apps/mobile
flutter pub get
```

## Environment Configuration

Environment variables are centralized at the repository root and separated by app prefix (`API_`, `WEB_`/`PUBLIC_WEB_`, `DESKTOP_`/`PUBLIC_DESKTOP_`, `MOBILE_`).

```sh
cp .env.example .env.local
```

Key variables in `.env.example`:

- **`API_DATABASE_URL`** — PostgreSQL connection string for Bun, Docker, and Drizzle migrations (Workers uses the `HYPERDRIVE` binding instead).
- **`API_PORT`** — Local API port (defaults to `3001` so web uses `3000`).
- **`API_CORS_ORIGINS`** — Comma-separated allowed browser origins (defaults to `http://localhost:3000`).
- **`PUBLIC_WEB_API_URL`** — Public API base URL exposed to the browser in `apps/web`.
- **`MOBILE_API_BASE_URL` / `MOBILE_GOOGLE_SERVER_CLIENT_ID`** — Passed via `--dart-define` to `apps/mobile`.

## Running the Project

### Database migrations

```sh
mise run db:generate
mise run db:migrate
```

### Development servers

```sh
mise run api:dev          # Elysia API on Bun (port 3001)
mise run api:dev:worker   # Elysia API in Cloudflare Workers runtime (wrangler dev)
mise run web:dev          # TanStack Start web app (port 3000)
mise run desktop:dev      # Tauri desktop app (Vite SPA on port 3002)
```

### Builds, tests, and quality checks

```sh
mise run lint             # Biome across repo + @shadcn/lint on web and desktop
mise run typecheck        # Type-check @not/ui, api, web, and desktop
mise run api:test         # Run API test suite (bun test)
mise run api:build:worker # Build Cloudflare Worker AOT bundle
mise run web:build        # Build TanStack Start SSR bundle
mise run desktop:build    # Build desktop Vite SPA bundle
mise run api:spec         # Export packages/api-spec/openapi.json
mise run mobile:analyze   # Run Flutter static analysis with riverpod_lint
mise run check            # Run all CI checks locally
```

## Directory Structure

```text
Not/
├── apps/
│   ├── api/              # Elysia 2 RC + Drizzle 1.0 RC + Better Auth + MCP
│   ├── web/              # TanStack Start (React 19, default SSR, Cloudflare)
│   ├── desktop/          # Tauri 2 + Vite + React 19 SPA
│   └── mobile/           # Flutter Android app (Riverpod 3, Freezed 3)
├── packages/
│   ├── api-spec/         # Generated OpenAPI 3.1 contract (openapi.json)
│   └── ui/               # @not/ui shared shadcn base-luma primitives and Tailwind v4 theme
├── docs/
│   └── DEPLOYMENT.md     # Cloudflare Workers, Hyperdrive, and Docker deployment guide
├── .github/workflows/    # CI, Workers deploy, Docker image, and manual DB migration workflows
├── .env.example          # Centralized environment template
├── biome.json            # Monorepo Biome configuration
├── mise.toml             # Pinned toolchain and workspace tasks
├── package.json          # Root Bun workspaces manifest
├── PRODUCT.md            # Product requirements and decision log
├── DESIGN.md             # Visual direction and design tokens
├── AGENTS.md             # Engineering conventions and rules
└── TASK.md               # Ordered project backlog
```

## Deployment

See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for Cloudflare Workers (Hyperdrive), Docker image builds, and manual production migration workflows.

## Contributing

1. Fork the repository on GitHub.
2. Create a short-lived feature branch from `main` (`feat/<name>`, `fix/<name>`, `chore/<name>`).
3. Follow the conventions in [AGENTS.md](AGENTS.md) and run `mise run check` before opening a pull request.
4. Open a pull request against `main` with a clear summary of changes and verification results.

## License

No license file is currently included in this repository. All rights reserved by the repository owner unless a `LICENSE` file is added.
