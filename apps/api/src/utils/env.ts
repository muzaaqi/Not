export class ConfigError extends Error {}

export type AuthConfig = {
	secret: string
	baseUrl: string
	googleClientId: string
	googleClientSecret: string
}

export type FcmConfig = {
	projectId: string
	clientEmail: string
	privateKey: string
}

export type ApiConfig = {
	databaseUrl: string
	port: number
	corsOrigins: string[]
	auth: AuthConfig
}

const DEFAULT_PORT = 3001
const DEFAULT_DEV_CORS_ORIGINS = ['http://localhost:3000']
const MIN_AUTH_SECRET_LENGTH = 32
const AUTH_ENV_KEYS = [
	'API_BETTER_AUTH_SECRET',
	'API_BETTER_AUTH_URL',
	'API_GOOGLE_CLIENT_ID',
	'API_GOOGLE_CLIENT_SECRET',
] as const

const FCM_ENV_KEYS = ['API_FCM_PROJECT_ID', 'API_FCM_CLIENT_EMAIL', 'API_FCM_PRIVATE_KEY'] as const

function requireEnv(environment: Record<string, string | undefined>, name: string): string {
	const value = environment[name]
	if (!value) throw new ConfigError(`Missing required environment variable: ${name}`)
	return value
}

function readRequiredAuthConfig(environment: Record<string, string | undefined>): AuthConfig {
	const secret = requireEnv(environment, 'API_BETTER_AUTH_SECRET')
	if (secret.length < MIN_AUTH_SECRET_LENGTH) {
		throw new ConfigError(`API_BETTER_AUTH_SECRET must be at least ${MIN_AUTH_SECRET_LENGTH} characters long`)
	}
	return {
		secret,
		baseUrl: requireEnv(environment, 'API_BETTER_AUTH_URL'),
		googleClientId: requireEnv(environment, 'API_GOOGLE_CLIENT_ID'),
		googleClientSecret: requireEnv(environment, 'API_GOOGLE_CLIENT_SECRET'),
	}
}

function validateCorsOrigin(origin: string): string {
	if (origin.includes('*') || origin.includes('?')) {
		throw new ConfigError(`API_CORS_ORIGINS must not contain wildcards, received "${origin}"`)
	}
	let parsed: URL
	try {
		parsed = new URL(origin)
	} catch {
		throw new ConfigError(`API_CORS_ORIGINS contains an invalid origin URL: "${origin}"`)
	}
	if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
		throw new ConfigError(`API_CORS_ORIGINS must use http or https, received "${origin}"`)
	}
	if (parsed.origin !== origin) {
		throw new ConfigError(
			`API_CORS_ORIGINS entries must be exact origins without paths or trailing slashes, received "${origin}"`,
		)
	}
	return origin
}

export function parseCorsOrigins(
	rawOrigins: string | undefined,
	options: { allowDefaultLocalhost?: boolean } = {},
): string[] {
	if (!rawOrigins || rawOrigins.trim().length === 0) {
		return options.allowDefaultLocalhost ? DEFAULT_DEV_CORS_ORIGINS : []
	}
	return rawOrigins
		.split(',')
		.map((item) => item.trim())
		.filter((item) => item.length > 0)
		.map(validateCorsOrigin)
}

export function isOriginAllowed(origin: string | null, allowedOrigins: string[]): boolean {
	if (!origin) return false
	return allowedOrigins.includes(origin)
}

export function readAuthConfig(environment: Record<string, string | undefined>): AuthConfig | undefined {
	const hasAny = AUTH_ENV_KEYS.some((key) => Boolean(environment[key]))
	if (!hasAny) return undefined
	return readRequiredAuthConfig(environment)
}

export function readFcmConfig(environment: Record<string, string | undefined>): FcmConfig | undefined {
	const hasAny = FCM_ENV_KEYS.some((key) => Boolean(environment[key]))
	if (!hasAny) return undefined
	const projectId = requireEnv(environment, 'API_FCM_PROJECT_ID').trim()
	const clientEmail = requireEnv(environment, 'API_FCM_CLIENT_EMAIL').trim()
	const rawPrivateKey = requireEnv(environment, 'API_FCM_PRIVATE_KEY').trim()
	const privateKey = rawPrivateKey.replace(/\\n/g, '\n')
	if (!projectId || !clientEmail || !privateKey) {
		throw new ConfigError(
			'API_FCM_PROJECT_ID, API_FCM_CLIENT_EMAIL, and API_FCM_PRIVATE_KEY must be non-empty',
		)
	}
	return { projectId, clientEmail, privateKey }
}

export function validateApiConfig(environment: Record<string, string | undefined>): ApiConfig {
	const databaseUrl = requireEnv(environment, 'API_DATABASE_URL')

	const rawPort = environment.API_PORT
	const port = rawPort === undefined || rawPort === '' ? DEFAULT_PORT : Number(rawPort)
	if (!Number.isInteger(port) || port < 1 || port > 65535) {
		throw new ConfigError(`API_PORT must be an integer between 1 and 65535, received "${rawPort}"`)
	}

	const corsOrigins = parseCorsOrigins(environment.API_CORS_ORIGINS, {
		allowDefaultLocalhost: environment.NODE_ENV !== 'production',
	})

	const auth = readRequiredAuthConfig(environment)

	return { databaseUrl, port, corsOrigins, auth }
}
