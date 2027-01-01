# MCP OAuth 2.1 (Better Auth) for Claude Web and Gemini Connectors Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let Claude web (`claude.ai` custom connectors) and Gemini Connected Apps connect to `https://api.not.muzone.my.id/mcp` with a one-click OAuth 2.1 + PKCE flow, while `not_...` API keys keep working unchanged for Antigravity and CLI clients.

**Architecture:** Better Auth already hosted in `apps/api` becomes the OAuth 2.1 authorization server via `@better-auth/oauth-provider` plus `@better-auth/mcp` (RFC 8414 and RFC 9728 discovery, resource-bound JWT access tokens signed by the `jwt` plugin, Dynamic Client Registration). `/mcp` accepts two credential types: `Bearer not_...` (existing API key path) and a verified OAuth access token, which is mapped to an `agent` `ActorContext` whose permissions come from the granted scopes (`not:read`, `not:write`). Login and consent screens are small server-rendered HTML pages served by the API itself (the web app has no routes yet), protected by a nonce-based CSP.

**Tech Stack:** Better Auth 1.7.32 (`better-auth/plugins` `jwt`, `@better-auth/oauth-provider`, `@better-auth/mcp`), Drizzle ORM 1.0 RC + PostgreSQL (Neon), ElysiaJS 2 RC, `@modelcontextprotocol/server` 2.x, Bun (`bun test`), Cloudflare Workers.

**Spec:** User request to support OAuth on the MCP endpoint so Claude web and Gemini can connect (research basis: Better Auth MCP plugin docs, `docs/claude/*`, and the Gemini "Connect to an MCP server" dialog which asks for optional OAuth Client ID and secret). Governed by `AGENTS.md` (Rules 1-3, 6-11, 12-17, 25, 27-34, 40).

## Global Constraints

- **New dependencies need user confirmation before install (user rule):** `@better-auth/oauth-provider@1.7.32` and `@better-auth/mcp@1.7.32`, both pinned to the same version as the installed `better-auth` (`^1.7.32`). Install with `bun add --cwd apps/api`, never by hand-editing `package.json`.
- **One app, two runtimes (AGENTS.md Rule 11):** no Node-only APIs. The `@better-auth/cimd/node` fetcher is Node-specific and an SSRF risk on Workers, so CIMD is out of scope; Dynamic Client Registration covers both target clients.
- **API key path must not regress:** `Bearer not_...` keeps the exact current behavior, including rate limiting and project scoping. A bearer value that is not an API key and not a valid OAuth token answers `401`, never falls through to a session lookup.
- **OAuth actors are agents, never humans:** OAuth-authenticated `/mcp` calls produce `kind: 'agent'` with `apiKeyId: null`, `label` set to the registered client name, `allowedProjectIds: null`. Human-only routes (`requireHuman`) stay unreachable with OAuth tokens.
- **Scopes (verbatim):** `not:read` maps to `projects/tasks/notes: ['read']`; `not:write` maps to `projects/tasks/notes: ['read', 'write']`. A token with neither scope is rejected with `403`.
- **Resource binding:** access tokens must carry `aud` equal to `https://api.not.muzone.my.id/mcp`; tokens without that audience, and the `jwt` plugin's session JWTs, are rejected (`disabledPaths: ['/token']`, `jwt({ disableSettingJwtHeader: true })`).
- **No secrets or tokens in logs; no stack traces in responses (AGENTS.md Rule 15).**
- **Zero code comments, zero AI attribution, zero emojis; copy is en-US, short, and human (AGENTS.md Rule 25).**

## Review Focus

1. **Wrong-audience or session JWT accepted on `/mcp`:** a JWT signed by our `jwks` but issued for another audience, or a session JWT, must return `401` with a `WWW-Authenticate` challenge. (Pinned in Task 3)
2. **API key regression:** valid `not_` key, expired key, rate-limited key, and malformed `Bearer not_` all keep today's status codes; a non-`not_` bearer never triggers API key verification. (Pinned in Task 3)
3. **Read-only OAuth grant can write:** a token with only `not:read` calling a write tool, or any OAuth token calling a `requireHuman` route, must be `403`. (Pinned in Task 2)
4. **Hostile `redirect_uri` or client name at registration:** non-HTTPS non-loopback redirect URIs, `javascript:` or `data:` schemes, and HTML or script in `client_name` must be rejected or escaped everywhere they render. (Pinned in Task 5 and Task 4)
5. **Consent page abuse:** framing (clickjacking), CSRF on consent accept, stale or forged `oauth_query`, and consent without a human session must fail closed. (Pinned in Task 4)

## File Structure

- **Modify:** `apps/api/package.json` (via `bun add`) — `@better-auth/oauth-provider`, `@better-auth/mcp`.
- **Create:** `apps/api/src/db/schema/oauth.ts` — Drizzle tables for `jwks`, `oauth_clients`, `oauth_refresh_tokens`, `oauth_access_tokens`, `oauth_consents` (plus any resource tables the installed plugin version requires); re-export from `schema/index.ts`; migration in `apps/api/drizzle/`.
- **Modify:** `apps/api/src/utils/auth.ts` — register `jwt`, `oauthProvider`, `mcp`, `disabledPaths`, rate-limit rules for registration and token endpoints, scope list.
- **Create:** `apps/api/src/utils/oauth-scopes.ts` — `OAUTH_SCOPES`, `permissionsFromScopes(scopes)`.
- **Modify:** `apps/api/src/middleware/auth.ts` — `resolveOAuthActor`, extended `resolveActor` dependencies (`verifyOAuthAccessToken`).
- **Create:** `apps/api/src/modules/oauth/{index,pages,csp}.ts` — discovery routes at the API root, `GET /oauth/sign-in`, `GET /oauth/consent`.
- **Modify:** `apps/api/src/app.ts` — mount `oauthModule`, return a `WWW-Authenticate` challenge from `/mcp`.
- **Modify:** `docs/guides/mcp-agents.md`, `plugins/not-claude/README.md`, `plugins/not-antigravity/README.md` — connector setup for Claude web and Gemini.
- **Tests:** `apps/api/tests/db/schema.test.ts`, `apps/api/tests/utils/oauth-scopes.test.ts`, `apps/api/tests/middleware/oauth-actor.test.ts`, `apps/api/tests/mcp/server.test.ts`, `apps/api/tests/modules/oauth.test.ts`.

---

### Task 1: Install Plugins, Add OAuth Schema, Migration, and Auth Configuration

**Files:**

- Modify: `apps/api/package.json`, `bun.lock`
- Create: `apps/api/src/db/schema/oauth.ts`
- Modify: `apps/api/src/db/schema/index.ts`, `apps/api/src/utils/auth.ts`
- Create: `apps/api/drizzle/<generated>/migration.sql`
- Test: `apps/api/tests/db/schema.test.ts`, `apps/api/tests/db/migration.test.ts`, `apps/api/tests/utils/auth.test.ts`

**Interfaces:**

- Produces:
  - Tables `jwks`, `oauthClients`, `oauthRefreshTokens`, `oauthAccessTokens`, `oauthConsents` exported from `src/db/schema`, snake_case columns, with the table and column set exactly as emitted by `bunx @better-auth/cli@latest generate` against the final plugin list (inspect output, then hand-port to Drizzle in the style of `schema/auth.ts`).
  - `createAuth(db, config, trustedOrigins)` now includes `jwt({ disableSettingJwtHeader: true })`, `oauthProvider` + `mcp({ loginPage: '/oauth/sign-in', consentPage: '/oauth/consent', resource: '<baseUrl>/mcp' })`, `disabledPaths: ['/token']`, `scopes: ['openid', 'profile', 'offline_access', 'not:read', 'not:write']`, dynamic client registration enabled for unauthenticated public clients.
  - `authSchema` in `utils/auth.ts` includes the new tables so the Drizzle adapter (`usePlural: true`) resolves them.

- [x] **Step 1: Confirm dependencies with the user, then install**

Run: `bun add --cwd apps/api @better-auth/oauth-provider@1.7.32 @better-auth/mcp@1.7.32`
Expected: lockfile updated; no other dependency version changes. (Installed cleanly.)

- [ ] **Step 2: Write failing schema and migration tests**

In `schema.test.ts` assert every new table uses snake_case columns, that `oauth_clients.client_id` is unique, that `oauth_access_tokens` and `oauth_refresh_tokens` reference `oauth_clients.client_id`, and that foreign keys to `users` and `sessions` exist. In `migration.test.ts` keep the existing snake_case identifier check green for the new migration. In `auth.test.ts` assert `createAuth(...)` exposes `api.getOAuthServerConfig` and that `POST /api/auth/token` is disabled.

- [ ] **Step 3: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/db tests/utils/auth.test.ts`
Expected: FAIL because the tables and plugins do not exist yet.

- [ ] **Step 4: Generate the reference schema, port it to Drizzle, wire the plugins, and generate the migration**

Run the Better Auth generator to a scratch file only to read the exact columns, write `schema/oauth.ts`, extend `authSchema`, update `createAuth`, then `mise run db:generate -- --name mcp_oauth`. Review the SQL by hand; never apply it from this task.

- [ ] **Step 5: Run tests, typecheck, and Worker build**

Run: `mise run api:typecheck; mise run api:test; mise run api:build:worker`
Expected: PASS. If the Worker bundle fails on a Node-only import from the new packages, record a Ruling and stop: the approach is invalid for Workers.

- [ ] **Step 6: Commit**

```bash
git checkout -b feat/mcp-oauth
git add apps/api/package.json bun.lock apps/api/src/db/schema apps/api/src/utils/auth.ts apps/api/drizzle apps/api/tests
git commit -m "feat(api): add Better Auth OAuth provider schema and plugin configuration"
```

---

### Task 2: Map OAuth Scopes to Agent Permissions and Resolve the Actor

**Files:**

- Create: `apps/api/src/utils/oauth-scopes.ts`
- Modify: `apps/api/src/middleware/auth.ts`
- Test: `apps/api/tests/utils/oauth-scopes.test.ts`, `apps/api/tests/middleware/oauth-actor.test.ts`

**Interfaces:**

- Produces:
  - `OAUTH_SCOPES = { read: 'not:read', write: 'not:write' } as const`
  - `permissionsFromScopes(scopes: string[]): ActorPermissions` (`not:write` implies read; unknown scopes ignored; empty result means no access)
  - `ResolveActorDependencies.verifyOAuthAccessToken?: (token: string) => Promise<{ userId: string; clientId: string; clientName: string | null; scopes: string[] } | null>`
  - `resolveActor` returns `{ kind: 'agent', apiKeyId: null, label: clientName, permissions, allowedProjectIds: null }` for a verified OAuth token, `null` when the token is invalid, and throws `ForbiddenError` when the verified scopes grant nothing.

- [ ] **Step 1: Write failing tests**

`oauth-scopes.test.ts`: `['not:read']` yields read-only on all three resources; `['not:write']` yields read and write; `['openid']` yields `{}`. `oauth-actor.test.ts`: (a) verified read-only token resolves an `agent` actor that `assertActorPermissions` rejects for `tasksWrite` (Review Focus #3); (b) an actor from an OAuth token fails `assertHumanActor`; (c) `Bearer not_x` never calls `verifyOAuthAccessToken`; (d) a non-`not_` bearer calls `verifyOAuthAccessToken` and never `getSession`; (e) invalid token returns `null`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/utils/oauth-scopes.test.ts tests/middleware/oauth-actor.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement `oauth-scopes.ts` and extend `resolveActor`**

Default `verifyOAuthAccessToken` verifies the JWT against the auth instance JWKS with the expected `aud` (the `/mcp` resource) and issuer, using the verification helper exported by `@better-auth/mcp` (read its installed `.d.ts` first and use the exported verifier, not hand-rolled JWT parsing), then looks up the client name in `oauth_clients`.

- [ ] **Step 4: Run tests to verify pass**

Run: `bun test --cwd apps/api tests/utils/oauth-scopes.test.ts tests/middleware/oauth-actor.test.ts tests/utils/auth.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/oauth-scopes.ts apps/api/src/middleware/auth.ts apps/api/tests
git commit -m "feat(api): resolve OAuth access tokens into scoped agent actors"
```

---

### Task 3: Dual Authentication on `/mcp` and Discovery Endpoints

**Files:**

- Create: `apps/api/src/modules/oauth/index.ts`
- Modify: `apps/api/src/app.ts`
- Test: `apps/api/tests/mcp/server.test.ts`, `apps/api/tests/modules/oauth.test.ts`

**Interfaces:**

- Consumes: `resolveActor` from Task 2.
- Produces:
  - `oauthModule(acquireDb, options)` serving `GET /.well-known/oauth-authorization-server`, `GET /.well-known/oauth-protected-resource` and its path-inserted form `GET /.well-known/oauth-protected-resource/mcp`, delegating to the Better Auth server APIs, with `SECURITY_HEADERS` and permissive `GET` CORS (`*` origin, no credentials) because MCP clients fetch them cross-origin.
  - `/mcp` unauthenticated or invalid-token responses include `WWW-Authenticate: Bearer resource_metadata="<baseUrl>/.well-known/oauth-protected-resource/mcp"` (plus `error="invalid_token"` when a token was presented).
  - CORS `allowedHeaders` keep `Authorization`, `MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name` and expose `WWW-Authenticate`.

- [ ] **Step 1: Write failing tests**

`server.test.ts`: (a) unauthenticated `POST /mcp` returns `401` with the `resource_metadata` challenge; (b) a token with wrong `aud` returns `401` `invalid_token` (Review Focus #1); (c) a session JWT returns `401` (Review Focus #1); (d) valid `not_` key behavior is byte-for-byte unchanged (status codes for valid, expired, rate-limited, malformed) (Review Focus #2); (e) a valid read-only OAuth token lists tools but gets a tool error on `create_task`. `oauth.test.ts`: discovery documents are JSON, contain `issuer`, `authorization_endpoint`, `token_endpoint`, `registration_endpoint`, `code_challenge_methods_supported` containing `S256`, and the protected resource metadata lists `authorization_servers` and `https://api.not.muzone.my.id/mcp` as `resource`.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/mcp/server.test.ts tests/modules/oauth.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement the module and the challenge header, keep `legacy: 'stateless'` for the `not_` path**

Only the OAuth path needs protocol-version awareness from `@better-auth/mcp`; do not change `createMcpHandler` options used by existing clients.

- [ ] **Step 4: Run full API checks**

Run: `mise run api:typecheck; mise run api:test; mise run api:build:worker; mise run api:spec`
Expected: PASS; commit the regenerated `packages/api-spec/openapi.json` only if it changed (discovery routes should be excluded from OpenAPI like `/mcp`).

- [ ] **Step 5: Commit**

```bash
git add apps/api/src apps/api/tests packages/api-spec
git commit -m "feat(api): accept OAuth access tokens on /mcp and publish discovery metadata"
```

---

### Task 4: Login and Consent Pages Served by the API

**Files:**

- Create: `apps/api/src/modules/oauth/pages.ts`, `apps/api/src/modules/oauth/csp.ts`
- Modify: `apps/api/src/modules/oauth/index.ts`
- Test: `apps/api/tests/modules/oauth.test.ts`

**Interfaces:**

- Produces:
  - `GET /oauth/sign-in`: renders a page with one "Continue with Google" button that calls Better Auth social sign-in with the incoming signed `oauth_query` forwarded, so the authorization flow resumes after login.
  - `GET /oauth/consent`: requires a human session (redirect to `/oauth/sign-in` otherwise); shows client name, the redirect URI host, and the requested scopes in plain language ("Read your projects, tasks, and notes", "Create and edit projects, tasks, and notes"); two buttons, Allow and Deny, that `POST /api/auth/oauth2/consent` with `{ accept, oauth_query }` and navigate to the returned `url`.
  - `buildOauthCsp(nonce: string): string` returning `default-src 'none'; script-src 'nonce-<nonce>'; style-src 'nonce-<nonce>'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'`.
  - `escapeHtml(value: string): string` used for every dynamic value.

- [ ] **Step 1: Write failing tests**

(a) Consent without a session redirects to sign-in and never renders client data (Review Focus #5). (b) Consent response carries the CSP header with a fresh nonce per request and `x-frame-options: DENY`. (c) A client named `<img src=x onerror=alert(1)>` renders escaped text, and the raw string never appears in the body (Review Focus #4). (d) Pages contain no inline event handlers and only nonce-bearing script and style tags. (e) Deny posts `accept: false`. (f) A missing or tampered `oauth_query` renders a generic error page, not a stack trace.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/modules/oauth.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement pages and CSP**

Copy is en-US and short. Use the existing Not brand colors as literal CSS variables local to the page (this is the only place outside design tokens allowed because it is server-rendered HTML, not app UI); keep the page under one screen on a phone.

- [ ] **Step 4: Run tests and Worker build**

Run: `bun test --cwd apps/api tests/modules/oauth.test.ts; mise run api:build:worker`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/modules/oauth apps/api/tests/modules/oauth.test.ts
git commit -m "feat(api): add server-rendered OAuth sign-in and consent pages with nonce CSP"
```

---

### Task 5: Harden Dynamic Client Registration and Token Endpoints

**Files:**

- Modify: `apps/api/src/utils/auth.ts`
- Test: `apps/api/tests/utils/auth.test.ts`

**Interfaces:**

- Produces:
  - `isAllowedRedirectUri(uri: string): boolean` (exported from `utils/auth.ts`): accepts `https:` URLs with no fragment and no userinfo, and `http:` only for `localhost`, `127.0.0.1`, or `[::1]`; rejects everything else (including `javascript:`, `data:`, custom schemes).
  - A `before` hook on `/oauth2/register` that rejects any `redirect_uris` entry failing `isAllowedRedirectUri`, caps `client_name` at 120 characters, and rejects non-public client types (`token_endpoint_auth_method` other than `none`).
  - `rateLimit.customRules` for `/oauth2/register` (5 per minute), `/oauth2/token` (30 per minute), and `/oauth2/authorize` (30 per minute).

- [ ] **Step 1: Write failing tests**

`isAllowedRedirectUri` table test covering `https://claude.ai/api/mcp/auth_callback` (allowed), `http://localhost:8123/cb` (allowed), `http://evil.example/cb` (rejected), `javascript:alert(1)` (rejected), `https://user:pass@host/cb` (rejected), `https://host/cb#frag` (rejected). Hook test: `POST /api/auth/oauth2/register` with a bad URI returns `400` without touching the database (Review Focus #4); a valid public client registers and its stored `client_name` is trimmed.

- [ ] **Step 2: Run tests to verify failure**

Run: `bun test --cwd apps/api tests/utils/auth.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement the hook and rate-limit rules, reusing the existing `hooks.before` structure**

- [ ] **Step 4: Run tests**

Run: `bun test --cwd apps/api tests/utils/auth.test.ts; mise run api:test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add apps/api/src/utils/auth.ts apps/api/tests/utils/auth.test.ts
git commit -m "fix(api): validate dynamic client registration and rate limit OAuth endpoints"
```

---

### Task 6: In-App OAuth Connections Management (API and Mobile Settings)

**Files:**

- Modify: `apps/api/src/modules/oauth/index.ts`
- Create: `apps/api/src/modules/oauth/model.ts`, `apps/api/src/modules/oauth/service.ts`
- Modify: `packages/api-spec/openapi.json`, `packages/api-client-dart/` (generated via `mise run gen`)
- Create: `apps/mobile/lib/features/settings/data/oauth_connections_repository.dart`, `apps/mobile/lib/features/settings/providers/oauth_connections_provider.dart`
- Modify: `apps/mobile/lib/features/settings/ui/settings_screen.dart`
- Test: `apps/api/tests/modules/oauth-connections.test.ts`, `apps/mobile/test/features/settings/oauth_connections_test.dart`

**Interfaces:**

- Produces:
  - `GET /oauth/connections` (human-only via `requireHuman: true`): returns `{ data: OAuthConnection[] }` where each item has `client_id`, `client_name`, `redirect_host`, `scopes`, and `created_at` (ISO 8601 UTC), scoped strictly to `actor.userId`.
  - `DELETE /oauth/connections/:clientId` (human-only via `requireHuman: true`): atomically deletes the user's `oauth_consents`, `oauth_refresh_tokens`, and `oauth_access_tokens` rows inside a DB transaction for `(actor.userId, clientId)`. Returns `200 { revoked: true }` or `404` if no rows exist across those three tables for that user.
  - Mobile `OAuthConnectionsRepository` using the generated `ApiClient`, `oauthConnectionsProvider` (`@riverpod`), and a "Connected apps" section in `SettingsScreen` showing each connected client's name, scope badge, and a destructive Revoke button gated by a confirmation dialog.

- [ ] **Step 1: Write failing API tests**

In `oauth-connections.test.ts` assert: (a) `GET /oauth/connections` requires a human session (`401` unauthenticated, `403` for API key or OAuth token); (b) returns only the current user's connections with snake_case fields; (c) `DELETE /oauth/connections/:clientId` removes consent and tokens for that user/client and returns `404` for another user's `clientId` (no IDOR).

- [ ] **Step 2: Run API tests to verify failure**

Run: `bun test --cwd apps/api tests/modules/oauth-connections.test.ts`
Expected: FAIL.

- [ ] **Step 3: Implement API model, service, and routes**

Keep business logic in `service.ts` with explicit snake_case row mappers (AGENTS.md Rule 5). Declare Zod 4 request/response schemas in `model.ts` so OpenAPI stays complete.

- [ ] **Step 4: Regenerate OpenAPI spec and Dart API client**

Run: `mise run gen`
Expected: `packages/api-spec/openapi.json` and `packages/api-client-dart/` include the new endpoints.

- [ ] **Step 5: Implement mobile repository, provider, and Settings UI**

Follow `ApiClient -> repository -> provider -> widget` (AGENTS.md Rule 19). Handle loading, error, empty, and data states on `AsyncValue`. Style Revoke with the destructive variant and require a confirmation dialog before revoking.

- [ ] **Step 6: Run API and mobile checks**

Run: `mise run api:test; mise run api:typecheck; mise run mobile:gen; mise run mobile:analyze; mise run mobile:test`
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add apps/api/src/modules/oauth apps/api/tests/modules/oauth-connections.test.ts packages/api-spec packages/api-client-dart apps/mobile/lib/features/settings apps/mobile/test/features/settings
git commit -m "feat: add in-app OAuth connections list and revoke API and mobile UI"
```

---

### Task 7: Documentation, Plugin READMEs, and Final Verification

**Files:**

- Modify: `docs/guides/mcp-agents.md`, `plugins/not-claude/README.md`, `plugins/not-antigravity/README.md`

- [ ] **Step 1: Document connector setup**

`mcp-agents.md` gains a "Connect from Claude web and Gemini" section: server URL `https://api.not.muzone.my.id/mcp`, leave Client ID and Client secret empty (Dynamic Client Registration), sign in with Google, review scopes, Allow. State clearly that API keys remain the method for Antigravity and CLI clients, and that OAuth connections are read/write per granted scope and can be revoked from Settings > Connected apps. Plugin READMEs point to that section.

- [ ] **Step 2: Run every gate**

Run: `bunx biome check --write apps/api docs plugins; mise run lint; mise run api:typecheck; mise run api:test; mise run api:build:worker; mise run api:spec; git diff --exit-code packages/api-spec`
Expected: all pass, spec unchanged.

- [ ] **Step 3: Pre-deploy checklist (report, do not run without approval)**

1. Apply the `mcp_oauth` migration to Neon via the `db-migrate` workflow.
2. `wrangler deploy` for `not-api`.
3. Smoke test from the user's side: add `https://api.not.muzone.my.id/mcp` in Claude web and Gemini, complete consent, call `list_projects`, and verify the connection appears under Settings > Connected apps and can be revoked.

- [ ] **Step 4: Commit**

```bash
git add docs plugins
git commit -m "docs: document OAuth connector setup for Claude web and Gemini"
```
