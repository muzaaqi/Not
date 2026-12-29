# TASK.md: Not backlog

Working backlog for **Not**. Product intent and requirements live in [PRODUCT.md](PRODUCT.md); this file is the
ordered list of work. References like `R3` point to requirement ids in PRODUCT.md.

**Tags:** `[MVP]` must ship in v1 · `[P1]` fast follow · `[P2]` later · `[decision]` needs an answer, not code.
**Format:** `- [ ] **Title** - context`. Move finished items to Done with the date. Keep Done for about a week.

## Active

Phase 0 and Phase 1 are the current focus.

- [ ] **Diagram acceptance test** - `[MVP]` `mermaid_flutter` `0.8.0` confirmed as baseline; verify 8-10 real diagrams (2+ each: flowchart, ER, class, sequence) once `DiagramView` is built (PRODUCT.md section 9)
- [ ] **Confirm Google sign-in on Android** - `[MVP]` OAuth client with the debug and release SHA-1 fingerprints; confirm the ID token reaches Better Auth
- [ ] **Refresh the mockups** - `[P1]` rebuild them in en-US copy with the Slate blue bento design and the General project name (they still use Indonesian placeholder text and the old indigo style)

## Waiting On

- [x] ~~Offline answer for mobile v1~~ (2026-12-25) - Android v1 is **offline-first** (local DB + outbox sync queue + `version`/`expected_version` conflict handling)
- [ ] **Confirm Active view** - `[decision]` replaces the old Today view now that there are no due dates (R7)
- [x] ~~Confirm diagram baseline~~ (2026-12-25) - confirmed `mermaid_flutter` `0.8.0` wrapped in `DiagramView` with code-block fallback
- [ ] **Visual design** - `[decision]` no final design exists yet; the HTML mockup uses temporary styling
- [ ] **Social providers beyond Google** - `[decision]` not needed for Android v1
- [x] ~~Note list response shape~~ (2026-12-25) - `NoteSummarySchema` with SQL-truncated `body_preview` (240 chars) on list endpoints; full `body_markdown` on detail/mutation endpoints
- [x] ~~List pagination envelope~~ (2026-12-25) - keyset cursor pagination (`{ items, next_cursor }`, default `limit=30`, max `100`) for infinite scroll across all 7 list endpoints
- [x] ~~Archived project mutation policy~~ (2026-12-25) - read-only (`409 Conflict`) when `archived_at IS NOT NULL`, except unarchive (`archived: false`) and delete (R2)

## Phase 1: Walking skeleton (auth, projects, tasks, board, deployed)

### Setup and infrastructure

- [ ] **Project skills** - `[P1]` create `.agents/skills/` and port the planning, review and diagnosis skills from the other projects
- [ ] **Protect `main` branch** - `[MVP]` GitHub repo `muzaaqi/Not` exists and Actions run cleanly; add branch protection requiring green `CI`
- [ ] **Hyperdrive configuration** - `[MVP]` create Hyperdrive for Neon and replace placeholder id in `apps/api/wrangler.jsonc`
- [ ] **Production secrets in GitHub** - `[MVP]` set `API_DATABASE_URL_UNPOOLED` (for `db-migrate.yml`) and Cloudflare secrets when re-enabling Workers deploy
- [ ] **Domain** - `[MVP]` route `not.muzone.my.id` (or an API subdomain) to the API host; decide the canonical API hostname
- [ ] **Verify remaining untested infra** - `[MVP]` `ci.yml` and `docker-api.yml` already pass; still untested: real Hyperdrive, `db-migrate.yml`, and production deploy

### Backend (in order)

- [x] ~~Authorization through membership~~ (2026-12-25) - Shared `assertProjectMember` helper in `modules/projects/access.ts`; `projects` scoped by `project_members`; foreign resource returns `404` (R10)
- [x] ~~General project~~ (2026-12-25) - Idempotent `ensureInboxProject` called from Better Auth `databaseHooks.user.create.after`; `projects_one_inbox_per_user` enforced in DB
- [x] ~~Auth with Better Auth in the API~~ (2026-12-25) - Per-request `createAuth(db, authConfig, trustedOrigins)` factory (Google OAuth, `bearer()`, `@better-auth/api-key` with `not_` prefix, `requireName`, 90d default expiry, read-only default permissions, DB-backed `rate_limits` storage, `cf-connecting-ip`), `/api/auth/*` mounted via `withDb` and excluded from OpenAPI, Workers `API_CORS_ORIGINS` validation and security headers on all routes/errors, `joins` deferred until Drizzle `relations` are wired, verified in `api:build:worker` and live Neon `dev` (`4` migrations applied); live Google OAuth sign-in awaits real OAuth credentials in `.env.local` (R1)
- [x] ~~Optimistic concurrency~~ (2026-12-25) - Shared `ConflictError` (`409`) and `ErrorResponseSchema` in `utils/errors.ts`; `PATCH`/`DELETE` require `expected_version` (`>= 1`) and enforce atomic `WHERE version = $expectedVersion` after membership check so foreign resources still return `404`
- [x] ~~Projects API~~ (2026-12-25) - `GET /projects` (`include_archived`, ordered `General` -> pinned -> recent), `GET /projects/:projectId` (includes archived direct link), `POST /projects` (`201`), `PATCH /projects/:projectId` (rename, icon, pin, archive), `DELETE /projects/:projectId?expected_version=` (soft delete project + active memberships); `General` protected from archive and delete (`409`) (R2)
- [x] ~~Tasks API~~ (2026-12-25) - `GET/POST /projects/:projectId/tasks`, `POST /projects/:projectId/tasks/reorder`, `GET/PATCH/DELETE /tasks/:taskId`, `POST /tasks/:taskId/move` (soft-deletes active links before moving and cascades subtasks via DB FK; guarded by `enforce_no_active_links_on_move` trigger), `POST /tasks/:taskId/duplicate`; 2-level subtasks, gap-based `position` step `1024`, atomic `expected_version` (`409`)
- [x] ~~API contract finalization~~ (2026-12-25) - locked `NoteSummarySchema` (`body_preview` via DB `left(body_markdown, 240)`), `{ items, next_cursor }` keyset cursor pagination, and archived-project read-only guard (`409` except unarchive/delete); OpenAPI spec exported
- [x] ~~Active tasks endpoint (`GET /tasks/active`)~~ (2026-12-25) - cross-project paginated list of `doing` tasks across active non-archived projects with `project_name` and `project_icon` (R7; `tasks_active_idx` already in DB)
- [x] ~~Harden remaining write TOCTOU~~ (2026-12-25) - applied in-transaction `FOR SHARE`/`FOR UPDATE` membership and active/unarchived-project checks across `ProjectsService` and `TasksService` to match `NotesService` and `LinksService`
- [ ] **Verify live PG trigger races and Worker memory** - `[MVP]` live rollback-safe checks passed for keyset pagination (`NULLS LAST`), `left(body_markdown, 240)`, row-locking SQL, and `P0001` wrapping on Neon `dev`; still pending: concurrent multi-connection race test and local Wrangler peak memory check
- [x] ~~OpenAPI export and Dart client~~ (2026-12-25) - finalized spec committed and CI drift check active (R8); generated standalone Dio + plain-DTO Dart client in `packages/api-client-dart` via `swagger_parser` (wired into `apps/mobile` and `mise run gen`)

### Mobile (Flutter, Android)

- [x] ~~Flutter core and offline-first data layer~~ (2026-12-25) - Merged via PR #9 (`ae5e99e`): `lib/core/{strings,storage,api,database,sync}`, `lib/features/{auth,projects,tasks,notes}/{data,providers}`, `test/`, `mise run mobile:gen`; verified `47/47` tests, `flutter analyze` clean, `dart format` clean, code review and security audit findings resolved (deferred: SQLCipher decision for rooted devices, `link_id` pull sync once API exposes it)
- [x] ~~Flutter UI shell (`router`, `theme`, `widgets`)~~ (2026-12-26) - `lib/core/{router,theme,widgets}` (Plus Jakarta Sans, neutral cards, Slate blue `primary`, teal agent accent, split floating bottom nav), native/bootstrap splash, `AppShell`, and all MVP feature screens complete
- [x] ~~Android release checks~~ (2026-12-26) - `minSdk = flutter.minSdkVersion` (API 24, satisfies `flutter_secure_storage` v11 `>= 23` requirement), `AndroidOptions(resetOnError: true)` across all `FlutterSecureStorage` instances, HTTPS enforcement in `ApiConfig`, and verified debug APK build with `--dart-define=MOBILE_API_BASE_URL=https://not.muzone.my.id`
- [x] ~~Sign-in screen~~ (2026-12-26) - 3-slide `WelcomeSignInScreen` with sticky Google Sign-In, `AppStrings`, and `go_router` auth guard wired to `AuthController`; verified end-to-end on Android emulator (`emulator-5554`)
- [x] ~~Home: project list~~ (2026-12-26) - `ProjectsScreen` (ordered `General` -> pinned -> recent), search bar, `All`/`Pinned`/`Archived` filters, status/agent count chips, progress bar, create/rename/actions sheets (with `General` protection, Undo archive toast, delete and sign-out confirmation dialogs), and contextual floating `+` button; verified with `123/123` tests
- [x] ~~Board screen~~ (2026-12-26) - `ProjectBoardScreen` at `/projects/:projectId` with status counter tabs (`Todo`/`Doing`/`Done`), one column at a time, neutral full-width `TaskCard`s (description preview, subtask/link/agent chips), drag-and-drop reorder via `onReorderItem`, archived read-only banner, `AddTaskSheet` with draft persistence and queued subtasks, and contextual floating `+` button
- [x] ~~Swipe to advance and the → button~~ (2026-12-26) - bidirectional swipe (`startToEnd` advance, `endToStart` regress) plus `←`/`→` buttons with haptic feedback and reduce-motion support
- [x] ~~Task detail sheet~~ (2026-12-26) - `TaskDetailSheet` with `Task details` header and overflow menu, status switcher (`enabled` disabled when read-only), debounced auto-save for title and description with dispose flush, 1-level subtask checklist with progress bar and drag-and-drop reorder, and linked notes placeholder
- [x] ~~Card long-press menu~~ (2026-12-26) - `TaskActionsSheet` with move back/advance, move to project (with linked-note warning and Undo toast), duplicate, and confirmed delete (`useRootNavigator: true`)
- [x] ~~Undo toast~~ (2026-12-26) - floating 5s Undo `SnackBar` for project archive/unarchive, task status advance/regress, and task move
- [x] ~~Empty states, sample project on first run~~ (2026-12-26) - unified `NotEmptyState` (`NotEmptyMediaVariant.icon`) and idempotent `SampleProjectSeeder` (`Getting Started` project with 3 tasks, 2 subtasks, and linked Mermaid note) triggered once per user after sync
- [x] ~~Offline banner and retry~~ (2026-12-26) - `NotOfflineBanner` and `NotSyncStatusBanner` show working `Retry` for both `failedCount > 0` (`retryFailed()`) and `lastError != null` (`syncNow()`)
- [x] ~~Dark mode, edge-to-edge, back gesture, TalkBack labels, system font scale~~ (2026-12-26) - persistent `System`/`Light`/`Dark` `ThemeModeSetting` in `SettingsScreen`, `extendBody: true` + `SafeArea` clearance, TalkBack `Semantics`, and `360x800` at `1.3x` font scale verified in Light and Dark modes

## Phase 2: Notes and links

- [x] ~~Notes API~~ (2026-12-25) - `GET /notes` (global recent list, hides archived/deleted projects by default), `GET/POST /projects/:projectId/notes`, `GET/PATCH/DELETE /notes/:noteId`, `POST /notes/:noteId/move` (locks projects `FOR SHARE` sorted by id and note `FOR UPDATE`, soft-deletes active links via `LinksService`); preserves `body_markdown` verbatim and `pinned_at` on repeat pin, `desc(notes.id)` tie-breaker, atomic `expected_version` (`409`), in-tx TOCTOU protection (R4)
- [x] ~~Link table API~~ (2026-12-25) - `GET /tasks/:taskId/notes`, `POST /tasks/:taskId/notes` (atomic create-note-from-task with task `FOR SHARE` lock), `GET /notes/:noteId/tasks`, `POST /links` (`409` cross-project and `23505` duplicate), `DELETE /links/:linkId?expected_version=`; enforces cross-module service boundaries, `project_id` filtering on both sides, `P0001` mapping outside tx (`409`/`404` `LinkTargetNotFoundError`), and in-tx TOCTOU protection (R5)
- [x] ~~Markdown renderer with `mermaid` block builder~~ (2026-12-26) - `NotMarkdownView` using `flutter_markdown_plus` with GFM, zero raw HTML, `[[wiki links]]`, and custom `mermaid` block builder
- [x] ~~`DiagramView` with fallback~~ (2026-12-26) - pinned `mermaid_flutter` `0.8.0` wrapped in `DiagramView` with monospace code block + error badge fallback; 8 real diagrams verified in Light and Dark modes
- [x] ~~Editor: Read, Edit, Source modes~~ (2026-12-26) - `NoteEditorScreen` at root-level `/notes/:noteId` with compact icon-only `NoteModePill` in AppBar, `LiveMarkdownEditingController` (active-line syntax reveal for Live Edit, plain monospace for Raw Source) sharing one controller so mode switches never mutate content
- [x] ~~Toolbar~~ (2026-12-26) - `MarkdownToolbar` (`48dp`) with headings, bold, italic, strike, lists, checklist, link, code block, quote, table, wiki link, and diagram picker
- [x] ~~Diagram templates~~ (2026-12-26) - flowchart, ER, class, and sequence Mermaid skeletons in `MarkdownTextFormatter`
- [x] ~~Autosave~~ (2026-12-26) - `400ms` debounced autosave with flush on dispose/pop/mode switch
- [x] ~~Create note from a task~~ (2026-12-26) - live `Linked notes` section in `TaskDetailSheet` with `Create note` (`createNoteFromTask`), `Link note`, tap-to-open, and unlink
- [x] ~~Quick capture to General~~ (2026-12-26) - `QuickCaptureSheet` supports both `Task` and `Note` defaulting to `General` (R6)
- [x] ~~Move note to a project~~ (2026-12-26) - `NoteActionsSheet` move-to-project picker with cleared-links warning and Undo toast
- [x] ~~Copy as Markdown and export `.md`~~ (2026-12-26) - `NoteActionsSheet` clipboard copy and sanitized `.md` export via `path_provider`
- [x] ~~Notes tab per project and a global Notes list~~ (2026-12-26) - global `NotesScreen` at `/notes` with search and `All`/`Pinned`/`With diagrams`/`Agent` filters, plus `Board | Notes` switcher in `ProjectBoardScreen`

## Phase 3: Agents (MCP)

- [x] ~~Per-agent API keys and auth wiring~~ (2026-12-25) - wired `Bearer not_...` API key verification into `middleware/auth.ts` (`resolveActor`, never falling back to session cookie on invalid `not_` key), `created_by = agent` attribution, least-privilege `projects`/`tasks`/`notes` read/write scope checks (`403` before resource lookup), `120 req / 60s` key rate limit (`429`), and live rollback-safe verification on Neon `dev`
- [ ] **Production security config checks** - `[MVP]` ensure `NODE_ENV=production` and `observability` are set in `apps/api/wrangler.jsonc` (Docker already sets `NODE_ENV=production`); confirm `cf-connecting-ip` proxy header stripping on Bun/Docker ingress; verify production Hyperdrive ID and `API_CORS_ORIGINS`; confirm canonical API hostname in Tauri CSP; note Better Auth API key rate limit uses an idle-gap reset (`60_000` ms) and backfill any pre-existing `apikeys` rows created with the old `10/day` DB defaults
- [x] ~~MCP server, stateless Streamable HTTP~~ (2026-12-25) - served from `apps/api` at `/mcp` using `@modelcontextprotocol/server` v2.6.0 `createMcpHandler(..., { legacy: 'stateless' })`, authenticated via `withAuthenticatedDb`, excluded from OpenAPI, with `SECURITY_HEADERS` on all responses and `405` on legacy `GET`/`DELETE` (R9)
- [x] ~~`get_project_state`~~ (2026-12-25) - bounded snapshot with project metadata, SQL status counts (`todo`, `doing`, `done`, `open_subtasks`), `in_progress`, `next_tasks`, `open_subtasks`, `recent_notes` (`body_preview` only), and `truncated` flags
- [x] ~~Read tools~~ (2026-12-25) - `list_projects`, `list_tasks`, `get_task`, `get_note`; keyset cursor pagination (`limit` default `20`, max `50`), `body_markdown` capped at `24_000` chars with `body_truncated`, permission checks, and untrusted-data framing in server instructions
- [x] ~~Agent badge in the UI~~ (2026-12-26) - items created by an agent show the `agent-soft` badge and `created_by_label` across projects, tasks, active view, and notes
- [x] ~~Tool descriptions and a short usage guide for agents~~ (2026-12-29) - added `docs/guides/mcp-agents.md` covering read/write tools, scopes, `dry_run`, `idempotency_key`, and revert workflow

## Phase 4: Cross-project views and P1 features

### Views and navigation

- [x] ~~Active view~~ (2026-12-26) - `ActiveTasksScreen` at `/active` showing top-level `Doing` tasks across active projects grouped by project, with search, `All`/`Human`/`Agent` filters, subtask/link/agent chips, bidirectional swipe and arrow status actions with Undo toast, one-tap `TaskDetailSheet`, and project header navigation to `ProjectBoardScreen` (R7)
- [x] ~~Global search~~ (2026-12-29) - `pg_trgm` / GIN index migration and `GET /search` endpoint with mobile `/search` screen
- [ ] **Quick switcher and recently opened** - `[P1]` jump to a project, task or note
- [x] ~~Trash with restore~~ (2026-12-29) - human-only `/trash` API with transactional restore and mobile `/settings/trash` screen

### Capture

- [ ] **Share to Not from other apps** - `[P1]` Android share sheet creates a note or task in General
- [ ] **Home screen widget and Quick Settings tile** - `[P1]` one-tap quick capture
- [ ] **`#project` shortcut in titles** - `[P1]` optional, never required
- [ ] **Paste a bulleted list to create subtasks** - `[P1]`

### Board

- [ ] **Reorder cards by dragging** - `[P1]` long-press drag within a column
- [ ] **Multi-select and bulk actions** - `[P1]` move, archive, delete
- [ ] **Done column collapsed and "archive all done"** - `[P1]`
- [ ] **Save and add another** - `[P1]` fast creation of several subtasks

### Notes

- [ ] **`[[link]]` autocomplete** - `[P1]`
- [ ] **Outline from headings in Read mode** - `[P1]`
- [ ] **Note templates** - `[P1]` lecture notes, technical decision, meeting notes
- [ ] **Pin notes** - `[P1]` (`pinned_at` column already in DB)
- [x] ~~Revision history with restore~~ (2026-12-29) - cursor-paginated `/notes/:noteId/revisions` API and mobile `Version history` sheet over `note_revisions`
- [ ] **Images in notes** - `[P1]` file storage and upload

### Agents and data

- [x] ~~MCP write tools~~ (2026-12-29) - `create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note` registered in `apps/api/src/mcp/write-tools.ts` with zero hard-delete tools
- [x] ~~Scoped keys~~ (2026-12-29) - human-only `/agent-keys` API and mobile Settings UI supporting `read_only`/`read_write` and per-project `metadata.project_ids` scope enforcement
- [x] ~~Idempotency keys and dry-run for bulk writes~~ (2026-12-29) - `mcp_idempotency_keys` table (24h TTL, SHA-256 request hash via Web Crypto) and `dry_run: true` validation on all MCP write tools
- [x] ~~Agent activity log with one-tap revert~~ (2026-12-29) - `agent_activity_log` table, `/agent-activity` API with transactional revert, and mobile `AgentActivityScreen` (`/settings/agent-activity`)
- [x] ~~"Project context" note~~ (2026-12-29) - most recently pinned active note included as bounded `context_note` in MCP `get_project_state`
- [ ] **Share task or note as text, copy task as Markdown** - `[P1]`
- [x] ~~Export all data as a zip of `.md` files~~ (2026-12-29) - zero-dep Web API PKZIP export at `GET /account/export` and mobile Settings download action
- [x] ~~Account and data deletion, rate limits per user~~ (2026-12-29) - `DELETE /account` with confirmation phrase, sole-member owner project cleanup, exact `rate_limits` deletion, and mobile Settings dialog (rate limited `3/15m`)

## Phase 5: Platforms

- [ ] **Web app features** - `[P2]` `apps/web` (TanStack Start SSR, `@not/ui`, `@elysia/eden`, `@tanstack/react-query`, `@shadcn/lint`) already scaffolded; build routes, auth, and deploy workflow
- [ ] **Desktop app features** - `[P2]` `apps/desktop` (Tauri 2 + Vite React 19 SPA, `@not/ui`, `@shadcn/lint`) already scaffolded; wire system-browser OAuth with deep link and local storage
- [ ] **Shared TS package (`packages/shared`)** - `[P2]` extract shared Eden client, Zod schemas, and query keys once `apps/web` and `apps/desktop` consume the same endpoints
- [ ] **Offline-first sync & optional local MCP bridge** - `[P2]` evaluate sync engine for Desktop (and Mobile later); optional thin local MCP bridge over local store
- [ ] **Design tokens pipeline (`packages/design-tokens`)** - `[P2]` generate `packages/ui/src/styles/globals.css` and Flutter `NotColors` / `ColorScheme` from one OKLCH source
- [ ] **iOS and Sign in with Apple** - `[P2]`
- [ ] **Material You dynamic color** - `[P2]`
- [ ] **Customizable bottom navigation** - `[P2]`

## Phase 6: Collaboration (after the MVP)

- [ ] **Invitations and roles** - `[P2]` editor and viewer on top of `project_members`; General stays private
- [ ] **Task assignees** - `[P2]`
- [ ] **Notifications** - `[P2]`
- [ ] **Note conflict handling** - `[P2]` revisions and `version` check first; real-time co-editing only if needed
- [ ] **Agent approval mode** - `[P2]` agent changes wait for approval
- [ ] **Delegate a task to an agent from the app** - `[P2]`

## Someday

- [ ] **Soft WIP limit on Doing** - `[P2]`
- [ ] **Custom columns, priority, labels** - `[P2]`
- [ ] **Task templates** - `[P2]`
- [ ] **Unlinked mentions in notes** - `[P2]`
- [ ] **Daily notes, links to headings** - `[P2]`
- [ ] **Project templates and duplicate project** - `[P2]`
- [ ] **Milestone entity and timeline** - `[P2]` only if parent tasks prove too limiting

## Not planned

Timetable, grades and GPA (student-specific) · Pomodoro and habit tracking · calendar sync · due dates and reminders ·
voice capture · in-app AI writing · graph view · real-time cursors · custom fields · Gantt charts.

## Done

- [x] ~~Product requirements drafted~~ (2026-12-19) - PRODUCT.md v0.6
- [x] ~~Stack decisions~~ (2026-12-19) - Bun + Elysia 2, Drizzle 1.0, OpenAPI, Neon, Cloudflare Workers + Docker, Bun workspaces + mise
- [x] ~~API scaffold~~ (2026-12-18) - Worker and Bun entry points, schema draft, Dockerfile, GitHub workflows
- [x] ~~Interactive HTML mockup v2~~ (2026-12-19) - note: it still shows due dates and the Today view, which were removed afterwards
- [x] ~~Feature research and catalog~~ (2026-12-20) - Linear, Things, Todoist, Obsidian, MCP design guidance
- [x] ~~Scaffold aligned with AGENTS.md and renamed to Not~~ (2026-12-23) - snake_case JSON, `API_` variables with fail-fast `validateApiConfig()`, `modules/projects`, `withDb`, modular schema
- [x] ~~Tooling baseline~~ (2026-12-23) - Biome, `bun test`, `mise run lint`, `api:test`, `test`
- [x] ~~Validation switched to Zod 4~~ (2026-12-24) - OpenAPI generated from Zod schemas, snake_case output, no `$schema` noise
- [x] ~~Full monorepo framework & dependency setup~~ (2026-12-24) - Official CLI scaffolds for `apps/api` (Elysia 2 RC, MuMu structure, port 3001), `apps/web` (TanStack Start SSR, port 3000), `apps/desktop` (Tauri 2 + Vite React SPA, port 3002), `apps/mobile` (Flutter Android + `riverpod_lint`), and shared `packages/ui` (`@not/ui`, shadcn `base-luma` + Noto Sans); centralized `.env.example` & `.gitignore`; Biome + `@shadcn/lint` + all 4 TS typechecks green
- [x] ~~GitHub repo, CI, and Docker workflow green~~ (2026-12-25) - Pushed to `git@github.com:muzaaqi/Not.git`, removed `deploy-api.yml`, fixed CI build order (`web:build` before `typecheck`), `CI` (27s) and `docker-api.yml` (2m14s) green
- [x] ~~Neon Postgres project and `dev` branch~~ (2026-12-25) - Linked `odd-violet-62840051` (`Not`), created isolated `dev` branch (`br-ancient-base-bsaci2eh`, TTL `7d`), wired `API_DATABASE_URL` (pooled) and `API_DATABASE_URL_UNPOOLED` (direct) in root `.env.local`
- [x] ~~Postgres/Neon skills installed~~ (2026-12-25) - `supabase-postgres-best-practices`, `neon-postgres`, `postgresql-table-design`, `postgresql-optimization` installed globally via `bunx`
- [x] ~~Confirm proposed Schema v1 defaults~~ (2026-12-25) - Resolved via `/grill-me`: same-project `task_note_links` trigger, subtask `ON UPDATE CASCADE`, agent attribution snapshot (`created_by_api_key_id`, `created_by_label`), `pinned_at`, `note_revisions`, integer `position` (step 1024), `created_by_user_id NOT NULL REFERENCES users(id)`, `pg_trgm` deferred to Phase 4
- [x] ~~Schema v1~~ (2026-12-25) - Better Auth (`users`, `sessions`, `accounts`, `verifications`, `apikeys`), `note_revisions`, `pinned_at`, agent attribution, `CHECK` constraints, `tasks_parent_same_project_fkey` (`ON UPDATE CASCADE`), `enforce_task_note_link_same_project` trigger, `tasks_active_idx`, `notes_global_recent_idx`; migrated and live invariant-tested on Neon `dev` branch
- [x] ~~Push `feat/schema-v1` and merge PR~~ (2026-12-25) - Merged via PR #1 (`ec5ae27`)
- [x] ~~API auth review fixes and hardening migrations~~ (2026-12-25) - Strict `API_CORS_ORIGINS` validation on Bun and Workers, `rate_limits` table and DB rate-limiting, `task_note_links` composite FKs and active-target trigger (applied and rollback-tested on Neon `dev`), clean OpenAPI spec without `/api/auth/*`, `POST /projects` `201` and trimmed inputs, single-query `getById`, `SECURITY_HEADERS` on `onRequest`/`onBeforeHandle`/`onError` and Worker config errors, `TanStackDevtools` dev-only, Tauri CSP, Android `allowBackup="false"`, and `db-migrate.yml` switched to `API_DATABASE_URL_UNPOOLED`
