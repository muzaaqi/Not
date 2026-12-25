import { createApp } from './app'
import { perRequestProvider } from './db/client'
import { parseCorsOrigins, readAuthConfig } from './utils/env'
import { SECURITY_HEADERS } from './utils/security-headers'

let cachedCorsOrigins: string[] = []

async function loadWorkerCorsOrigins(): Promise<string[]> {
	const { env } = await import('cloudflare:workers')
	cachedCorsOrigins = parseCorsOrigins(env.API_CORS_ORIGINS, { allowDefaultLocalhost: false })
	return cachedCorsOrigins
}

export const app = createApp(
	perRequestProvider(async () => {
		const { env } = await import('cloudflare:workers')
		return env.HYPERDRIVE.connectionString
	}),
	{
		getCorsOrigins: () => cachedCorsOrigins,
		getAuthConfig: async () => {
			const { env } = await import('cloudflare:workers')
			return readAuthConfig({
				API_BETTER_AUTH_SECRET: env.API_BETTER_AUTH_SECRET,
				API_BETTER_AUTH_URL: env.API_BETTER_AUTH_URL,
				API_GOOGLE_CLIENT_ID: env.API_GOOGLE_CLIENT_ID,
				API_GOOGLE_CLIENT_SECRET: env.API_GOOGLE_CLIENT_SECRET,
			})
		},
	},
)

export default {
	fetch: async (request: Request) => {
		try {
			await loadWorkerCorsOrigins()
		} catch (error) {
			console.error('[Worker Config Error]:', error instanceof Error ? error.stack || error.message : error)
			return new Response(JSON.stringify({ error: 'Internal server error' }), {
				status: 500,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		return app.handle(request)
	},
}
