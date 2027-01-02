import { createAuthClient } from 'better-auth/react'
import { getWebApiUrl } from './env'

const DEFAULT_REDIRECT_PATH = '/app'
const DUMMY_ORIGIN = 'https://not.invalid'

export function sanitizeRedirectPath(
	raw: string | undefined,
	fallback: string = DEFAULT_REDIRECT_PATH,
): string {
	if (!raw) return fallback
	const trimmed = raw.trim()
	if (trimmed.length === 0) return fallback
	if (!trimmed.startsWith('/') || trimmed.startsWith('//') || trimmed.includes('\\')) {
		return fallback
	}
	try {
		const parsed = new URL(trimmed, DUMMY_ORIGIN)
		if (parsed.origin !== DUMMY_ORIGIN) {
			return fallback
		}
		return `${parsed.pathname}${parsed.search}${parsed.hash}`
	} catch {
		return fallback
	}
}

export function buildAuthCallbackUrl(origin: string, redirectTo?: string): string {
	const safePath = sanitizeRedirectPath(redirectTo, DEFAULT_REDIRECT_PATH)
	return new URL(safePath, origin).toString()
}

function createNotAuthClient() {
	return createAuthClient({
		baseURL: getWebApiUrl(),
		fetchOptions: {
			credentials: 'include',
		},
	})
}

export type NotAuthClient = ReturnType<typeof createNotAuthClient>

let cachedAuthClient: NotAuthClient | undefined

export function getAuthClient(): NotAuthClient {
	if (!cachedAuthClient) {
		cachedAuthClient = createNotAuthClient()
	}
	return cachedAuthClient
}
