# Web Phase 1: Foundation and App Shell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the foundational TanStack Start web application for Not with a public SSR landing page, Better Auth Google sign-in, typed Eden API access, SSR security headers, resilient route states, and a protected `/app` workspace shell with a responsive `@not/ui` sidebar listing live projects.

**Architecture:** `apps/web` uses a hybrid TanStack Start model on Cloudflare Workers: public routes (`/` and `/login`) and the document root/layout shell render via SSR with global security-header middleware (`src/start.ts`), while authenticated workspace routes under `/app/*` fetch data client-side directly from `apps/api` (`credentials: 'include'`) through a thin `@elysia/eden` wrapper (`treaty<App>`) and TanStack Query with centralized query keys. Type safety across the monorepo comes from a type-only export `@not/api/app-type`, keeping runtime bundles free of API server code.

**Tech Stack:** TanStack Start (`1.170.3`), TanStack Router (`1.172.1`), TanStack Query v5, React 19, Tailwind v4, `@not/ui` (shadcn `base-luma` on `@base-ui/react`, `next-themes`, `sonner`), `@elysia/eden` (`2.0.0-rc.2`), `better-auth` (`1.7.32`), Zod 4, Biome, `@shadcn/lint`, `bun test`.

**Spec:** [AGENTS.md](../../AGENTS.md), [DESIGN.md](../../DESIGN.md), [PRODUCT.md](../../PRODUCT.md)

## Global Constraints

- **API is the only door to data (`AGENTS.md` rule 1):** `apps/web` never accesses the database; all data goes through `apps/api`.
- **Base UI `render` prop only (`AGENTS.md` rule 35):** Never pass `asChild`; always use `render={<Link to="..." />}` on `@not/ui` / `@base-ui/react` primitives.
- **`@shadcn/lint` strictness (`AGENTS.md` rule 36):** Never restyle `@not/ui` primitives beyond layout classes (`shadcn/no-restyle`); zero raw colors, zero arbitrary Tailwind values, zero inline styles, zero unknown classes, zero dynamic class strings.
- **Route resilience (`AGENTS.md` rule 37):** Every route defines `pendingComponent` (skeleton) and `errorComponent` (clear message plus retry action); never expose raw stack traces.
- **Centralized query keys (`AGENTS.md` rule 39):** All TanStack Query keys live in `apps/web/src/lib/query-keys.ts`.
- **Standard HTTP security headers (`AGENTS.md` rule 40):** Set `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, and `Referrer-Policy: strict-origin-when-cross-origin` on SSR responses; do not set COOP/COEP `same-origin` headers.
- **Copy hygiene (`AGENTS.md` rule 25, 24):** All user-facing strings are en-US in `apps/web/src/lib/strings.ts`. No ampersands, no em dashes, no emojis as interface icons (emojis allowed only as user-chosen project icons).
- **Code style:** TypeScript strict, no `any`, no code comments in source files, descriptive naming (no single-letter identifiers).

## Review Focus

1. **Malformed or missing `PUBLIC_WEB_API_URL`:** Missing value, non-`http(s)` scheme (`javascript:`), or trailing slash must fail fast or normalize cleanly before initializing Eden or Better Auth. (Pinned in Task 1)
2. **Open redirect via `/login?redirect=`:** External URLs (`https://evil.com`), protocol-relative URLs (`//evil.com`), or `javascript:` values must be rejected and fall back to `/app`. (Pinned in Task 2)
3. **API error flattening and lost conflict metadata:** `401`, `404`, and `409` (`current_version`) responses from `apps/api` must surface as typed `ApiError` instances without leaking stack traces, and `credentials: 'include'` must always be sent. (Pinned in Task 2)
4. **Missing SSR security headers or accidental COOP/COEP:** Every SSR response must carry the three required security headers and must omit COOP/COEP `same-origin` so Google OAuth popups and cross-origin API calls keep working. (Pinned in Task 3)
5. **`@shadcn/lint` and Base UI polymorphism regressions:** Using `asChild`, arbitrary values, raw colors, or inline styles breaks runtime or CI lint; every route and component must pass `mise run lint` cleanly. (Pinned in Task 5)

---

### Task 1: Workspace Type Export, Vite Env Prefix, and Fail-Fast Env Validation

**Files:**

- Modify: `apps/api/package.json`
- Modify: `apps/web/package.json`
- Modify: `apps/web/vite.config.ts`
- Create: `apps/web/src/lib/env.ts`
- Test: `apps/web/tests/lib/env.test.ts`

**Interfaces:**

- Consumes: `export type App` from `apps/api/src/app.ts`
- Produces:
  - `@not/api/app-type` type-only workspace export
  - `WebEnvError` class in `apps/web/src/lib/env.ts`
  - `readWebEnv(source?: Record<string, string | undefined>): { apiUrl: string }` in `apps/web/src/lib/env.ts`
  - `getWebApiUrl(): string` in `apps/web/src/lib/env.ts`

- [ ] **Step 1: Write the failing test**

Create `apps/web/tests/lib/env.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { readWebEnv, WebEnvError } from '../../src/lib/env'

describe('readWebEnv', () => {
	it('returns normalized apiUrl without trailing slashes', () => {
		const env = readWebEnv({ PUBLIC_WEB_API_URL: 'https://api.not.muzone.my.id///' })
		expect(env.apiUrl).toBe('https://api.not.muzone.my.id')
	})

	it('accepts localhost http url for development', () => {
		const env = readWebEnv({ PUBLIC_WEB_API_URL: 'http://localhost:3001' })
		expect(env.apiUrl).toBe('http://localhost:3001')
	})

	it('throws WebEnvError when PUBLIC_WEB_API_URL is missing or blank', () => {
		expect(() => readWebEnv({})).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: '   ' })).toThrow(WebEnvError)
	})

	it('throws WebEnvError for non-http schemes or invalid urls', () => {
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'javascript:alert(1)' })).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'not-a-url' })).toThrow(WebEnvError)
	})
})
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/web/tests/lib/env.test.ts`
Expected: FAIL because `apps/web/src/lib/env.ts` does not exist yet.

- [ ] **Step 3: Configure workspace type export and Vite env prefix**

1. In `apps/api/package.json`, add `"exports": { "./app-type": { "types": "./src/app.ts" } }`.
2. In `apps/web/package.json`, add `"@not/api": "workspace:*"` under `devDependencies` and `"test": "bun test"` under `scripts`, then run `bun install` from the repo root so workspace symlinks update cleanly.
3. In `apps/web/vite.config.ts`, keep `envDir: '../..'` and add `envPrefix: ['VITE_', 'PUBLIC_WEB_']`.

- [ ] **Step 4: Implement `apps/web/src/lib/env.ts`**

Implement `WebEnvError`, `readWebEnv(source?: Record<string, string | undefined>): { apiUrl: string }`, and `getWebApiUrl(): string`:

- Parse `source.PUBLIC_WEB_API_URL` (defaulting `source` to `import.meta.env as Record<string, string | undefined>`).
- Trim, reject empty/missing, validate via `new URL(...)`, allow only `http:` or `https:`, and strip trailing slashes from the normalized URL string.

- [ ] **Step 5: Run test to verify it passes**

Run: `bun test apps/web/tests/lib/env.test.ts`
Expected: PASS (4 tests).

- [ ] **Step 6: Commit**

```powershell
git add apps/api/package.json apps/web/package.json apps/web/vite.config.ts apps/web/src/lib/env.ts apps/web/tests/lib/env.test.ts bun.lock
git commit -m "feat(web): wire api type export and fail-fast env config"
```

---

### Task 2: Strings, Centralized Query Keys, Eden API Client, and Better Auth Client

**Files:**

- Create: `apps/web/src/lib/strings.ts`
- Create: `apps/web/src/lib/query-keys.ts`
- Create: `apps/web/src/lib/api-client.ts`
- Create: `apps/web/src/lib/auth-client.ts`
- Test: `apps/web/tests/lib/query-keys.test.ts`
- Test: `apps/web/tests/lib/api-client.test.ts`
- Test: `apps/web/tests/lib/auth-client.test.ts`

**Interfaces:**

- Consumes: `getWebApiUrl()` from `apps/web/src/lib/env.ts`, `type App` from `@not/api/app-type`
- Produces:
  - `WEB_STRINGS` constant object in `apps/web/src/lib/strings.ts`
  - `queryKeys` factory in `apps/web/src/lib/query-keys.ts`
  - `ApiError`, `createApiClient(baseUrl: string)`, `getApiClient()`, `unwrapApiResponse<T>(result)`, `type WebProject` in `apps/web/src/lib/api-client.ts`
  - `authClient`, `sanitizeRedirectPath(raw: string | undefined): string`, `buildAuthCallbackUrl(origin: string, redirectTo?: string): string` in `apps/web/src/lib/auth-client.ts`

- [ ] **Step 1: Write the failing tests**

Create `apps/web/tests/lib/query-keys.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { queryKeys } from '../../src/lib/query-keys'

describe('queryKeys', () => {
	it('produces stable hierarchical keys for projects, tasks, and notes', () => {
		expect(queryKeys.projects.all).toEqual(['projects'])
		expect(queryKeys.projects.list({ includeArchived: false })).toEqual([
			'projects',
			'list',
			{ includeArchived: false },
		])
		expect(queryKeys.projects.detail('proj-1')).toEqual(['projects', 'detail', 'proj-1'])
		expect(queryKeys.tasks.byProject('proj-1')).toEqual(['tasks', 'project', 'proj-1'])
		expect(queryKeys.notes.byProject('proj-1')).toEqual(['notes', 'project', 'proj-1'])
	})
})
```

Create `apps/web/tests/lib/api-client.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { ApiError, createApiClient, unwrapApiResponse } from '../../src/lib/api-client'

describe('unwrapApiResponse', () => {
	it('returns data when response has no error', () => {
		const data = unwrapApiResponse({ data: { items: [] }, error: null })
		expect(data).toEqual({ items: [] })
	})

	it('throws ApiError with status, message, and currentVersion on 409 conflict', () => {
		try {
			unwrapApiResponse({
				data: null,
				error: { status: 409, value: { error: 'Version conflict', current_version: 5 } },
			})
			expect.unreachable('expected ApiError')
		} catch (error) {
			expect(error).toBeInstanceOf(ApiError)
			const apiError = error as ApiError
			expect(apiError.status).toBe(409)
			expect(apiError.message).toBe('Version conflict')
			expect(apiError.currentVersion).toBe(5)
		}
	})

	it('falls back to safe generic message when error payload has no string error field', () => {
		try {
			unwrapApiResponse({
				data: null,
				error: { status: 500, value: { stack: 'secret trace' } },
			})
			expect.unreachable('expected ApiError')
		} catch (error) {
			expect(error).toBeInstanceOf(ApiError)
			const apiError = error as ApiError
			expect(apiError.status).toBe(500)
			expect(apiError.message).toBe('Request failed')
		}
	})
})

describe('createApiClient', () => {
	it('configures treaty client with credentials include', async () => {
		let capturedCredentials: RequestCredentials | undefined
		const customFetch = (async (_input: RequestInfo | URL, init?: RequestInit) => {
			capturedCredentials = init?.credentials
			return new Response(JSON.stringify({ status: 'ok' }), {
				status: 200,
				headers: { 'content-type': 'application/json' },
			})
		}) as typeof fetch

		const client = createApiClient('http://localhost:3001', customFetch)
		await client.health.get()
		expect(capturedCredentials).toBe('include')
	})
})
```

Create `apps/web/tests/lib/auth-client.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { buildAuthCallbackUrl, sanitizeRedirectPath } from '../../src/lib/auth-client'

describe('sanitizeRedirectPath', () => {
	it('preserves safe relative application paths', () => {
		expect(sanitizeRedirectPath('/app/projects/abc-123')).toBe('/app/projects/abc-123')
		expect(sanitizeRedirectPath('/app/settings?tab=appearance')).toBe('/app/settings?tab=appearance')
	})

	it('rejects external, protocol-relative, and javascript redirects', () => {
		expect(sanitizeRedirectPath('https://evil.example/phish')).toBe('/app')
		expect(sanitizeRedirectPath('//evil.example/phish')).toBe('/app')
		expect(sanitizeRedirectPath('javascript:alert(1)')).toBe('/app')
		expect(sanitizeRedirectPath('/\\evil.example')).toBe('/app')
		expect(sanitizeRedirectPath(undefined)).toBe('/app')
		expect(sanitizeRedirectPath('')).toBe('/app')
	})
})

describe('buildAuthCallbackUrl', () => {
	it('combines origin with sanitized relative path', () => {
		expect(buildAuthCallbackUrl('https://not.muzone.my.id', '/app/projects/p1')).toBe(
			'https://not.muzone.my.id/app/projects/p1',
		)
		expect(buildAuthCallbackUrl('https://not.muzone.my.id', 'https://evil.example')).toBe(
			'https://not.muzone.my.id/app',
		)
	})
})
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `bun test apps/web/tests/lib/query-keys.test.ts apps/web/tests/lib/api-client.test.ts apps/web/tests/lib/auth-client.test.ts`
Expected: FAIL because the modules do not exist yet.

- [ ] **Step 3: Implement `strings.ts`, `query-keys.ts`, `api-client.ts`, and `auth-client.ts`**

1. `apps/web/src/lib/strings.ts`: Export `WEB_STRINGS` containing all en-US labels for app name, public landing page, login page, navigation, sidebar states, theme toggle, error states, retry button, overview, project placeholder, and settings placeholder. No ampersands, no em dashes, no emojis.
2. `apps/web/src/lib/query-keys.ts`: Export `queryKeys` with `auth`, `projects` (`all`, `list`, `detail`), `tasks` (`all`, `byProject`, `detail`), `notes` (`all`, `byProject`, `detail`), `search`, `trash`, `agentActivity`, and `agentKeys`.
3. `apps/web/src/lib/api-client.ts`:
   - `import { treaty } from '@elysia/eden'` and `import type { App } from '@not/api/app-type'`.
   - `ApiError` extending `Error` with `readonly status: number` and `readonly currentVersion?: number`.
   - `createApiClient(baseUrl: string, fetcher?: typeof fetch)` returning `treaty<App>(baseUrl, { fetch: { credentials: 'include' }, ...(fetcher ? { fetcher } : {}) })`.
   - `getApiClient()` memoized lazy singleton using `getWebApiUrl()`.
   - `unwrapApiResponse<T>(result: { data: T | null; error: { status: number; value: unknown } | null }): T` extracting safe `error` string and numeric `current_version` without exposing raw stack traces.
   - Export `WebProject` type derived from the Eden response item shape of `projects.get`.
4. `apps/web/src/lib/auth-client.ts`:
   - `sanitizeRedirectPath(raw: string | undefined, fallback = '/app'): string`: allow only strings starting with single `/` (not `//`, not containing `\`, and parsed against a dummy origin stays on that origin); otherwise return `fallback`.
   - `buildAuthCallbackUrl(origin: string, redirectTo?: string): string`: returns `new URL(sanitizeRedirectPath(redirectTo, '/app'), origin).toString()`.
   - `getAuthClient()`: lazy memoized `createAuthClient({ baseURL: getWebApiUrl(), fetchOptions: { credentials: 'include' } })` from `better-auth/react` (lazy so importing pure helpers in unit tests without `PUBLIC_WEB_API_URL` does not throw at module load time).

- [ ] **Step 4: Run tests and verify typecheck**

Run: `bun test apps/web/tests/lib/`
Expected: PASS (all tests in `apps/web/tests/lib/`).
Run: `mise run web:typecheck`
Expected: PASS (confirms `@not/api/app-type` resolves cleanly with Eden).

- [ ] **Step 5: Commit**

```powershell
git add apps/web/src/lib/ apps/web/tests/lib/
git commit -m "feat(web): add strings, query keys, Eden API client, and auth client"
```

---

### Task 3: SSR Security Headers Middleware, Route Resilience Components, and Root Shell

**Files:**

- Create: `apps/web/src/lib/security-headers.ts`
- Create: `apps/web/src/start.ts`
- Create: `apps/web/src/components/route-states.tsx`
- Modify: `apps/web/src/router.tsx`
- Modify: `apps/web/src/routes/__root.tsx`
- Test: `apps/web/tests/lib/security-headers.test.ts`

**Interfaces:**

- Consumes: `WEB_STRINGS` from `apps/web/src/lib/strings.ts`, `@not/ui/components/{button,card,empty,skeleton,sonner,tooltip}`, `ThemeProvider` from `next-themes`
- Produces:
  - `WEB_SECURITY_HEADERS` and `applyWebSecurityHeaders(headers: Headers): void` in `apps/web/src/lib/security-headers.ts`
  - `startInstance` in `apps/web/src/start.ts`
  - `RoutePendingSkeleton`, `RouteErrorView`, `RouteNotFoundView` in `apps/web/src/components/route-states.tsx`
  - Configured `QueryClientProvider`, `ThemeProvider`, `TooltipProvider`, and `Toaster` in `apps/web/src/routes/__root.tsx`

- [ ] **Step 1: Write the failing test**

Create `apps/web/tests/lib/security-headers.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { applyWebSecurityHeaders, WEB_SECURITY_HEADERS } from '../../src/lib/security-headers'

describe('applyWebSecurityHeaders', () => {
	it('sets required security headers and preserves existing headers', () => {
		const headers = new Headers({ 'content-type': 'text/html; charset=utf-8' })
		applyWebSecurityHeaders(headers)

		expect(headers.get('x-frame-options')).toBe('DENY')
		expect(headers.get('x-content-type-options')).toBe('nosniff')
		expect(headers.get('referrer-policy')).toBe('strict-origin-when-cross-origin')
		expect(headers.get('content-type')).toBe('text/html; charset=utf-8')
	})

	it('does not set COOP or COEP headers that break Google OAuth', () => {
		const headers = new Headers()
		applyWebSecurityHeaders(headers)

		expect(headers.get('cross-origin-opener-policy')).toBeNull()
		expect(headers.get('cross-origin-embedder-policy')).toBeNull()
		expect(Object.keys(WEB_SECURITY_HEADERS)).toEqual([
			'x-frame-options',
			'x-content-type-options',
			'referrer-policy',
		])
	})
})
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/web/tests/lib/security-headers.test.ts`
Expected: FAIL because `apps/web/src/lib/security-headers.ts` does not exist yet.

- [ ] **Step 3: Implement security headers middleware, route states, and root shell**

1. Create `apps/web/src/lib/security-headers.ts` exporting `WEB_SECURITY_HEADERS` and `applyWebSecurityHeaders(headers: Headers): void`.
2. Create `apps/web/src/start.ts` using `createStart` and `createMiddleware` from `@tanstack/react-start` to run `applyWebSecurityHeaders(result.response.headers)` on every request.
3. Create `apps/web/src/components/route-states.tsx`:
   - `RoutePendingSkeleton`: uses `@not/ui/components/skeleton` in a calm layout.
   - `RouteErrorView`: accepts `{ error: unknown; reset?: () => void }`, renders a clean `@not/ui/components/card` with safe error text (never `error.stack`) and a Retry `Button`.
   - `RouteNotFoundView`: renders `@not/ui/components/empty` with a link `Button` using `render={<Link to="/" />}` (Base UI `render` prop, never `asChild`).
4. Update `apps/web/src/router.tsx`:
   - Create a `QueryClient` helper (`createWebQueryClient()` with sensible defaults: `staleTime: 30_000`, `retry: 1`, `refetchOnWindowFocus: false`) and pass `defaultPendingComponent: RoutePendingSkeleton`, `defaultErrorComponent: RouteErrorView`, `defaultNotFoundComponent: RouteNotFoundView`.
5. Update `apps/web/src/routes/__root.tsx`:
   - Title `Not`, Not monogram SVG favicon, `suppressHydrationWarning` on `<html>`.
   - Wrap `{children}` with `QueryClientProvider`, `ThemeProvider` (`attribute="class"`, `defaultTheme="system"`, `enableSystem`, `disableTransitionOnChange`), `TooltipProvider`, and `Toaster`.
   - Define `pendingComponent`, `errorComponent`, and `notFoundComponent`.

- [ ] **Step 4: Run tests and verify typecheck**

Run: `bun test apps/web/tests/lib/security-headers.test.ts`
Expected: PASS (2 tests).
Run: `mise run web:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/web/src/lib/security-headers.ts apps/web/src/start.ts apps/web/src/components/route-states.tsx apps/web/src/router.tsx apps/web/src/routes/__root.tsx apps/web/tests/lib/security-headers.test.ts
git commit -m "feat(web): add SSR security headers, route states, and root shell"
```

---

### Task 4: Login Route, Projects Query Options, Sidebar, and Protected App Layout

**Files:**

- Create: `apps/web/src/features/projects/queries.ts`
- Create: `apps/web/src/components/app-sidebar.tsx`
- Create: `apps/web/src/routes/login.tsx`
- Create: `apps/web/src/routes/app.tsx`
- Test: `apps/web/tests/features/projects-queries.test.ts`

**Interfaces:**

- Consumes: `getApiClient`, `unwrapApiResponse`, `type WebProject` (`api-client.ts`), `getAuthClient`, `buildAuthCallbackUrl`, `sanitizeRedirectPath` (`auth-client.ts`), `queryKeys` (`query-keys.ts`), `WEB_STRINGS` (`strings.ts`), `RoutePendingSkeleton`, `RouteErrorView` (`route-states.tsx`)
- Produces:
  - `sortProjectsForSidebar(projects: readonly WebProject[]): WebProject[]` (Inbox/General first, then pinned, then alphabetical)
  - `projectsListQueryOptions()` and `projectDetailQueryOptions(projectId: string)` in `apps/web/src/features/projects/queries.ts`
  - `AppSidebar` in `apps/web/src/components/app-sidebar.tsx`
  - `/login` route and `/app` protected layout route

- [ ] **Step 1: Write the failing test**

Create `apps/web/tests/features/projects-queries.test.ts`:

```ts
import { describe, expect, it } from 'bun:test'
import { sortProjectsForSidebar } from '../../src/features/projects/queries'
import type { WebProject } from '../../src/lib/api-client'

function makeProject(overrides: Partial<WebProject>): WebProject {
	return {
		id: '00000000-0000-0000-0000-000000000001',
		name: 'Project',
		icon: null,
		color: null,
		is_inbox: false,
		pinned_at: null,
		archived_at: null,
		created_by: 'human',
		created_by_label: null,
		created_at: '2027-01-01T00:00:00.000Z',
		updated_at: '2027-01-01T00:00:00.000Z',
		version: 1,
		...overrides,
	}
}

describe('sortProjectsForSidebar', () => {
	it('places inbox first, then pinned projects, then alphabetical by name', () => {
		const unsorted = [
			makeProject({ id: '3', name: 'Zeta' }),
			makeProject({ id: '2', name: 'Beta', pinned_at: '2027-01-01T00:00:00.000Z' }),
			makeProject({ id: '1', name: 'General', is_inbox: true }),
			makeProject({ id: '4', name: 'Alpha' }),
		]

		const sorted = sortProjectsForSidebar(unsorted)
		expect(sorted.map((project) => project.id)).toEqual(['1', '2', '4', '3'])
	})
})
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/web/tests/features/projects-queries.test.ts`
Expected: FAIL because `apps/web/src/features/projects/queries.ts` does not exist yet.

- [ ] **Step 3: Implement `queries.ts`, `app-sidebar.tsx`, `login.tsx`, and `_app.tsx`**

1. Create `apps/web/src/features/projects/queries.ts`:
   - `sortProjectsForSidebar(projects: readonly WebProject[]): WebProject[]`
   - `projectsListQueryOptions()` using `queryOptions` from `@tanstack/react-query`, `queryKeys.projects.list({ includeArchived: false })`, calling `getApiClient().projects.get({ query: {} })`, unwrapping via `unwrapApiResponse`, and returning `sortProjectsForSidebar(data.items)`.
   - `projectDetailQueryOptions(projectId: string)` using `queryKeys.projects.detail(projectId)` and `getApiClient().projects({ projectId }).get()`.
2. Create `apps/web/src/components/app-sidebar.tsx`:
   - Built strictly with `@not/ui/components/sidebar` (`Sidebar`, `SidebarHeader`, `SidebarContent`, `SidebarFooter`, `SidebarGroup`, `SidebarGroupLabel`, `SidebarGroupContent`, `SidebarMenu`, `SidebarMenuItem`, `SidebarMenuButton`, `SidebarMenuSkeleton`, `SidebarRail`).
   - All navigation links use Base UI `render={<Link to="..." />}` (never `asChild`).
   - Renders Overview link (`/app`), Projects section (loading: 4 `SidebarMenuSkeleton` rows; error: inline message + Retry button; empty: quiet empty text; data: list linking to `/app/projects/$projectId` with user-chosen emoji icon or Lucide `Folder` / `Inbox` icon), and Footer with Settings link (`/app/settings`), theme cycle/toggle button, and user name/email + Sign out button.
   - Zero raw colors, zero arbitrary Tailwind values, zero inline styles, no restyling of `@not/ui` primitives beyond layout classes.
3. Create `apps/web/src/routes/login.tsx`:
   - Validates optional search params (`redirect?: string`, `error?: string`).
   - If `useSession()` already has a session, redirects to `sanitizeRedirectPath(search.redirect, '/app')`.
   - Calm centered `@not/ui/components/card` with Not branding, optional error `@not/ui/components/alert`, and primary "Continue with Google" `Button` calling `getAuthClient().signIn.social({ provider: 'google', callbackURL: buildAuthCallbackUrl(window.location.origin, search.redirect), errorCallbackURL: buildAuthCallbackUrl(window.location.origin, '/login?error=auth_failed') })`.
   - Defines `pendingComponent` and `errorComponent`.
4. Create `apps/web/src/routes/app.tsx`:
   - Calls `getAuthClient().useSession()`.
   - While `isPending`, renders `RoutePendingSkeleton`.
   - If no session, navigates to `/login` passing sanitized current `pathname + search` in `redirect` search param.
   - When authenticated, renders `SidebarProvider` + `AppSidebar` + `SidebarInset` (compact top bar with `SidebarTrigger` + page context) + `<Outlet />`.
   - Defines `pendingComponent` and `errorComponent`.

- [ ] **Step 4: Run tests**

Run: `bun test apps/web/tests/features/projects-queries.test.ts`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/web/src/features/projects/queries.ts apps/web/src/components/app-sidebar.tsx apps/web/src/routes/login.tsx apps/web/src/routes/app.tsx apps/web/tests/features/projects-queries.test.ts
git commit -m "feat(web): add login flow, projects queries, sidebar, and protected /app layout"
```

---

### Task 5: Public Landing Page, `/app` Workspace Routes, and Full Quality Gate Verification

**Files:**

- Modify: `apps/web/src/routes/index.tsx` (replace starter with public SSR landing page)
- Create: `apps/web/src/routes/app/index.tsx`
- Create: `apps/web/src/routes/app/projects/$projectId.tsx`
- Create: `apps/web/src/routes/app/settings.tsx`
- Auto-generated: `apps/web/src/routeTree.gen.ts`

**Interfaces:**

- Consumes: `projectsListQueryOptions`, `projectDetailQueryOptions`, `WEB_STRINGS`, `RoutePendingSkeleton`, `RouteErrorView`, `getAuthClient`
- Produces: Complete navigable Phase 1 route tree (`/`, `/login`, `/app`, `/app/projects/$projectId`, `/app/settings`) passing all CI quality gates.

- [ ] **Step 1: Build public landing page (`routes/index.tsx`) and `/app` routes**

1. Replace starter `apps/web/src/routes/index.tsx` with the calm, content-first public SSR landing page for Not (`DESIGN.md` palette, `@not/ui` primitives, Lucide icons, zero emojis/ampersands/em dashes):
   - Compact header with Not brand mark and CTA button (switches from `Sign in` → `/login` to `Open app` → `/app` when `useSession()` has an active session).
   - Hero section explaining Not (tasks, Markdown notes with diagrams, and AI agents through MCP) with primary CTA (`Get started` → `/login`, or `Open app` → `/app` when signed in).
   - Three calm feature cards in a responsive grid (Projects and Kanban, Markdown Notes and Diagrams, Agents via MCP).
   - Minimal footer.
   - Defines `pendingComponent` and `errorComponent`.
2. Create `apps/web/src/routes/app/index.tsx`:
   - Reads `useQuery(projectsListQueryOptions())`.
   - Renders calm bento-style overview using `@not/ui/components/card`, `@not/ui/components/skeleton`, and `@not/ui/components/empty` showing project count and clickable project cards (`render={<Link to="/app/projects/$projectId" params={{ projectId: project.id }} />}`), plus loading/error+retry states.
   - Defines `pendingComponent` and `errorComponent`.
3. Create `apps/web/src/routes/app/projects/$projectId.tsx`:
   - Reads `useQuery(projectDetailQueryOptions(projectId))`.
   - Handles loading (`RoutePendingSkeleton`), `404` (`RouteNotFoundView`), generic error (`RouteErrorView` with `refetch`), and loaded project header (name, icon, pinned/archived badges) with a quiet placeholder card noting Kanban board and Notes arrive in Phase 2.
   - Defines `pendingComponent` and `errorComponent`.
4. Create `apps/web/src/routes/app/settings.tsx`:
   - Displays signed-in user profile summary, Appearance theme switcher (System / Light / Dark via `useTheme()` from `next-themes`), Sign out button (`getAuthClient().signOut()`), and quiet placeholder cards for Agent API keys and Connected apps.
   - Defines `pendingComponent` and `errorComponent`.

- [ ] **Step 2: Regenerate route tree and run all quality gates in order**

Run in sequence (stop on first failure):

1. `bun test apps/web/tests/`
   Expected: PASS (all web unit tests green).
2. `mise run web:build`
   Expected: PASS (regenerates `src/routeTree.gen.ts` and builds SSR + client Worker bundle cleanly).
3. `mise run web:typecheck`
   Expected: PASS (0 TypeScript errors).
4. `mise run lint`
   Expected: PASS (`biome check .` 0 errors, `@shadcn/lint` 0 errors on `apps/web` and `apps/desktop`).
5. `mise run check`
   Expected: PASS (API typecheck, Worker build, OpenAPI spec up to date).

- [ ] **Step 3: Fix any lint/type issues found by gates and re-run**

If `@shadcn/lint` or Biome reports any violation (e.g. restyling a primitive, unused import, formatting), fix it cleanly and re-run all 5 commands from Step 2 until every gate is green.

- [ ] **Step 4: Commit**

```powershell
git add apps/web/src/routes/
git commit -m "feat(web): add landing page and /app workspace routes"
```

---

## Verification Summary (Definition of Done)

- `bun test apps/web/tests/` passes with 0 failures.
- `mise run web:typecheck` passes with 0 errors.
- `mise run web:build` succeeds cleanly for Cloudflare Workers SSR.
- `mise run lint` passes (Biome + `@shadcn/lint` with 0 errors).
- `mise run check` passes (no regression to `apps/api` or OpenAPI spec).
- Local smoke check (optional after build): running `mise run api:dev` + `mise run web:dev`, visiting `http://localhost:3000`, confirms the public landing page loads at `/`, visiting `/app` redirects to `/login`, Google Sign-In redirects back to `/app`, SSR responses carry the 3 security headers without COOP/COEP, and the sidebar renders projects from `apps/api`.
