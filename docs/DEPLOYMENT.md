# Deployment

The API has two entry points that share the same app (`apps/api/src/app.ts`):

| Target                | Entry           | Database access                                           |
| --------------------- | --------------- | --------------------------------------------------------- |
| Cloudflare Workers    | `src/worker.ts` | Hyperdrive binding (`HYPERDRIVE`), one client per request |
| Docker / any Bun host | `src/index.ts`  | `API_DATABASE_URL`, long-lived pool (default port 3001)   |

## Cloudflare Workers

1. Provide a PostgreSQL database that Cloudflare can reach (Hyperdrive connects over TCP).
2. Create the Hyperdrive configuration and copy its id into `apps/api/wrangler.jsonc`:

   ```sh
   cd apps/api
   bunx wrangler hyperdrive create not-db --connection-string="postgres://USER:PASS@HOST:5432/DB"
   ```
3. Apply migrations (see below), then deploy once by hand to confirm everything works:

   ```sh
   bunx wrangler deploy
   ```
4. For CI, create a Cloudflare API token (start from the "Edit Cloudflare Workers" template) and add these
   GitHub secrets, ideally on an environment named `production`:
   - `CLOUDFLARE_API_TOKEN`
   - `CLOUDFLARE_ACCOUNT_ID`
5. Pushes to `main` that touch `apps/api` run `.github/workflows/deploy-api.yml`.

Notes:

- Elysia 2 on Workers needs an ahead-of-time build step. `wrangler.jsonc` runs `scripts/build-worker.ts`
  (esbuild + Elysia AOT plugin) automatically.
- The Worker cannot read TypeScript sources at runtime. The OpenAPI file is therefore exported at build time
  (`mise run api:spec`) and committed, instead of being derived on the fly.
- Keep `compatibility_date` and the `wrangler` version pinned; bump them deliberately.

## Docker

Build from the repository root:

```sh
docker build -f apps/api/Dockerfile -t not-api .
docker run --rm -p 3001:3001 -e API_DATABASE_URL=postgres://... not-api
```

`.github/workflows/docker-api.yml` publishes the image to `ghcr.io/<owner>/<repo>/api` on pushes to `main`
and on `v*` tags. Health endpoint: `GET /health` (does not touch the database).

## Database migrations

Migrations are generated locally (`mise run db:generate`), reviewed, and committed.
Applying them to production is a manual workflow on purpose: run **Database migrations** from the Actions tab
(needs the `API_DATABASE_URL_UNPOOLED` secret on the `production` environment).

## Web app

`apps/web` uses TanStack Start with `@cloudflare/vite-plugin` (`apps/web/wrangler.jsonc`, name `not-web`). Add a `deploy-web.yml` workflow mirroring `deploy-api.yml` (path filter on `apps/web/**` and `packages/ui/**`, same secrets) when ready to deploy web.

## Verification status

Verified locally: Biome lint, `@shadcn/lint` on `apps/web` and `apps/desktop`, TypeScript `typecheck` across all 4 TS workspaces (`@not/ui`, `api`, `web`, `desktop`), 11 API unit tests, Zod-generated OpenAPI spec, Worker AOT bundle (`dist/worker.js`), `apps/web` SSR build, `apps/desktop` Vite SPA build, `tauri info`, and `flutter analyze` with `riverpod_lint`.

Not verified: a real Hyperdrive in Cloudflare, `docker build` itself, and the GitHub workflows (they have never run).
