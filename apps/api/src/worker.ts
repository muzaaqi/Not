// Entry point for Cloudflare Workers. The DB goes through Hyperdrive.
import { createApp } from './app'
import { perRequestProvider } from './db/client'

// Lazy import: `cloudflare:workers` only exists inside the Workers runtime,
// and the AOT build step evaluates this file under Bun.
export const app = createApp(
	perRequestProvider(async () => {
		const { env } = await import('cloudflare:workers')
		return env.HYPERDRIVE.connectionString
	}),
)

export default {
	fetch: (request: Request) => app.handle(request),
}
