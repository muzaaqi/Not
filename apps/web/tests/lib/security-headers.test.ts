import { describe, expect, it } from 'bun:test'
import { applyWebSecurityHeaders, WEB_SECURITY_HEADERS } from '../../src/lib/security-headers'

describe('applyWebSecurityHeaders', () => {
	it('sets required security headers and preserves existing headers', () => {
		const headers = new Headers({ 'content-type': 'text/html; charset=utf-8' })
		applyWebSecurityHeaders(headers)

		expect(headers.get('x-frame-options')).toBe('DENY')
		expect(headers.get('x-content-type-options')).toBe('nosniff')
		expect(headers.get('referrer-policy')).toBe('strict-origin-when-cross-origin')
		expect(headers.get('content-type')).toBe('text/html; charset=utf-8')
	})

	it('does not set COOP or COEP headers that break Google OAuth', () => {
		const headers = new Headers()
		applyWebSecurityHeaders(headers)

		expect(headers.get('cross-origin-opener-policy')).toBeNull()
		expect(headers.get('cross-origin-embedder-policy')).toBeNull()
		expect(Object.keys(WEB_SECURITY_HEADERS)).toEqual([
			'x-frame-options',
			'x-content-type-options',
			'referrer-policy',
		])
	})
})
