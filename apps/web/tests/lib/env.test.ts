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

	it('throws WebEnvError for non-http schemes or invalid urls', () => {
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'javascript:alert(1)' })).toThrow(WebEnvError)
		expect(() => readWebEnv({ PUBLIC_WEB_API_URL: 'not-a-url' })).toThrow(WebEnvError)
	})
})
