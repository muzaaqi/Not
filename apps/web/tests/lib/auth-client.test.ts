import { describe, expect, it } from 'bun:test'
import { buildAuthCallbackUrl, sanitizeRedirectPath } from '../../src/lib/auth-client'

describe('sanitizeRedirectPath', () => {
	it('preserves safe relative application paths', () => {
		expect(sanitizeRedirectPath('/app/projects/abc-123')).toBe('/app/projects/abc-123')
		expect(sanitizeRedirectPath('/app/settings?tab=appearance')).toBe('/app/settings?tab=appearance')
	})

	it('rejects external, protocol-relative, and javascript redirects', () => {
		expect(sanitizeRedirectPath('https://evil.example/phish')).toBe('/app')
		expect(sanitizeRedirectPath('//evil.example/phish')).toBe('/app')
		expect(sanitizeRedirectPath('javascript:alert(1)')).toBe('/app')
		expect(sanitizeRedirectPath('/\\evil.example')).toBe('/app')
		expect(sanitizeRedirectPath(undefined)).toBe('/app')
		expect(sanitizeRedirectPath('')).toBe('/app')
	})
})

describe('buildAuthCallbackUrl', () => {
	it('combines origin with sanitized relative path', () => {
		expect(buildAuthCallbackUrl('https://not.muzone.my.id', '/app/projects/p1')).toBe(
			'https://not.muzone.my.id/app/projects/p1',
		)
		expect(buildAuthCallbackUrl('https://not.muzone.my.id', 'https://evil.example')).toBe(
			'https://not.muzone.my.id/app',
		)
	})
})
