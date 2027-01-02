export class WebEnvError extends Error {
	constructor(message: string) {
		super(message)
		this.name = 'WebEnvError'
	}
}

export type WebEnv = {
	apiUrl: string
}

function normalizeHttpUrl(rawValue: string): string {
	const trimmed = rawValue.trim()
	if (trimmed.length === 0) {
		throw new WebEnvError('PUBLIC_WEB_API_URL is required')
	}

	let parsed: URL
	try {
		parsed = new URL(trimmed)
	} catch {
		throw new WebEnvError('PUBLIC_WEB_API_URL is not a valid URL')
	}

	if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
		throw new WebEnvError('PUBLIC_WEB_API_URL must use http or https')
	}

	if (parsed.username || parsed.password || parsed.search || parsed.hash) {
		throw new WebEnvError('PUBLIC_WEB_API_URL must not include credentials, query strings, or hashes')
	}

	const normalizedPath = parsed.pathname.replace(/\/+$/, '')
	return `${parsed.origin}${normalizedPath}`
}

export function readWebEnv(
	source: Record<string, string | undefined> = import.meta.env as Record<string, string | undefined>,
): WebEnv {
	const rawApiUrl = source.PUBLIC_WEB_API_URL
	if (rawApiUrl === undefined) {
		throw new WebEnvError('Missing required environment variable: PUBLIC_WEB_API_URL')
	}
	return {
		apiUrl: normalizeHttpUrl(rawApiUrl),
	}
}

export function getWebApiUrl(): string {
	return readWebEnv().apiUrl
}
