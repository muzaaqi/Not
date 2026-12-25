export class ConfigError extends Error {}

export type AuthConfig = {
	secret: string
	baseUrl: string
	googleClientId: string
	googleClientSecret: string
}

export type ApiConfig = {
	databaseUrl: string
	port: number
	corsOrigins: string[]
	auth: AuthConfig
}

const DEFAULT_PORT = 3001
const DEFAULT_CORS_ORIGINS = ['http://localhost:3000']
const AUTH_ENV_KEYS = [
	'API_BETTER_AUTH_SECRET',
	'API_BETTER_AUTH_URL',
	'API_GOOGLE_CLIENT_ID',
	'API_GOOGLE_CLIENT_SECRET',
] as const

function requireEnv(environment: Record<string, string | undefined>, name: string): string {
	const value = environment[name]
	if (!value) throw new ConfigError(`Missing required environment variable: ${name}`)
	return value
}

export function isOriginAllowed(origin: string | null, allowedOrigins: string[]): boolean {
	if (!origin) return false
	return allowedOrigins.includes(origin)
}

export function readAuthConfig(environment: Record<string, string | undefined>): AuthConfig | undefined {
	const hasAny = AUTH_ENV_KEYS.some((key) => Boolean(environment[key]))
	if (!hasAny) return undefined
	return {
		secret: requireEnv(environment, 'API_BETTER_AUTH_SECRET'),
		baseUrl: requireEnv(environment, 'API_BETTER_AUTH_URL'),
		googleClientId: requireEnv(environment, 'API_GOOGLE_CLIENT_ID'),
		googleClientSecret: requireEnv(environment, 'API_GOOGLE_CLIENT_SECRET'),
	}
}

export function validateApiConfig(environment: Record<string, string | undefined>): ApiConfig {
	const databaseUrl = requireEnv(environment, 'API_DATABASE_URL')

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

	const auth: AuthConfig = {
		secret: requireEnv(environment, 'API_BETTER_AUTH_SECRET'),
		baseUrl: requireEnv(environment, 'API_BETTER_AUTH_URL'),
		googleClientId: requireEnv(environment, 'API_GOOGLE_CLIENT_ID'),
		googleClientSecret: requireEnv(environment, 'API_GOOGLE_CLIENT_SECRET'),
	}

	return { databaseUrl, port, corsOrigins, auth }
}
