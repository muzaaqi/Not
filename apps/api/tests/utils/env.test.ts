import { describe, expect, it } from 'bun:test'
import { ConfigError, isOriginAllowed, validateApiConfig } from '../../src/utils/env'

describe('validateApiConfig', () => {
	it('fails fast and names the missing variable', () => {
		expect(() => validateApiConfig({})).toThrow(ConfigError)
		expect(() => validateApiConfig({})).toThrow('API_DATABASE_URL')
	})

	it('returns the database url, default port 3001, and default CORS origin', () => {
		const config = validateApiConfig({ API_DATABASE_URL: 'postgres://example' })
		expect(config).toEqual({
			databaseUrl: 'postgres://example',
			port: 3001,
			corsOrigins: ['http://localhost:3000'],
		})
	})

	it('rejects an invalid port', () => {
		expect(() => validateApiConfig({ API_DATABASE_URL: 'postgres://example', API_PORT: 'abc' })).toThrow(
			'API_PORT',
		)
	})

	it('parses comma-separated CORS origins', () => {
		const config = validateApiConfig({
			API_DATABASE_URL: 'postgres://example',
			API_CORS_ORIGINS: 'https://not.muzone.my.id, http://localhost:3000 ',
		})
		expect(config.corsOrigins).toEqual(['https://not.muzone.my.id', 'http://localhost:3000'])
		expect(isOriginAllowed('https://not.muzone.my.id', config.corsOrigins)).toBe(true)
		expect(isOriginAllowed('https://evil.example', config.corsOrigins)).toBe(false)
		expect(isOriginAllowed(null, config.corsOrigins)).toBe(false)
	})
})
