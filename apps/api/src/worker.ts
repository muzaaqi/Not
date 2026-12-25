import { createApp } from './app'
import { perRequestProvider } from './db/client'
import { readAuthConfig } from './utils/env'

export const app = createApp(
	perRequestProvider(async () => {
		const { env } = await import('cloudflare:workers')
		return env.HYPERDRIVE.connectionString
	}),
	{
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
	fetch: (request: Request) => app.handle(request),
}
