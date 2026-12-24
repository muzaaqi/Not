/**
 * Startup configuration for apps/api (Bun and Docker entry point).
 *
 * Every required variable has one canonical name and no silent default; a missing
 * variable fails fast with a message that names it (AGENTS.md section 10).
 * The Workers entry point does not use this: it reads the HYPERDRIVE binding.
 *
 * Used in: src/index.ts, drizzle.config.ts
 */
export class ConfigError extends Error {}

export type ApiConfig = {
	databaseUrl: string
	port: number
	corsOrigins: string[]
}

const DEFAULT_PORT = 3001
const DEFAULT_CORS_ORIGINS = ['http://localhost:3000']

/** Checks whether an Origin header value is allowed by the configured origin list. */
export function isOriginAllowed(origin: string | null, allowedOrigins: string[]): boolean {
	if (!origin) return false
	return allowedOrigins.includes(origin)
}

/** Reads and validates the API environment. Throws ConfigError on the first problem. */
export function validateApiConfig(environment: Record<string, string | undefined>): ApiConfig {
	const databaseUrl = environment.API_DATABASE_URL
	if (!databaseUrl) throw new ConfigError('Missing required environment variable: API_DATABASE_URL')

	const rawPort = environment.API_PORT
	const port = rawPort === undefined || rawPort === '' ? DEFAULT_PORT : Number(rawPort)
	if (!Number.isInteger(port) || port < 1 || port > 65535) {
		throw new ConfigError(`API_PORT must be an integer between 1 and 65535, received "${rawPort}"`)
	}

	const rawOrigins = environment.API_CORS_ORIGINS
	const corsOrigins = rawOrigins
		? rawOrigins
				.split(',')
				.map((item) => item.trim())
				.filter((item) => item.length > 0)
		: DEFAULT_CORS_ORIGINS

	return { databaseUrl, port, corsOrigins }
}
