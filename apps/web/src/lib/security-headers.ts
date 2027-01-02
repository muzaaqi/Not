export const WEB_SECURITY_HEADERS = {
	'x-frame-options': 'DENY',
	'x-content-type-options': 'nosniff',
	'referrer-policy': 'strict-origin-when-cross-origin',
} as const

export function applyWebSecurityHeaders(headers: Headers): void {
	for (const [headerName, headerValue] of Object.entries(WEB_SECURITY_HEADERS)) {
		headers.set(headerName, headerValue)
	}
}

export function withWebSecurityHeaders(response: Response): Response {
	const headers = new Headers(response.headers)
	applyWebSecurityHeaders(headers)
	return new Response(response.body, {
		status: response.status,
		statusText: response.statusText,
		headers,
	})
}
