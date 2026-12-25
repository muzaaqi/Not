# Schema v1 & Neon Dev Branch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Isolate development on a dedicated Neon `dev` branch and complete Schema v1 (Better Auth tables + API keys, normalized domain tables with all 8 `/grill-me` decisions, PostgreSQL constraints and indexes from the 4 Postgres/Neon skills, first migration generated, reviewed, and applied to Neon `dev`).

**Architecture:** Use `npx --yes neon@latest checkout dev --create` to isolate dev from `production` and pull direct (`API_DATABASE_URL_UNPOOLED`) and pooled (`API_DATABASE_URL`) URLs into root `.env.local`. Generate Better Auth's Drizzle schema (`users`, `sessions`, `accounts`, `verifications`, `apikeys`) via official `@better-auth/cli` with `@better-auth/drizzle-adapter/relations-v2`, then finalize the modular `snakeCase.table` schema in `apps/api/src/db/schema/`, enforce DB invariants (`CHECK`, partial unique indexes, same-project subtask composite FK with `ON UPDATE CASCADE`, same-project active link check), generate one clean initial migration, apply it to Neon `dev`, and verify constraints live against PostgreSQL 18.7.

**Tech Stack:** Neon CLI (`9.23.0`), PostgreSQL `18.7`, Drizzle ORM `1.0.0-rc.6` & `drizzle-kit` `1.0.0-rc.6`, `postgres` `4.3.0`, Better Auth `1.7.32` (`@better-auth/drizzle-adapter/relations-v2`, `@better-auth/api-key`, `bearer`), `bun test`.

**Spec:** `/grill-me` decisions Q1–Q8 (2026-12-25), `AGENTS.md` rules 3, 5, 7, 8, 9, 41, `PRODUCT.md` section 5 & R1–R10, `TASK.md` "Schema v1".

**Skills consulted:** `postgresql-table-design`, `supabase-postgres-best-practices`, `postgresql-optimization`, `neon-postgres`.

## Global Constraints

- Active git branch: `feat/schema-v1` (never commit directly to `main`).
- Zero code comments (inline, block, or JSDoc) in authored source files per global engineering preference.
- Zero AI attribution in commit messages.
- Official CLI first: Better Auth schema generated via `bunx @better-auth/cli@latest generate` (fallback `npx`).
- Migrations run ONLY against `API_DATABASE_URL_UNPOOLED` (direct, non-pooled) on Neon **`dev`** branch, never `production`.
- All physical DB columns `snake_case` via Drizzle `snakeCase.table`; all Drizzle TS properties `camelCase`; all JSON wire fields `snake_case`.
- Pinned RC versions stay untouched (`drizzle-orm@1.0.0-rc.6`, `drizzle-kit@1.0.0-rc.6`, `elysia@2.0.0-rc.11`).
- No `sql.raw`; `sql` templates only for `CHECK` and partial index predicates.

## Review Focus

1. **Move-to-project vs soft-deleted links:** A rigid composite FK `(task_id, project_id)` on `task_note_links` would block moving a task to another project if _any_ soft-deleted historical link still referenced `(task_id, old_project_id)`. Solve by keeping `task_note_links.project_id` synced for active links and enforcing same-project via a PostgreSQL `BEFORE INSERT OR UPDATE` trigger on active rows (`WHEN NEW.deleted_at IS NULL`) — verified in Task 6 live DB test.
2. **Subtask move-to-project atomicity:** Composite FK `(parent_id, project_id) -> tasks(id, project_id)` MUST use `ON UPDATE CASCADE` so moving a parent task cascades `project_id` to its subtasks cleanly without FK errors — verified in Task 3 & Task 6.
3. **Self-referential task:** `tasks.parent_id = tasks.id` must be rejected by `CHECK (parent_id IS DISTINCT FROM id)` — verified in Task 3 & Task 6.
4. **Revoked agent key badge:** `baseColumns` stores both `created_by_api_key_id` (nullable) and `created_by_label` (snapshot) so revoking/deleting an API key never blanks out the UI badge — verified in Task 2.
5. **Direct vs pooled migration connection:** `drizzle.config.ts` must connect via `API_DATABASE_URL_UNPOOLED` (no `-pooler`), never the pooled endpoint — verified in Task 1 & Task 6.

---

### Task 1: Isolate Neon `dev` branch and wire `.env.local`

**Files:**

- Modify (local gitignored): `.env.local`, `.neon`

**Interfaces:**

- Produces: Neon branch `dev` checked out locally; `.env.local` has `API_DATABASE_URL` (pooled) and `API_DATABASE_URL_UNPOOLED` (direct) pointing to `dev` (not `production`).

- [ ] **Step 1: Create and checkout Neon `dev` branch**
      Run: `npx --yes neon@latest checkout dev --create`
      Expected: creates branch `dev` (with `ttl: 7d` from `neon.ts`) and pulls `dev` env vars into `.env.local`.
- [ ] **Step 2: Sync `API_DATABASE_URL` and `API_DATABASE_URL_UNPOOLED` in `.env.local`** to match the newly pulled `DATABASE_URL` and `DATABASE_URL_UNPOOLED` (without printing secret values).
- [ ] **Step 3: Verify branch isolation**
      Run: check `NEON_BRANCH` in `.env.local` equals `dev` and verify `API_DATABASE_URL_UNPOOLED` does not contain `-pooler`.
      Expected: `NEON_BRANCH=dev`, direct URL has no `-pooler`, `SELECT 1` succeeds against `dev`.

---

### Task 2: Generate Better Auth Drizzle schema (`users`, `sessions`, `accounts`, `verifications`, `apikeys`)

**Files:**

- Create: `apps/api/src/utils/auth.ts`
- Create (via CLI): `apps/api/src/db/schema/auth.ts`
- Modify: `apps/api/src/db/schema/index.ts`
- Test: `apps/api/tests/db/schema.test.ts`

**Interfaces:**

- Produces: `users`, `sessions`, `accounts`, `verifications`, `apikeys` (plural table names via `usePlural: true`) and `authRelations` exported from `apps/api/src/db/schema/auth.ts` and re-exported from `apps/api/src/db/schema/index.ts`.

- [ ] **Step 1: Write minimal Better Auth config in `apps/api/src/utils/auth.ts`**
      Configure `betterAuth` with `drizzleAdapter(db, { provider: 'pg', usePlural: true })` from `@better-auth/drizzle-adapter/relations-v2`, `plugins: [bearer(), apiKey()]`, and `advanced: { database: { joins: true } }` (using placeholder secret/db only for CLI schema generation; real runtime wiring comes in the Auth task).
- [ ] **Step 2: Generate auth schema via official CLI**
      Run (in `apps/api`): `bunx @better-auth/cli@latest generate --config src/utils/auth.ts --output src/db/schema/auth.ts -y` (fallback `npx` if `bunx` hangs).
      Expected: creates `apps/api/src/db/schema/auth.ts` containing `users`, `sessions`, `accounts`, `verifications`, `apikeys`, and `authRelations`.
- [ ] **Step 3: Normalize `auth.ts` column casing if needed**
      Verify every generated column in `auth.ts` uses physical `snake_case` names (e.g., `email_verified`, `created_at`, `user_id`) and zero comments. Re-export `export * from './auth'` in `apps/api/src/db/schema/index.ts`.
- [ ] **Step 4: Add failing test then verify pass** in `apps/api/tests/db/schema.test.ts` asserting `users`, `sessions`, `accounts`, `verifications`, `apikeys` exist and all column names match `/^[a-z][a-z0-9_]*$/`.
      Run: `bun run --cwd apps/api test tests/db/schema.test.ts`
      Expected: PASS.
- [ ] **Step 5: Commit** `feat(db): generate Better Auth and API key Drizzle schema`

---

### Task 3: Update `base.ts`, `projects.ts`, and `tasks.ts` (Q3, Q4, Q5, Q6, Q8)

**Files:**

- Modify: `apps/api/src/db/schema/base.ts`
- Modify: `apps/api/src/db/schema/projects.ts`
- Modify: `apps/api/src/db/schema/tasks.ts`
- Modify: `apps/api/src/modules/projects/model.ts`, `apps/api/src/modules/projects/service.ts`, `apps/api/tests/helpers.ts`, `apps/api/tests/modules/projects.test.ts` (for `pinned_at` on `projects` and `createdByUserId` non-null)
- Test: `apps/api/tests/db/schema.test.ts`

**Interfaces:**

- Produces in `base.ts`:
  - `createdByUserId: text().notNull().references(() => users.id)` (Q8)
  - `createdByApiKeyId: text()` (nullable, Q3)
  - `createdByLabel: text()` (nullable snapshot, Q3)
- Produces in `projects.ts`:
  - `pinnedAt: timestamp({ withTimezone: true })` (Q5)
  - `CHECK` constraints: `projects_name_non_empty` (`length(trim(name)) > 0`), `projects_version_positive` (`version >= 1`).
  - `project_members`: `userId: text().notNull().references(() => users.id)`, `CHECK (version >= 1)`.
- Produces in `tasks.ts`:
  - `unique('tasks_id_project_unique').on(table.id, table.projectId)`
  - Composite FK `tasks_parent_same_project_fkey`: `(parent_id, project_id) -> tasks(id, project_id)` with `onUpdate: 'cascade'` (Q4 & Q2)
  - `CHECK` constraints: `tasks_no_self_parent` (`parent_id IS DISTINCT FROM id`), `tasks_position_non_negative` (`position >= 0`), `tasks_version_positive` (`version >= 1`), `tasks_title_non_empty` (`length(trim(title)) > 0`).
  - Indexes: `tasks_board_idx (project_id, status, position) WHERE deleted_at IS NULL`, `tasks_parent_idx (parent_id) WHERE deleted_at IS NULL`, **`tasks_active_idx (project_id, updated_at) WHERE status = 'doing' AND deleted_at IS NULL`** (Active view R7).

- [ ] **Step 1: Write failing tests** in `apps/api/tests/db/schema.test.ts` asserting:
  - `baseColumns` has `created_by_user_id` (`notNull === true`, FK to `users`), `created_by_api_key_id`, `created_by_label`.
  - `projects` has `pinned_at` and `CHECK` constraints.
  - `tasks` has `tasks_id_project_unique`, composite FK `tasks_parent_same_project_fkey` with `onUpdate === 'cascade'`, `tasks_no_self_parent` CHECK, and `tasks_active_idx`.
- [ ] **Step 2: Run** `bun run --cwd apps/api test tests/db/schema.test.ts`. Expected: FAIL.
- [ ] **Step 3: Implement** updates in `base.ts`, `projects.ts`, `tasks.ts` (and align `modules/projects/*` + `tests/helpers.ts` for `pinned_at` and non-null `createdByUserId`).
- [ ] **Step 4: Run** `bun run --cwd apps/api test` and `bun run --cwd apps/api typecheck`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(db): add user FK, agent attribution, pinned_at, and task constraints`

---

### Task 4: Update `notes.ts`, `links.ts`, and add `revisions.ts` (`note_revisions`)

**Files:**

- Modify: `apps/api/src/db/schema/notes.ts`
- Modify: `apps/api/src/db/schema/links.ts`
- Create: `apps/api/src/db/schema/revisions.ts`
- Modify: `apps/api/src/db/schema/index.ts`
- Test: `apps/api/tests/db/schema.test.ts`

**Interfaces:**

- Produces in `notes.ts`:
  - `pinnedAt: timestamp({ withTimezone: true })` (Q5)
  - `unique('notes_id_project_unique').on(table.id, table.projectId)`
  - `CHECK` constraints: `notes_title_non_empty` (`length(trim(title)) > 0`), `notes_version_positive` (`version >= 1`).
  - Indexes: `notes_project_recent_idx (project_id, updated_at) WHERE deleted_at IS NULL`, **`notes_global_recent_idx (updated_at) WHERE deleted_at IS NULL`** (global Notes list).
- Produces in `links.ts`:
  - `projectId: uuid().notNull().references(() => projects.id)`
  - `CHECK (version >= 1)`
  - Indexes: `task_note_links_active_unique (task_id, note_id) WHERE deleted_at IS NULL`, `task_note_links_note_idx (note_id) WHERE deleted_at IS NULL`, `task_note_links_project_idx (project_id) WHERE deleted_at IS NULL`.
- Produces in `revisions.ts`:
  - `noteRevisions = snakeCase.table('note_revisions', { id: uuid().primaryKey().defaultRandom(), noteId: uuid().notNull().references(() => notes.id), revisionNumber: integer().notNull(), title: text().notNull(), bodyMarkdown: text().notNull(), createdBy: actor().notNull().default('human'), createdByUserId: text().notNull().references(() => users.id), createdByApiKeyId: text(), createdByLabel: text(), createdAt: timestamp({ withTimezone: true }).notNull().defaultNow() }, ...)`
  - `uniqueIndex('note_revisions_note_rev_unique').on(table.noteId, table.revisionNumber)`
  - `index('note_revisions_note_created_idx').on(table.noteId, table.createdAt)`
  - `CHECK (revision_number >= 1)`

- [ ] **Step 1: Write failing tests** in `apps/api/tests/db/schema.test.ts` asserting `notes.pinned_at`, `notes_global_recent_idx`, `task_note_links.project_id`, and `note_revisions` columns/unique/index/CHECK.
- [ ] **Step 2: Run** `bun run --cwd apps/api test tests/db/schema.test.ts`. Expected: FAIL.
- [ ] **Step 3: Implement** `notes.ts`, `links.ts`, `revisions.ts`, and export `revisions` from `index.ts`.
- [ ] **Step 4: Run** `bun run --cwd apps/api test` and `bun run --cwd apps/api typecheck`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(db): add note_revisions, pinned notes, and project-scoped links`

---

### Task 5: Generate initial migration + add same-project active link trigger + migration guard test

**Files:**

- Create (generated): `apps/api/drizzle/<timestamp>_<name>/migration.sql` & `snapshot.json`
- Create (custom migration or appended trigger migration via `drizzle-kit generate --custom`): trigger `enforce_task_note_link_same_project` ensuring `NEW.project_id = task.project_id = note.project_id` whenever `NEW.deleted_at IS NULL`.
- Create: `apps/api/tests/db/migration.test.ts`

**Interfaces:**

- Consumes: complete `apps/api/src/db/schema/index.ts`.
- Produces: reviewed, immutable initial migration + custom trigger migration; guard test verifying all quoted SQL identifiers are `snake_case` and partial unique indexes exist.

- [ ] **Step 1: Generate initial Drizzle migration**
      Run: `mise run db:generate` (with `.env.local` loaded).
      Expected: creates `apps/api/drizzle/<timestamp>_*/migration.sql`.
- [ ] **Step 2: Generate custom migration for the same-project active link trigger**
      Run: `bun run --cwd apps/api drizzle-kit generate --custom --name=task_note_link_same_project_trigger`
      Write the `CREATE FUNCTION enforce_task_note_link_same_project() RETURNS trigger ...` and `CREATE TRIGGER` (`BEFORE INSERT OR UPDATE ON task_note_links FOR EACH ROW WHEN (NEW.deleted_at IS NULL)`): verifies both `tasks.project_id` and `notes.project_id` equal `NEW.project_id`, otherwise `RAISE EXCEPTION`.
- [ ] **Step 3: Hand-review generated SQL**
      Confirm: `snake_case` everywhere, enums created before tables, `ON UPDATE CASCADE` on `tasks_parent_same_project_fkey`, all `CHECK` constraints and partial `WHERE deleted_at IS NULL` predicates intact, zero `DROP`.
- [ ] **Step 4: Write `apps/api/tests/db/migration.test.ts`**
      Assert every `apps/api/drizzle/*/migration.sql` contains only `snake_case` double-quoted identifiers, creates `projects_one_inbox_per_user`, `project_members_active_unique`, `task_note_links_active_unique`, `note_revisions_note_rev_unique`, and `enforce_task_note_link_same_project`.
- [ ] **Step 5: Run** `bun run --cwd apps/api test`. Expected: PASS.
- [ ] **Step 6: Commit** `feat(db): generate initial Schema v1 migration and same-project link trigger`

---

### Task 6: Apply migration to Neon `dev` branch, run live DB invariant proofs, and gates

**Files:**

- Modify: `packages/api-spec/openapi.json` (regenerated via `mise run api:spec` because `ProjectSchema` added `pinned_at`)
- Modify: `TASK.md`, `PRODUCT.md` (record Q1–Q8 decisions in Decision Log)

**Interfaces:**

- Consumes: Neon `dev` branch (`API_DATABASE_URL_UNPOOLED`) and migrations from Task 5.

- [ ] **Step 1: Apply migrations to Neon `dev`**
      Run: `mise run db:migrate`
      Expected: exits 0 cleanly against Neon `dev` (never `production`).
- [ ] **Step 2: Run live PostgreSQL 18.7 invariant verification against Neon `dev`** (wrapped in `BEGIN ... ROLLBACK` so zero test data remains):
  - Insert 2 active General projects for same user → FAILS (`projects_one_inbox_per_user`).
  - Soft-delete first General project, insert new General project → SUCCEEDS.
  - Insert task with `parent_id = id` → FAILS (`tasks_no_self_parent`).
  - Insert task (Project A) + note (Project B) + active link → FAILS (`enforce_task_note_link_same_project`).
  - Insert task (Project A) + subtask (Project A) + note (Project A) + active link → SUCCEEDS; then soft-delete link + move task to Project B → SUCCEEDS (subtask cascades to Project B, soft-deleted link does NOT block the move!).
  - Re-link task & note in Project B after unlink → SUCCEEDS.
- [ ] **Step 3: Regenerate OpenAPI spec and run all quality gates**
      Run: `mise run api:spec`, `mise run lint`, `mise run typecheck`, `mise run api:test`, `mise run api:build:worker`, `mise run web:build`, `mise run desktop:build`.
      Expected: 100% green across all workspaces.
- [ ] **Step 4: Update `TASK.md` (tick Schema v1!) and `PRODUCT.md` (decision log Q1–Q8)**, then commit `docs: mark Schema v1 complete and log schema decisions`.
