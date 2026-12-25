/**
 * Standard HTTP security headers (AGENTS.md rule 40).
 * Omits COOP/COEP same-origin headers so cross-origin Google OAuth and API flows stay functional.
 *
 * Used in: src/app.ts
 */
export const SECURITY_HEADERS = {
	'x-frame-options': 'DENY',
	'x-content-type-options': 'nosniff',
	'referrer-policy': 'strict-origin-when-cross-origin',
} as const

export function applySecurityHeaders(headers: Record<string, string | number | string[] | undefined>): void {
	for (const [headerName, headerValue] of Object.entries(SECURITY_HEADERS)) {
		headers[headerName] = headerValue
	}
}
