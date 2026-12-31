import { describe, expect, it } from 'bun:test'
import {
	ConfigError,
	isOriginAllowed,
	parseCorsOrigins,
	readAuthConfig,
	readFcmConfig,
	validateApiConfig,
} from '../../src/utils/env'

const validAuthEnv = {
	API_BETTER_AUTH_SECRET: 'test-secret-value-at-least-32-chars',
	API_BETTER_AUTH_URL: 'http://localhost:3001',
	API_GOOGLE_CLIENT_ID: 'google-client-id',
	API_GOOGLE_CLIENT_SECRET: 'google-client-secret',
}

describe('validateApiConfig', () => {
	it('fails fast and names the missing database url', () => {
		expect(() => validateApiConfig({ ...validAuthEnv })).toThrow(ConfigError)
		expect(() => validateApiConfig({ ...validAuthEnv })).toThrow('API_DATABASE_URL')
	})

	it('fails fast when any required auth env var is missing', () => {
		for (const key of Object.keys(validAuthEnv)) {
			const incomplete: Record<string, string | undefined> = {
				API_DATABASE_URL: 'postgres://example',
				...validAuthEnv,
				[key]: undefined,
			}
			expect(() => validateApiConfig(incomplete)).toThrow(ConfigError)
			expect(() => validateApiConfig(incomplete)).toThrow(key)
		}
	})

	it('returns the database url, default port 3001, default CORS origin, and auth config', () => {
		const config = validateApiConfig({
			API_DATABASE_URL: 'postgres://example',
			...validAuthEnv,
		})
		expect(config).toEqual({
			databaseUrl: 'postgres://example',
			port: 3001,
			corsOrigins: ['http://localhost:3000'],
			auth: {
				secret: validAuthEnv.API_BETTER_AUTH_SECRET,
				baseUrl: validAuthEnv.API_BETTER_AUTH_URL,
				googleClientId: validAuthEnv.API_GOOGLE_CLIENT_ID,
				googleClientSecret: validAuthEnv.API_GOOGLE_CLIENT_SECRET,
			},
		})
	})

	it('rejects an invalid port', () => {
		expect(() =>
			validateApiConfig({
				API_DATABASE_URL: 'postgres://example',
				API_PORT: 'abc',
				...validAuthEnv,
			}),
		).toThrow('API_PORT')
	})

	it('parses comma-separated CORS origins', () => {
		const config = validateApiConfig({
			API_DATABASE_URL: 'postgres://example',
			API_CORS_ORIGINS: 'https://not.muzone.my.id, http://localhost:3000 ',
			...validAuthEnv,
		})
		expect(config.corsOrigins).toEqual(['https://not.muzone.my.id', 'http://localhost:3000'])
		expect(isOriginAllowed('https://not.muzone.my.id', config.corsOrigins)).toBe(true)
		expect(isOriginAllowed('https://evil.example', config.corsOrigins)).toBe(false)
		expect(isOriginAllowed(null, config.corsOrigins)).toBe(false)
	})

	it('readAuthConfig returns undefined when no auth env vars are configured', () => {
		expect(readAuthConfig({})).toBeUndefined()
	})

	it('readAuthConfig throws when auth env vars are partially configured', () => {
		expect(() => readAuthConfig({ API_BETTER_AUTH_SECRET: 'only-one' })).toThrow(ConfigError)
	})

	it('rejects secrets shorter than 32 characters', () => {
		expect(() =>
			validateApiConfig({
				API_DATABASE_URL: 'postgres://example',
				...validAuthEnv,
				API_BETTER_AUTH_SECRET: 'too-short-secret',
			}),
		).toThrow('API_BETTER_AUTH_SECRET')
		expect(() =>
			readAuthConfig({
				...validAuthEnv,
				API_BETTER_AUTH_SECRET: 'too-short-secret',
			}),
		).toThrow('API_BETTER_AUTH_SECRET')
	})

	it('omits default localhost CORS origin in production', () => {
		const config = validateApiConfig({
			API_DATABASE_URL: 'postgres://example',
			NODE_ENV: 'production',
			...validAuthEnv,
		})
		expect(config.corsOrigins).toEqual([])
		expect(parseCorsOrigins(undefined, { allowDefaultLocalhost: false })).toEqual([])
	})

	it('rejects wildcard, non-http, path, and trailing-slash CORS origins', () => {
		for (const invalidOrigin of [
			'https://*.muzone.my.id',
			'https://app.example.com/path',
			'https://app.example.com/',
			'ftp://app.example.com',
			'not-a-url',
		]) {
			expect(() => parseCorsOrigins(invalidOrigin)).toThrow(ConfigError)
		}
	})

	it('readFcmConfig returns undefined when unset, rejects partial config, and normalizes escaped newlines', () => {
		expect(readFcmConfig({})).toBeUndefined()
		expect(() => readFcmConfig({ API_FCM_PROJECT_ID: 'not-app' })).toThrow(ConfigError)
		expect(
			readFcmConfig({
				API_FCM_PROJECT_ID: 'not-app',
				API_FCM_CLIENT_EMAIL: 'fcm@not-app.iam.gserviceaccount.com',
				API_FCM_PRIVATE_KEY: '-----BEGIN PRIVATE KEY-----\\nabc\\n-----END PRIVATE KEY-----\\n',
			}),
		).toEqual({
			projectId: 'not-app',
			clientEmail: 'fcm@not-app.iam.gserviceaccount.com',
			privateKey: '-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----\n',
		})
	})
})
