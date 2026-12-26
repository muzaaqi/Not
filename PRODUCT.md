# PRODUCT.md: Not

**Status:** Draft v0.7 · **Last updated:** 2026-12-24 · **Owner:** Zaki

A task, notes and project manager built for people and their AI agents. Items marked **(proposed)** are
recommendations that are not confirmed decisions yet. See the decision log at the end.

## 1. Summary

Not organizes work around **projects** (university courses and personal projects). Each project has a kanban
board of tasks and a set of Markdown notes, and tasks and notes can be linked to each other. Everything is exposed
through an API and an MCP server, so an AI agent can read and update the same data as the human and restore a
project's context at the start of any session. The first release targets Android.

## 2. Problem statement

The author is a university student whose current tools fail in three ways:

1. **Tasks and notes are separate and cannot be linked.** Notes about a task live somewhere else, so the map of
   "what relates to what" is lost.
2. **Project roadmaps live in his head and in Markdown files.** Items get forgotten, and nothing tracks progress.
3. **AI agents lose context.** When the context window fills or is compacted, agents skip roadmap items because
   the roadmap is not a structured, queryable source of truth.

Impact: missed work, repeated explanations to agents, and notes that nobody can find again. These happen every
week during the semester.

## 3. Target users

Not is meant to be usable by **anyone** who organizes work into projects, tasks and notes. It is designed first around
two launch personas, the author's own needs, so that real use drives the product. When a trade-off is needed,
the launch personas decide it, and nothing in the product should assume the user is a student or a developer.

| User                          | Description                                                         | Needs                                                                                                       |
| ----------------------------- | ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| **Anyone (general user)**     | A person with several areas of work or life, mostly on a phone      | Fast capture without filing decisions, simple project boards, linked notes, one view of what is in progress |
| **Launch persona: student**   | Manages several courses plus personal projects                      | Courses as projects, a General space for loose notes and tasks, notes linked to assignments                 |
| **Launch persona: developer** | Builds software projects, often with AI coding agents               | Project roadmaps as structured data, Markdown notes with Mermaid diagrams, an API and MCP access for tools  |
| **AI agents**                 | Coding or research assistants acting on a user's behalf through MCP | Structured project state, safe write access, traceable actions                                              |

**Design implications of "anyone":** every record belongs to a project, and a user can only reach projects they are a member of (in v1 every project has exactly one member, its owner);
each user gets their own General project; agents act only with the owning user's API keys; wording and defaults avoid
student- or developer-only jargon. Features that serve only one persona stay optional.

## 4. Goals and non-goals

### Goals

1. Capture a task or note in under 5 seconds from the home screen without choosing a project.
2. Any task can be linked to notes and any note to tasks, reachable in one tap from either side.
3. A project roadmap lives in the app as data (tasks with up to two levels), replacing roadmap Markdown files.
4. An agent can restore a project's context at session start with a single call.
5. The author uses the app daily for four consecutive weeks during a semester.

### Non-goals (v1)

| Non-goal                                              | Why                                                                                                                                |
| ----------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Collaboration and sharing between users in v1         | Planned right after the MVP (group coursework). v1 prepares the schema through project membership but ships single-member projects |
| Due dates, reminders, calendar and email integrations | Not needed; the board status is enough for tracking work                                                                           |
| Block-based WYSIWYG editor                            | Markdown stays the single source of truth (simple for agents, portable)                                                            |
| Freeform drawing or whiteboard                        | Mermaid text diagrams cover the diagram need                                                                                       |
| Full offline sync                                     | The schema is kept sync-ready, but the sync engine is a later decision                                                             |
| iOS release                                           | Android first; Sign in with Apple only matters once iOS ships                                                                      |
| Gantt charts, time tracking                           | Out of scope for the problem being solved                                                                                          |

## 5. Core concepts

| Entity         | Definition                                                    | Key rules                                                                                                                                                           |
| -------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Project**    | Owner of tasks and notes (a course, a thesis, a side project) | Has a name, icon, archive flag. Each user has one built-in **General** project (`is_inbox`) that cannot be deleted                                                  |
| **Task**       | A unit of work shown as a kanban card                         | Belongs to exactly one project. Status `todo` / `doing` / `done`. Short description, `parent_id` (maximum two levels: task and subtask)                             |
| **Note**       | A Markdown document                                           | Belongs to exactly one project (General if none). Can be moved between projects                                                                                     |
| **Link**       | Many-to-many relation between a task and a note               | Source of truth for backlinks. `[[wiki links]]` in text are for note-to-note references                                                                             |
| **Actor**      | Who created or changed a record                               | Every record carries `created_by` (`human` or `agent`) and the id of the user it was done for                                                                       |
| **Membership** | Connects a user to a project with a role                      | v1: exactly one row per project (role `owner`). Every access check goes through membership, so sharing later needs no rewrite. General projects can never be shared |

Shared record fields: UUID `id`, `created_by`, `created_at`, `updated_at`, soft delete (`deleted_at`), and an integer `version` that increases on every change (conflict detection between devices, agents and later collaborators). These keep the
schema friendly to agents and to a future sync engine.

A roadmap is modeled as parent tasks ("phases") with subtasks. A separate `milestone` entity is not needed in v1
**(proposed)**.

## 6. Key user flows

1. **Quick capture.** From the home screen tap **+**, choose Note or Task, type a title, Save. The item goes to
   General. No project question is asked.
2. **New course assignment.** Open the course project, tap **+**, add the task, open it, tap **Create note**
   (a note in the same project, already linked), then move the card to Doing.
3. **See what is in progress.** Open **Active** to see every task in Doing across all projects, grouped by
   project.
4. **Agent resumes a project.** A new agent session calls `get_project_state` and receives progress, tasks in
   progress, next tasks, open subtasks and recent notes.
5. **Triage.** Open General, open an item, tap **Move to project**.

## 7. Requirements

### P0: must have for v1

| ID  | Requirement                                                                            | Acceptance criteria                                                                                                                                                                           |
| --- | -------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R1  | **Sign-in with Google** on Android                                                     | Given a new user, when they sign in with Google, then an account and the General project exist. Sign-out and re-sign-in restore the same data                                                 |
| R2  | **Projects**: create, rename, archive. General project is built in                     | General cannot be deleted. Archived projects are hidden from the home list but remain searchable by direct link                                                                               |
| R3  | **Kanban board per project**                                                           | See R3 details below                                                                                                                                                                          |
| R4  | **Notes** in Markdown with Read, Edit and Source modes                                 | See section 9                                                                                                                                                                                 |
| R5  | **Task-note links** with backlinks                                                     | Given a task linked to a note, when the note is opened, then the task appears under backlinks, and vice versa. **Create note** inside a task creates a note in the same project and links it  |
| R6  | **Quick capture** to General                                                           | Given the home screen, when the user adds an item, then no project is requested and the item appears in General                                                                               |
| R7  | **Active view** across projects **(proposed, replaces the due-date based Today view)** | Shows all tasks with status Doing from every project, grouped by project, with one tap to open the task                                                                                       |
| R8  | **API with OpenAPI spec** and a generated Dart client                                  | The spec is committed and CI fails when it is stale. All entities expose `created_by`                                                                                                         |
| R9  | **MCP server, read tools** (see section 10)                                            | An agent can call `get_project_state` and receive a compact summary that matches the board                                                                                                    |
| R10 | **Access control through project membership**                                          | Given two users, when user A requests a project of user B, then the API answers not found. Task, note and link queries are scoped by project membership, never by a user id column on the row |

**R3 details (kanban on mobile):**

- Given a project, when the board opens, then a status bar shows Todo, Doing, Done with counts, and one column is
  shown at a time with full-width cards.
- When the user swipes a card to the right, then its status advances one step; a visible **→** button does the same.
- A floating **+** button adds a task to Todo.
- A card shows title, subtask progress, linked-note count and an agent badge when `created_by = agent`.
- Subtasks are limited to one level below a task.

### P1: nice to have, fast follow

- Note revision history (needed once agents write notes; revert a bad edit).
- Global search across tasks and notes.
- MCP write tools (create task, update status, append to note, link task and note) with per-agent API keys.
- Live-preview Markdown editor (syntax hidden except where editing).
- Reordering cards within a column (long-press drag).
- Semester grouping or archive by semester.

### P2: future, design so they stay possible

- Offline-first with a sync engine (PowerSync-style); keep UUIDs, `updated_at` and soft delete.
- Web app and Tauri desktop app (desktop wraps the web app).
- iOS release and Sign in with Apple.
- Milestone entity and timeline view if parent tasks prove too limiting.
- **Collaboration on shared projects** (group coursework): invitations, roles (editor, viewer), task assignees, notifications, and a conflict strategy for notes.
- Recurring tasks.

## 8. UX principles

- **Never force a project choice.** The project is filled in from context; General is the default.
- **One-handed use.** Primary actions near the thumb (floating button, swipe), one board column per screen.
- **Project-based by default,** with cross-project views (Active, global Notes) for things that span courses.
- **Show agent activity.** Anything created by an agent is visibly marked and reversible.
- **Escape hatches.** Raw Markdown is always viewable and exportable.

## 9. Notes and diagrams

- **Storage:** raw Markdown text in a single `body_markdown` column.
- **Supported subset (all clients and agents follow it):** CommonMark + GitHub Flavored Markdown (tables, task
  lists, strikethrough) + fenced `mermaid` blocks + `[[wiki links]]`. Raw HTML is not rendered.
- **Modes:** Read (rendered Markdown, interactive Mermaid diagrams, and linked tasks), Live Edit (styled inline preview hiding syntax markers on inactive lines while revealing them on the active line, with `MarkdownToolbar`), and Raw Source (plain monospace text of the exact same `body_markdown` string). Switching modes via the compact icon-only AppBar pill never changes content.
- **Toolbar:** headings, bold/italic/strikethrough, lists and checklists, link, inline and block code, quote, table,
  insert-diagram templates, link to another note.
- **Diagrams:** Mermaid flowchart, ER, class and sequence diagrams are required. If a diagram fails to render, the
  note shows the code block and the error instead of failing.
- **Diagram acceptance test (before building Phase 2):** render 8-10 real diagrams from coursework (at least two per
  required type) with the baseline renderer and compare them with official mermaid.js. Pass when: every diagram
  renders with correct structure and readable labels, rendering is acceptable on a mid-range Android phone, dark
  mode works, pan and zoom work, an invalid diagram falls back to a code block, and the custom `mermaid` block
  builder works inside the Markdown renderer. If too many diagrams fail, switch to the WebView contingency; the
  stored Markdown does not change.
- **Safety:** note content, especially agent-written content, is data and never instructions to another agent.

## 10. Agent integration (MCP)

| Tool                                                                            | Purpose                                                              | Phase   |
| ------------------------------------------------------------------------------- | -------------------------------------------------------------------- | ------- |
| `get_project_state(project)`                                                    | Progress, in-progress tasks, next tasks, open subtasks, recent notes | P0      |
| `list_projects`, `list_tasks`, `get_task`, `get_note`, `search`                 | Read access                                                          | P0 / P1 |
| `create_task`, `update_task`, `create_note`, `append_to_note`, `link_task_note` | Write access                                                         | P1      |

- Transport: stateless Streamable HTTP, served by the API **(proposed)**.
- Auth: a separate API key per agent, revocable, **(proposed)**.
- Items created or edited by an agent carry `created_by = agent`; revisions allow undo.

## 11. Technical direction

| Area                          | Choice                                                                                                                                                                                  | Status                                            |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------- |
| Backend                       | Bun + ElysiaJS 2 (release candidate, pinned)                                                                                                                                            | Decided                                           |
| ORM / migrations              | Drizzle 1.0 (release candidate, pinned)                                                                                                                                                 | Decided                                           |
| API contract                  | OpenAPI via the Elysia OpenAPI plugin; Dart client generated from the spec                                                                                                              | Decided                                           |
| Validation                    | Zod 4 through Standard Schema; OpenAPI generated from the same schemas                                                                                                                  | Decided (verified on Bun and Workers)             |
| Database                      | PostgreSQL on Neon                                                                                                                                                                      | Decided                                           |
| Auth                          | Better Auth hosted in the API, serving web, mobile and agents                                                                                                                           | Proposed                                          |
| Mobile                        | Flutter (Android first), Riverpod 3 with codegen, Freezed 3, go_router, Dio                                                                                                             | Proposed defaults                                 |
| Web                           | TanStack Start (React 19, default SSR) with shadcn `base-luma` (`@base-ui/react`) via `@not/ui` on Tailwind v4                                                                          | Decided                                           |
| Desktop                       | Tauri 2 with Vite + React 19 SPA (offline-first ready), sharing `@not/ui`                                                                                                               | Decided                                           |
| UI language                   | en-US only                                                                                                                                                                              | Decided                                           |
| Deployment                    | Cloudflare Workers (API through Hyperdrive) plus Docker image; GitHub Actions                                                                                                           | Decided direction                                 |
| Domain and hosting accounts   | `not.muzone.my.id`; code on GitHub; Cloudflare, Neon and other accounts already exist                                                                                                   | Decided                                           |
| Monorepo                      | Bun workspaces + mise, `apps/` and `packages/` layout                                                                                                                                   | Decided direction                                 |
| Markdown renderer (Read mode) | `flutter_markdown_plus`, with a custom builder for `mermaid` code blocks                                                                                                                | Baseline (confirm in the Phase 2 acceptance test) |
| Mermaid diagram renderer      | `mermaid_flutter` (native, pure Dart, exact version pinned), wrapped in our own `DiagramView` with a code-block fallback. Contingency: WebView + bundled mermaid.js                     | Decided (pinned `0.8.0`)                          |
| Note editor (Edit mode)       | `LiveMarkdownEditingController` with active-line syntax reveal and custom `MarkdownToolbar`; Raw Source stays plain monospace; compact icon-only AppBar pill (`Read`, `Edit`, `Source`) | Decided for MVP                                   |

## 12. Success metrics

These are personal-use hypotheses, not business targets.

| Type    | Metric                                             | Target                                       |
| ------- | -------------------------------------------------- | -------------------------------------------- |
| Leading | Time to capture an item from the home screen       | Under 5 seconds                              |
| Leading | Share of new notes with at least one linked task   | At least 50% after two weeks                 |
| Leading | Agent sessions that start with `get_project_state` | Most sessions on projects tracked in the app |
| Lagging | Days with at least one interaction                 | 4 consecutive weeks of daily use             |
| Lagging | Roadmap Markdown files still maintained by hand    | None for tracked projects                    |

## 13. Phasing

| Phase               | Scope                                                                                                                                                              |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 0. Checks           | Diagram acceptance test (section 9) with the baseline renderer; confirm Google sign-in on Android                                                                  |
| 1. Walking skeleton | Auth, projects, tasks, kanban on Android, deployed end to end (Workers + Hyperdrive)                                                                               |
| 2. Notes and links  | Markdown notes, three modes, task-note links, backlinks, quick capture, General project                                                                            |
| 3. Agents           | OpenAPI-driven read tools over MCP, agent badge in the UI                                                                                                          |
| 4. Cross-project    | Active view, search, revisions, MCP write tools                                                                                                                    |
| 5. Platforms        | Web, desktop (Tauri), offline sync, iOS                                                                                                                            |
| 6. Collaboration    | Invitations, roles (editor, viewer), assignees, notifications; notes use revisions and the `version` check first, real-time co-editing only if it proves necessary |

No external deadline. The semester calendar is the soft constraint: phases 1-2 should be usable early in a semester.

## 14. Open questions

**Blocking**

- None at the moment. The diagram renderer is a baseline with an acceptance test (section 9), not an open choice.

**Non-blocking**

- Proposed defaults that are not confirmed yet: subtasks are tasks with `parent_id`, shown as a checklist inside the parent and not as board cards (status todo/done only); a `position` column for card order; no priority or labels in v1; agent identity recorded as `created_by` plus the API key name.
- Which social providers beyond Google, and when? _(Zaki)_
- Is the parent-task model enough for roadmaps, or is a milestone entity needed? _(Zaki, after real use)_

## 15. Decision log

| Date       | Decision                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-18 | Backend on Bun + Elysia; Drizzle 1.0 RC; OpenAPI as the contract; deployment target Cloudflare Workers plus Docker; Bun workspaces + mise                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 2026-12-19 | Diagram renderer baseline: native `mermaid_flutter` (WebView + mermaid.js as contingency); editor: `TextField` with toolbar for the MVP                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| 2026-12-19 | Database: Neon. Android first; app is project-based; tasks shown as kanban; notes are Markdown with Mermaid diagrams and a raw view; courses become projects; items without a project go to a built-in General project, and no project choice is forced on creation                                                                                                                                                                                                                                                                                                                                                                    |
| 2026-12-19 | App name: **Not**, served from `not.muzone.my.id`. No due dates; the Today view is replaced by a proposed cross-project Active view. Design is not started yet                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 2026-12-20 | Audience: open to anyone, designed first around the student and developer launch personas                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 2026-12-20 | Collaboration: after the MVP, but the schema is membership-based from day one (R10)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 2026-12-24 | Validation: Zod 4. UI language: en-US only. Monorepo scaffolded via official CLIs (`apps/api` Elysia 2 RC on port 3001, `apps/web` TanStack Start default SSR on port 3000, `apps/desktop` Tauri 2 + Vite React SPA on port 3002, `apps/mobile` Flutter Android with `riverpod_lint`, `packages/ui` shared `@not/ui` shadcn `base-luma` with Noto Sans). Centralized `.env.example`/`.env.local` and `.gitignore` at repo root; `@shadcn/lint` enforced alongside Biome                                                                                                                                                                |
| 2026-12-25 | Schema v1 locked via `/grill-me`: same-project `task_note_links` enforced by active-row DB trigger (`enforce_task_note_link_same_project`); moving a task cascades `project_id` to subtasks (`ON UPDATE CASCADE`) and soft-deletes old links; agent attribution stores `created_by_api_key_id` and snapshot `created_by_label`; `pinned_at`, `note_revisions`, and Better Auth (`users`, `sessions`, `accounts`, `verifications`, `apikeys`) included in initial migration; `created_by_user_id` is `NOT NULL REFERENCES users(id)`; `tasks.position` is gap-based integer (step 1024); `pg_trgm`/GIN search index deferred to Phase 4 |
| 2026-12-25 | API contract finalized before client generation: note list endpoints return `NoteSummarySchema` with SQL-truncated `body_preview` (`left(body_markdown, 240)`) and keep full `body_markdown` on detail/mutation endpoints; all list endpoints use keyset cursor pagination (`{ items, next_cursor }`, default `limit=30`, max `100`) for infinite scroll without page numbers; archived projects (`archived_at IS NOT NULL`) are read-only (`409 Conflict`) except unarchive (`archived: false`) and delete                                                                                                                            |
| 2026-12-25 | Mobile v1 decisions confirmed: Android v1 is **offline-first** (local database + outbox sync queue + `version`/`expected_version` conflict resolution); diagram renderer is `mermaid_flutter` `0.8.0` wrapped in `DiagramView` with code-block fallback; `apps/mobile` follows a feature-first layout (`lib/core/{api,database,sync,router,storage,theme,strings,widgets}` and `lib/features/{auth,projects,tasks,notes}/{data,providers,ui}`)                                                                                                                                                                                         |
| 2026-12-26 | Mobile Note Editor UX finalized: replaced the full-width 3-tab segmented bar below the AppBar with a compact icon-only pill (`bookOpen`, `pencil`, `code` with `Tooltip` and `Semantics` labels) in the AppBar to reclaim vertical space above the soft keyboard. Edit mode uses `LiveMarkdownEditingController` (Bear/Obsidian-style live preview hiding markers on inactive lines and revealing them on the active line), while Raw Source stays plain monospace using the exact same controller instance so `body_markdown` is never mutated.                                                                                       |
