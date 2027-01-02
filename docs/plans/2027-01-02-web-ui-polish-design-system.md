# Web UI Polish and Not Design System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply Not's authentic Slate-blue and teal OKLCH design system (`DESIGN.md`) to `@not/ui` and craft the public landing page (`/`), `/login`, `AppSidebar`, and `/app` Bento Overview so every screen feels intentionally designed rather than a sterile starter shell.

**Architecture:** Replace the starter black-and-white theme in `packages/ui/src/styles/globals.css` with the verified OKLCH light and dark tokens from `DESIGN.md` §2.4, add flat/tinted surface variants to `Card` and semantic variants (`agent`, `success`, `warning`, `primary-soft`) to `Badge` at source in `packages/ui/src/components/` (keeping `@shadcn/lint` 100% clean), wire real `GET /tasks/active` and `GET /notes` queries for live overview metrics, and rebuild `/`, `/login`, `AppSidebar`, and `/app` following `antislop` dials **ENERGY 2 / RHYTHM 2 / MOTION 1**.

**Tech Stack:** `@not/ui` (Tailwind v4, OKLCH tokens, `@base-ui/react`, `class-variance-authority`, `next-themes`), TanStack Start, TanStack Query v5, `@elysia/eden`, Lucide icons, Biome, `@shadcn/lint`, `bun test`.

**Spec:** [DESIGN.md](../../DESIGN.md), [AGENTS.md](../../AGENTS.md), [PRODUCT.md](../../PRODUCT.md)

## Design Read and Purpose Decisions (Antislop R-31, R-37)

- **Design Read:** Reading this as a calm productivity workspace and public product landing for people and their AI agents, in Not's Slate-blue cool-neutral content-first language (`DESIGN.md`), dial **ENERGY 2 / RHYTHM 2 / MOTION 1**.
- **Color (R-01, R-29):** Hue-259 cool neutrals, one brand Slate blue (`--primary` `#3A5A8C` light / `#C8D3EA` dark), and one teal accent (`--agent`) reserved strictly for AI-agent attribution; zero blue-purple gradients or neon glows.
- **Elevation and Radius (R-11, R-12):** Flat cards (`rounded-2xl`, subtle `border`, no shadow) so content sits calmly on the ground plane; shadows reserved for floating layers (sheets, toasts).
- **Typography (R-06):** Single typeface Plus Jakarta Sans (400-700 variable) with `tabular-nums` on live counts; hierarchy comes from size, weight, and contrast.
- **Layout Rhythm (R-05, R-14):** Landing page varies section composition (asymmetric hero with honest static workspace preview -> two-column human/agent split -> typographic platform capability rows -> minimal footer), avoiding uniform 3-card templates. `/app` Overview uses `DESIGN.md` §5 Bento layout (1 deep `primary` focal hero tile + 2 quiet stat tiles + project tiles tinted by real `project.color`).
- **Motion (R-19):** 150-250ms ease-out hover/focus transitions only; zero looping animations; respects `prefers-reduced-motion: reduce`.
- **Icons (R-04):** Lucide icons already established by `AGENTS.md` and `packages/ui`, used only where functionally meaningful (status, project kind, theme, navigation), with `aria-hidden="true"` beside text labels and `aria-label` on icon-only controls.

## Global Constraints

- **No restyling `@not/ui` primitives at usage sites (`AGENTS.md` rule 36):** All surface tones, badge variants, and card geometry live in `packages/ui/src/components/`.
- **Base UI `render` prop + `nativeButton={false}` (`AGENTS.md` rule 35):** Never use `asChild`; always pass `nativeButton={false}` when `<Button>` renders `<Link>`.
- **Zero fabricated numbers, testimonials, or claims (`antislop` R-17, R-18, R-36, R-38):** All overview metrics come from live API endpoints; landing page makes no unverified claims.
- **Copy hygiene (`AGENTS.md` rule 25, `antislop` R-02, R-15, R-16):** Zero em dashes, zero ampersands, zero buzzwords, zero generic `"Get started"` / `"Learn more"` CTAs, zero decorative emojis.
- **Accessibility and mobile (`antislop` R-03, R-25, R-32, R-34, R-39):** 4.5:1 text contrast in both Light and Dark modes, `cursor: pointer` base layer on enabled controls, >= 44px touch targets, 3-state responsive layout (mobile, tablet, desktop), full keyboard support.
- **Zero code comments in source files.**

## Review Focus

1. **Starter black-and-white tokens lingering in Light or Dark mode:** Every Not extension token (`--primary-soft`, `--tile-1..3`, `--success-soft`, `--warning-soft`, `--rose-soft`, `--agent`, `--agent-soft`) must be defined in both `:root` and `.dark` and mapped in `@theme inline` so dark mode never falls back to transparent or black-on-black. (Pinned in Task 1)
2. **Copy regression introducing em dashes, buzzwords, or generic CTAs:** Automated unit test on `WEB_STRINGS` must enforce zero em dashes, zero ampersands, zero banned buzzwords, and zero generic CTAs. (Pinned in Task 2)
3. **Partial API failure on `/app` Overview:** If `/tasks/active` or `/notes` fails while `/projects` succeeds, `/app` Overview must still render projects cleanly and surface an explicit retryable error state for the failed summary metric rather than crashing the whole page. (Pinned in Task 2 & Task 5)
4. **Base UI `nativeButton` warning or `@shadcn/lint` restyle error:** Every link-rendered `<Button>` must pass `nativeButton={false}`, and every tinted/hero surface must use `Card`/`Badge` variants defined in `packages/ui/src/components/`. (Pinned in Task 1, 3, 4, 5)
5. **Mobile overflow or under-sized tap targets:** Landing page preview, theme toggle, sidebar trigger, and `/app` bento tiles must reflow cleanly across 375px, 768px, and 1280px with zero horizontal overflow and >= 44px touch targets. (Pinned in Task 3, 4, 5)

---

### Task 1: Apply Not OKLCH Design Tokens, Base Affordances, and `@not/ui` Variants

**Files:**

- Modify: `packages/ui/src/styles/globals.css`
- Modify: `packages/ui/src/components/card.tsx`
- Modify: `packages/ui/src/components/badge.tsx`
- Test: `apps/web/tests/ui/design-tokens.test.ts`

**Interfaces:**

- Consumes: OKLCH token values from `DESIGN.md` §2.4
- Produces:
  - Full Light and Dark Not OKLCH token set + `@theme inline` mappings + base interactive `cursor: pointer` / `cursor: not-allowed` + `prefers-reduced-motion` rules in `packages/ui/src/styles/globals.css`
  - `Card` `tone` prop (`'default' | 'hero' | 'slate' | 'lavender' | 'sky' | 'sage' | 'amber' | 'rose'`) and flat `rounded-2xl border` styling in `packages/ui/src/components/card.tsx`
  - `Badge` additional variants (`'agent' | 'primary-soft' | 'success' | 'warning'`) in `packages/ui/src/components/badge.tsx`

- [ ] **Step 1: Write the failing test**

Create `apps/web/tests/ui/design-tokens.test.ts` verifying `packages/ui/src/styles/globals.css` contains all required Not OKLCH tokens (`--primary: oklch(0.467 0.09 259)`, `--agent:`, `--agent-soft:`, `--tile-1:`, `--tile-2:`, `--tile-3:`, `--rose-soft:`, `--radius: 0.875rem`), base `cursor: pointer` affordance, and `prefers-reduced-motion` guard.

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/web/tests/ui/design-tokens.test.ts`
Expected: FAIL because `globals.css` currently has the starter neutral theme (`--radius: 0.625rem`, no `--agent` or `--tile-*`).

- [ ] **Step 3: Update `packages/ui/src/styles/globals.css`, `card.tsx`, and `badge.tsx`**

1. In `packages/ui/src/styles/globals.css`:
   - Replace `:root` and `.dark` blocks with the exact OKLCH Light and Dark tokens from `DESIGN.md` §2.4 (`--radius: 0.875rem`, Slate blue `--primary`, hue-259 tinted neutrals, `--sidebar-*`, `--primary-soft*`, `--tile-1..3`, `--tile-foreground`, `--success*`, `--warning*`, `--rose-soft*`, `--agent*`).
   - Add all Not extension mappings into `@theme inline`.
   - In `@layer base`, add base cursor affordances (`a[href], button:not(:disabled), summary, select:not(:disabled), [role='button']:not([aria-disabled='true']) { cursor: pointer; }` and `:disabled, [aria-disabled='true'] { cursor: not-allowed; }`) plus `@media (prefers-reduced-motion: reduce)` safety.
2. In `packages/ui/src/components/card.tsx`:
   - Use `cva` with `tone` variants: `default` (flat `bg-card text-card-foreground border border-border`), `hero` (`bg-primary text-primary-foreground border border-primary`), `slate` (`bg-tile-1 text-tile-foreground border border-transparent`), `lavender` (`bg-tile-2 text-tile-foreground border border-transparent`), `sky` (`bg-tile-3 text-tile-foreground border border-transparent`), `sage` (`bg-success-soft text-success-soft-foreground border border-transparent`), `amber` (`bg-warning-soft text-warning-soft-foreground border border-transparent`), `rose` (`bg-rose-soft text-rose-soft-foreground border border-transparent`).
   - Set card radius to `rounded-2xl` and flat elevation (no default `shadow-md`).
   - Update `CardDescription` to inherit subtle muted contrast on tinted/hero cards (`group-data-[tone=hero]/card:text-primary-foreground/85`, `group-data-[tone=default]/card:text-muted-foreground`, `text-current/80` on tinted presets).
3. In `packages/ui/src/components/badge.tsx`:
   - Add `agent` (`bg-agent-soft text-agent-soft-foreground`), `primary-soft` (`bg-primary-soft text-primary-soft-foreground`), `success` (`bg-success-soft text-success-soft-foreground`), and `warning` (`bg-warning-soft text-warning-soft-foreground`) variants.

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/web/tests/ui/design-tokens.test.ts; mise run ui:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add packages/ui/src/styles/globals.css packages/ui/src/components/card.tsx packages/ui/src/components/badge.tsx apps/web/tests/ui/design-tokens.test.ts
git commit -m "feat(ui): apply Not OKLCH design tokens, flat card tones, and semantic badges"
```

---

### Task 2: Live Overview Queries and Antislop Copy Hygiene

**Files:**

- Create: `apps/web/src/features/overview/queries.ts`
- Modify: `apps/web/src/lib/query-keys.ts`
- Modify: `apps/web/src/lib/strings.ts`
- Test: `apps/web/tests/lib/strings.test.ts`

**Interfaces:**

- Consumes: `getApiClient`, `unwrapApiResponse` (`api-client.ts`), `queryKeys` (`query-keys.ts`)
- Produces:
  - `queryKeys.tasks.active` and `queryKeys.notes.recent` in `apps/web/src/lib/query-keys.ts`
  - `activeTasksQueryOptions()` and `recentNotesQueryOptions()` in `apps/web/src/features/overview/queries.ts`
  - Polished, concrete, antislop-compliant `WEB_STRINGS` in `apps/web/src/lib/strings.ts`

- [ ] **Step 1: Write the failing test**

Create `apps/web/tests/lib/strings.test.ts` that recursively walks every string value in `WEB_STRINGS` and asserts:

- Zero em dashes (`—`) or double hyphens (`--`) (R-02).
- Zero ampersands (`&`) (`AGENTS.md` rule 25).
- Zero banned buzzwords (`AI Powered`, `Next Generation`, `Revolutionary`, `Seamless`, `Cutting Edge`, `Unlock`, `Elevate`, `Empower`, `Effortless`) (R-16).
- Zero generic CTAs (`Get started`, `Learn more`, `Try now`, `Explore`, `Discover`) (R-15).

- [ ] **Step 2: Run test to verify it fails**

Run: `bun test apps/web/tests/lib/strings.test.ts`
Expected: FAIL because `WEB_STRINGS.landing.getStarted` is currently `'Get started'`.

- [ ] **Step 3: Implement `overview/queries.ts`, extend `query-keys.ts`, and polish `strings.ts`**

1. In `apps/web/src/lib/query-keys.ts`, add `tasks.active: ['tasks', 'active'] as const` and `notes.recent: ['notes', 'recent'] as const`.
2. Create `apps/web/src/features/overview/queries.ts` exporting `activeTasksQueryOptions()` (`GET /tasks/active`) and `recentNotesQueryOptions()` (`GET /notes`).
3. Update `apps/web/src/lib/strings.ts`:
   - Replace `'Get started'` with `'Sign in with Google'` and `'Open Not'`.
   - Add concise, concrete copy for the landing page workspace preview, human/agent workflow split, platform capability rows, refined `/login` copy, and `/app` Bento overview metrics (`In progress`, `Projects`, `Recent notes`, `Agent`, empty/error messages with clear next action).

- [ ] **Step 4: Run tests and typecheck**

Run: `bun test apps/web/tests/; mise run web:typecheck`
Expected: PASS.

- [ ] **Step 5: Commit**

```powershell
git add apps/web/src/features/overview/queries.ts apps/web/src/lib/query-keys.ts apps/web/src/lib/strings.ts apps/web/tests/lib/strings.test.ts
git commit -m "feat(web): add live overview queries and refine copy for antislop compliance"
```

---

### Task 3: Crafted Public Landing Page (`/`)

**Files:**

- Create: `apps/web/src/components/theme-toggle.tsx`
- Create: `apps/web/src/components/landing-preview.tsx`
- Modify: `apps/web/src/routes/index.tsx`

**Interfaces:**

- Consumes: `BrandMark`, `Card` (`tone`), `Badge` (`agent`, `warning`, `success`, `secondary`), `Button` (`nativeButton={false}`), `getAuthClient`, `WEB_STRINGS`
- Produces:
  - Reusable `ThemeToggle` icon button (44px tap target, `aria-label`, `aria-hidden="true"` icons, works in Light and Dark) in `apps/web/src/components/theme-toggle.tsx`
  - Honest static `LandingPreview` showing Not's real board + context note + MCP agent attribution using Not tokens in `apps/web/src/components/landing-preview.tsx`
  - Varied, content-driven landing page in `apps/web/src/routes/index.tsx`

- [ ] **Step 1: Build `ThemeToggle` and `LandingPreview`**

1. `apps/web/src/components/theme-toggle.tsx`: Client-safe Light/Dark toggle `Button` (`variant="ghost"`, `size="icon"`, minimum 44px hit area, accessible `aria-label`, `SunIcon`/`MoonIcon` with `aria-hidden="true"`).
2. `apps/web/src/components/landing-preview.tsx`: A calm, flat, token-based static product preview (no skeleton bars, no fake terminal, no nested card clutter) showing one realistic Not project (`Not App`) with:
   - Status chips (`Todo`, `Doing`, `Done`) using `Badge` variants (`secondary`, `warning`, `success`) with icons + labels.
   - Two concise task rows, one attributed with `<Badge variant="agent">` (`MCP`).
   - One pinned `Context` note strip showing how an agent restores project state in one call.

- [ ] **Step 2: Rebuild `apps/web/src/routes/index.tsx` with varied section rhythm**

- **Header:** Sticky compact top bar (`border-b bg-background/95`) with `BrandMark` + `Not`, `ThemeToggle`, and one specific CTA (`Sign in` -> `/login` or `Open Not` -> `/app`).
- **Hero (Asymmetric 2-column on desktop, stacked on mobile):** Left column holds clear `h1`, one concise paragraph, primary CTA (`Sign in with Google` -> `/login` or `Open Not` -> `/app`), and secondary anchor `<a href="#workflow">` (`How human and agent work`). Right column holds `<LandingPreview />`. Zero eyebrow pill above H1, zero decorative status dots.
- **Section `#workflow` (Editorial 2-column split, distinct rhythm from hero):** Left side covers human workspace (projects, kanban, Markdown + Mermaid notes); Right side covers AI agent workflow (27-tool MCP server, scoped permissions, single `is_context` note, soft-delete audit log) accented with `<Badge variant="agent">`.
- **Section Platform Scope (Quiet typographic 3-row list with dividers, not cards):** Mobile Android app, Web workspace, and MCP server with honest current capabilities only (R-36, R-38).
- **Minimal Footer:** Brand mark, one-line product summary, and real navigation link (`Sign in` / `Open Not`).

- [ ] **Step 3: Verify lint, typecheck, and build**

Run: `bun run lint; mise run web:typecheck`
Expected: PASS (0 Biome errors, 0 `@shadcn/lint` errors, 0 TS errors).

- [ ] **Step 4: Commit**

```powershell
git add apps/web/src/components/theme-toggle.tsx apps/web/src/components/landing-preview.tsx apps/web/src/routes/index.tsx
git commit -m "feat(web): craft public landing page with Not Slate-blue identity"
```

---

### Task 4: Refined `/login` Screen and Designed `AppSidebar` Shell

**Files:**

- Modify: `apps/web/src/routes/login.tsx`
- Modify: `apps/web/src/components/app-sidebar.tsx`
- Modify: `apps/web/src/routes/app.tsx`

**Interfaces:**

- Consumes: `ThemeToggle`, `BrandMark`, `ProjectIcon`, `useSignOut`, `projectsListQueryOptions`, `WEB_STRINGS`
- Produces: Polished `/login` page (both Light & Dark with theme toggle) and designed `AppSidebar` + `/app` shell header.

- [ ] **Step 1: Refine `apps/web/src/routes/login.tsx`**

- Compact top bar with `BrandMark` + link back to `/` and `<ThemeToggle />`.
- Centered calm card (`max-w-md`) with clear headline, concise explanation of Google sign-in, accessible destructive `<Alert>` on error, and full-width `size="lg"` Google Sign-In button (`>= 44px` tap target).

- [ ] **Step 2: Refine `apps/web/src/components/app-sidebar.tsx` and `apps/web/src/routes/app.tsx`**

- In `AppSidebar`:
  - Distinct active state on Overview, Projects, and Settings (font weight + `isActive` accent surviving icon-only collapse).
  - Show `Badge variant="agent"` or subtle indicator when a project is agent-created, and show project count in the `Projects` group label when loaded.
  - Compact user profile row in footer with initial avatar circle (`bg-primary-soft text-primary-soft-foreground`) + name/email + explicit `Sign out` button.
- In `apps/web/src/routes/app.tsx`:
  - Compact top bar (`h-14`) with accessible `SidebarTrigger`, vertical separator, dynamic section label (`Overview`, `Project`, or `Settings` based on pathname), and `<ThemeToggle />` on the right for quick theme switching on mobile and desktop.

- [ ] **Step 3: Verify lint and typecheck**

Run: `bun run lint; mise run web:typecheck`
Expected: PASS.

- [ ] **Step 4: Commit**

```powershell
git add apps/web/src/routes/login.tsx apps/web/src/components/app-sidebar.tsx apps/web/src/routes/app.tsx
git commit -m "feat(web): refine login screen and designed sidebar shell"
```

---

### Task 5: Bento `/app` Overview (`DESIGN.md` §5) and Full Verification Gate

**Files:**

- Modify: `apps/web/src/routes/app/index.tsx`
- Modify: `apps/web/src/routes/app/projects/$projectId.tsx`

**Interfaces:**

- Consumes: `Card` (`tone`), `Badge` (`agent`, `primary-soft`, `secondary`), `projectsListQueryOptions`, `activeTasksQueryOptions`, `recentNotesQueryOptions`, `ProjectIcon`, `RoutePendingSkeleton`, `RouteErrorView`, `WEB_STRINGS`
- Produces: Complete `DESIGN.md` §5 Bento `/app` Overview with live API data and curated project card colors.

- [ ] **Step 1: Rebuild `apps/web/src/routes/app/index.tsx` as Not's Bento Overview**

- **Bento Summary Row (1 focal hero + 2 quiet stat tiles):**
  - Focal Hero tile (`Card tone="hero"`): `"In progress"` count from `useQuery(activeTasksQueryOptions())` rendered in `tabular-nums`, with loading skeleton and inline retry if only active-tasks fails.
  - Quiet stat tile 1 (`Card tone="default"`): `"Active projects"` count from `projectsQuery.data.length`.
  - Quiet stat tile 2 (`Card tone="default"`): `"Recent notes"` count from `useQuery(recentNotesQueryOptions())` (with graceful loading/error fallback).
- **Projects Section (3-state responsive grid: 1 col mobile -> 2 col tablet -> 3 col desktop):**
  - Each project renders as a clickable `<Link>` wrapping `<Card tone={project.color ?? 'default'}>` (flat, no shadow, high-contrast paired foreground tokens).
  - Shows `ProjectIcon`, project title, `Inbox` or `Pinned` badge, and `<Badge variant="agent">` with `created_by_label` when `project.created_by === 'agent'`.
- **Empty state:** Render `<Empty>` directly on the page background (no card wrapper, centered H+V per `DESIGN.md` §5) explaining why it is empty and what happens next.

- [ ] **Step 2: Apply matching `Card tone={project.color ?? 'default'}` header accent in `apps/web/src/routes/app/projects/$projectId.tsx`**

- Use `Card tone={project.color ?? 'default'}` for the project header summary strip (showing icon, name, badges including `<Badge variant="agent">` if agent-created) above the quiet Phase 2 placeholder card.

- [ ] **Step 3: Run full quality gates and Delivery Gate checks**

Run in sequence:

1. `bun test apps/web/tests/` — all unit tests pass.
2. `bun run lint` — Biome 0 errors, `@shadcn/lint` 0 errors on `@not/web` and `@not/desktop`.
3. `mise run ui:typecheck` and `mise run web:typecheck` — 0 errors.
4. `mise run web:build` — client + SSR Worker bundle builds cleanly.
5. `mise run check` — full repo check passes.

- [ ] **Step 4: Commit**

```powershell
git add apps/web/src/routes/app/index.tsx 'apps/web/src/routes/app/projects/$projectId.tsx'
git commit -m "feat(web): build Bento /app overview with live metrics and project color tones"
```

---

## Verification Summary (Definition of Done)

- `packages/ui/src/styles/globals.css` uses Not's exact OKLCH Light and Dark palette from `DESIGN.md` §2.4 with `0.875rem` radius and base pointer-cursor affordances.
- `bun test apps/web/tests/` passes (including design token assertions and antislop copy hygiene assertions).
- `bun run lint`, `mise run ui:typecheck`, `mise run web:typecheck`, `mise run web:build`, and `mise run check` all pass cleanly.
- Manual visual & interactive verification in browser (Light & Dark modes, 375px / 768px / 1280px viewports, keyboard Tab/Enter/Escape) confirms zero console errors, zero horizontal overflow, and real interactive behavior on every control.
