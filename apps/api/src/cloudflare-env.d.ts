declare module 'cloudflare:workers' {
	export const env: {
		HYPERDRIVE: {
			connectionString: string
		}
		API_CORS_ORIGINS?: string
		API_BETTER_AUTH_SECRET?: string
		API_BETTER_AUTH_URL?: string
		API_GOOGLE_CLIENT_ID?: string
		API_GOOGLE_CLIENT_SECRET?: string
	}
}
