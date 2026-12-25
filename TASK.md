# TASK.md: Not backlog

Working backlog for **Not**. Product intent and requirements live in [PRODUCT.md](PRODUCT.md); this file is the
ordered list of work. References like `R3` point to requirement ids in PRODUCT.md.

**Tags:** `[MVP]` must ship in v1 · `[P1]` fast follow · `[P2]` later · `[decision]` needs an answer, not code.
**Format:** `- [ ] **Title** - context`. Move finished items to Done with the date. Keep Done for about a week.

## Active

Phase 0 and Phase 1 are the current focus.

- [ ] **Diagram acceptance test** - `[MVP]` render 8-10 real diagrams (2+ each: flowchart, ER, class, sequence) with `mermaid_flutter`; compare with official mermaid.js (PRODUCT.md section 9)
  - Done when: all criteria in section 9 pass, or the WebView contingency is chosen and recorded in the decision log
- [ ] **Confirm Google sign-in on Android** - `[MVP]` OAuth client with the debug and release SHA-1 fingerprints; confirm the ID token reaches Better Auth
- [ ] **Refresh the mockups** - `[P1]` rebuild them in en-US copy with the Slate blue bento design and the General project name (they still use Indonesian placeholder text and the old indigo style)

## Waiting On

- [ ] **Offline answer** - `[decision]` is v1 online-only, or must the app work offline from day one? Blocks the Flutter data layer design
- [ ] **Confirm proposed defaults** - `[decision]` subtasks as tasks with `parent_id` shown as a checklist; `position` column; no priority or labels in v1; agent identity = `created_by` + API key name
- [ ] **Confirm Active view** - `[decision]` replaces the old Today view now that there are no due dates (R7)
- [ ] **Confirm diagram baseline** - `[decision]` `mermaid_flutter` baseline, WebView + mermaid.js as contingency
- [ ] **Visual design** - `[decision]` no design exists yet; the HTML mockup uses temporary styling
- [ ] **Social providers beyond Google** - `[decision]` not needed for Android v1

## Phase 1: Walking skeleton (auth, projects, tasks, board, deployed)

### Setup and infrastructure

- [ ] **Project skills** - `[P1]` create `.agents/skills/` and port the planning, review and diagnosis skills from the other projects
- [ ] **Create the GitHub repository** - `[MVP]` push the monorepo; protect `main`; enable Actions
- [ ] **Neon database** - `[MVP]` create the project and a branch for development; name the databases `not_dev` and `not_prod` (`not` is a reserved SQL word) and store the URL as the secret `API_DATABASE_URL`
- [ ] **Hyperdrive configuration** - `[MVP]` create it for the Neon database; put its id in `apps/api/wrangler.jsonc`
- [ ] **Cloudflare secrets in GitHub** - `[MVP]` `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `API_DATABASE_URL` on a `production` environment
- [ ] **Domain** - `[MVP]` route `not.muzone.my.id` (or an API subdomain) to the Worker; decide the API hostname
- [ ] **First manual deploy** - `[MVP]` `bunx wrangler deploy`, then confirm `GET /health`
  - Done when: the deploy workflow also succeeds from GitHub Actions
- [ ] **Verify the untested pieces** - `[MVP]` real Hyperdrive, `docker build`, and each GitHub workflow have never run; run and fix them

### Backend

- [x] ~~Schema v1~~ (2026-12-25) - Better Auth (`users`, `sessions`, `accounts`, `verifications`, `apikeys`), `note_revisions`, `pinned_at`, agent attribution (`created_by_api_key_id`, `created_by_label`), `created_by_user_id NOT NULL REFERENCES users(id)`, `CHECK` constraints, `tasks_parent_same_project_fkey` (`ON UPDATE CASCADE`), `enforce_task_note_link_same_project` trigger, `tasks_active_idx`, `notes_global_recent_idx`; migrated and invariant-tested on Neon `dev` branch
- [ ] **Authorization through membership** - `[MVP]` R10: every query scoped by project membership; user B cannot read user A's project (returns not found)
- [ ] **General project** - `[MVP]` created automatically per user, flagged `is_inbox`, cannot be deleted or shared
- [ ] **Auth with Better Auth in the API** - `[MVP]` Google sign-in, session or bearer token for mobile (R1)
- [ ] **Projects API** - `[MVP]` create, rename, archive, list (R2)
- [ ] **Tasks API** - `[MVP]` CRUD, status change, subtasks (two levels), move to another project, duplicate, reorder
- [ ] **OpenAPI export and Dart client** - `[MVP]` spec committed, CI fails when stale (R8); generate the Dart client
- [ ] **Optimistic concurrency** - `[MVP]` reject writes with a stale `version`

### Mobile (Flutter, Android)

- [ ] **Flutter project skeleton** - `[MVP]` CLI scaffold and dependencies installed (`flutter_riverpod`, `freezed`, `go_router`, `dio`, `mocktail`, `riverpod_lint` active, `ProviderScope` wired); still remaining: feature folders (`lib/core`, `lib/features`) and pinning Flutter version in `mise.toml` when CI builds mobile
- [ ] **Sign-in screen and session handling** - `[MVP]` secure token storage, sign out
- [ ] **Home: project list** - `[MVP]` General first, then projects; pin and archive
- [ ] **Board screen** - `[MVP]` R3: status bar with counts, one column at a time, full-width cards, floating + button
- [ ] **Swipe to advance and the → button** - `[MVP]` with haptic feedback
- [ ] **Task detail sheet** - `[MVP]` status, short description, subtask checklist with progress, linked notes placeholder
- [ ] **Card long-press menu** - `[MVP]` move, duplicate, archive, delete
- [ ] **Undo toast** - `[MVP]` after delete, move and archive
- [ ] **Empty states, sample project on first run** - `[MVP]`
- [ ] **Offline banner and retry** - `[MVP]` v1 is online-only; fail gracefully
- [ ] **Dark mode, edge-to-edge, back gesture, TalkBack labels, system font scale** - `[MVP]` baseline Android quality

## Phase 2: Notes and links

- [ ] **Notes API** - `[MVP]` CRUD, move between projects, version check (R4)
- [ ] **Link table API** - `[MVP]` task-note links, backlinks in both directions (R5)
- [ ] **Markdown renderer with `mermaid` block builder** - `[MVP]` `flutter_markdown_plus`; unknown blocks fall back to code
- [ ] **`DiagramView` with fallback** - `[MVP]` pinned `mermaid_flutter`; show the code block and error on failure
- [ ] **Editor: Read, Edit, Source modes** - `[MVP]` plain `TextField`; switching modes never changes content
- [ ] **Toolbar** - `[MVP]` headings, bold/italic/strike, lists, checklist, link, code, quote, table
- [ ] **Diagram templates** - `[MVP]` insert flowchart, ER, class and sequence skeletons
- [ ] **Autosave** - `[MVP]` debounce; never lose typed text
- [ ] **Create note from a task** - `[MVP]` new note in the same project, already linked
- [ ] **Quick capture to General** - `[MVP]` home + button, no project question (R6)
- [ ] **Move note to a project** - `[MVP]` from General or any project
- [ ] **Copy as Markdown and export `.md`** - `[MVP]`
- [ ] **Notes tab per project and a global Notes list** - `[MVP]`

## Phase 3: Agents (MCP)

- [ ] **Per-agent API keys** - `[MVP]` create, name, revoke; every agent action records the key name
- [ ] **MCP server, stateless Streamable HTTP** - `[MVP]` served from the API (R9)
- [ ] **`get_project_state`** - `[MVP]` bounded size, only essential fields: progress, in progress, next, open subtasks, recent notes
- [ ] **Read tools** - `[MVP]` `list_projects`, `list_tasks`, `get_task`, `get_note`; field selection and cursor pagination; hard output limits
- [ ] **Agent badge in the UI** - `[MVP]` items created by an agent are marked and show the key name
- [ ] **Tool descriptions and a short usage guide for agents** - `[MVP]` test with a real agent workflow before widening

## Phase 4: Cross-project views and P1 features

### Views and navigation

- [ ] **Active view** - `[MVP]` all tasks in Doing across projects, grouped by project (R7, pending confirmation)
- [ ] **Global search** - `[P1]` tasks and notes, fuzzy matching
- [ ] **Quick switcher and recently opened** - `[P1]` jump to a project, task or note
- [ ] **Trash with restore** - `[P1]` uses soft delete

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
- [ ] **Pin notes** - `[P1]`
- [ ] **Revision history with restore** - `[P1]` `note_revisions` with `created_by`
- [ ] **Images in notes** - `[P1]` file storage and upload

### Agents and data

- [ ] **MCP write tools** - `[P1]` `create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note`
- [ ] **Scoped keys** - `[P1]` read-only or read-write, per project (least privilege)
- [ ] **Idempotency keys and dry-run for bulk writes** - `[P1]`
- [ ] **Agent activity log with one-tap revert** - `[P1]`
- [ ] **"Project context" note** - `[P1]` pinned note always included in `get_project_state`
- [ ] **Share task or note as text, copy task as Markdown** - `[P1]`
- [ ] **Export all data as a zip of `.md` files** - `[P1]` needed because the app is open to anyone
- [ ] **Account and data deletion, rate limits per user** - `[P1]` needed once strangers can sign up

## Phase 5: Platforms

- [ ] **Web app** - `[P2]` TanStack Start (React) with shadcn/ui, shares the OpenAPI client; port the shortU conventions into `apps/web/AGENTS.md`; deploy to Workers
- [ ] **Desktop with Tauri** - `[P2]` wraps the web app; system-browser OAuth with deep link
- [ ] **Offline-first sync** - `[P2]` evaluate a sync engine; schema is already sync-ready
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
- [x] ~~API scaffold~~ (2026-12-18) - Worker and Bun entry points, schema draft, Dockerfile, four GitHub workflows; tested locally, see the verification list in Phase 1
- [x] ~~Interactive HTML mockup v2~~ (2026-12-19) - note: it still shows due dates and the Today view, which were removed afterwards
- [x] ~~Feature research and catalog~~ (2026-12-20) - Linear, Things, Todoist, Obsidian, MCP design guidance
- [x] ~~Scaffold aligned with AGENTS.md and renamed to Not~~ (2026-12-23) - snake_case JSON, `API_` variables with fail-fast `validateApiConfig()`, `modules/projects`, `withDb`, schema with shared fields, `project_members` and links; first migration regenerated (never applied outside a local test database)
- [x] ~~Tooling baseline~~ (2026-12-23) - Biome, `bun test` (9 tests), `mise run lint`, `api:test`, `test`; CI runs lint, typecheck and tests
- [x] ~~Validation switched to Zod 4~~ (2026-12-24) - OpenAPI generated from Zod schemas, snake_case output, no `$schema` noise; verified with tests, the Worker bundle (about 340 KiB gzip) and the Worker runtime against PostgreSQL
- [x] ~~Full monorepo framework & dependency setup~~ (2026-12-24) - Official CLI scaffolds for `apps/api` (Elysia 2 RC, MuMu structure, port 3001), `apps/web` (TanStack Start SSR, port 3000), `apps/desktop` (Tauri 2 + Vite React SPA, port 3002), `apps/mobile` (Flutter Android + `riverpod_lint`), and shared `packages/ui` (`@not/ui`, shadcn `base-luma` + Noto Sans); centralized `.env.example` & `.gitignore`; Biome + `@shadcn/lint` + all 4 TS typechecks green
