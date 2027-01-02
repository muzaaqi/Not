import { describe, expect, it } from 'bun:test'
import { readWebEnv, WebEnvError } from '../../src/lib/env'

describe('readWebEnv', () => {
	it('returns normalized apiUrl without trailing slashes', () => {
		const env = readWebEnv({ PUBLIC_WEB_API_URL: 'https://api.not.muzone.my.id///' })
		expect(env.apiUrl).toBe('https://api.not.muzone.my.id')
	})

	it('accepts localhost http url for development', () => {
		const env = readWebEnv({ PUBLIC_WEB_API_URL: 'http://localhost:3001' })
		expect(env.apiUrl).toBe('http://localhost:3001')
	})

	it('throws WebEnvError when PUBLIC_WEB_API_URL is missing or blank', () => {
		expect(() => readWebEnv({})).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: '   ' })).toThrow(WebEnvError)
	})

	it('throws WebEnvError for non-http schemes or invalid urls without echoing raw input', () => {
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'javascript:alert(1)' })).toThrow(WebEnvError)
		try {
			readWebEnv({ PUBLIC_WEB_API_URL: 'not-a-valid-secret-value' })
			expect.unreachable('expected WebEnvError')
		} catch (error) {
			expect(error).toBeInstanceOf(WebEnvError)
			expect((error as Error).message).not.toContain('not-a-valid-secret-value')
		}
	})

	it('rejects credentials, query strings, and hash fragments in PUBLIC_WEB_API_URL', () => {
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'https://user:pass@api.example.com' })).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'https://api.example.com?token=1' })).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'https://api.example.com#section' })).toThrow(WebEnvError)
	})
})
