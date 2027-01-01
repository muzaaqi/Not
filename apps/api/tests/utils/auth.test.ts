import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import { createAuth, isAllowedRedirectUri } from '../../src/utils/auth'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

const throwingDb = {
	select: () => {
		throw new Error('Should not query DB before hook guard')
	},
	insert: () => {
		throw new Error('Should not insert into DB before hook guard')
	},
	update: () => {
		throw new Error('Should not update DB before hook guard')
	},
	delete: () => {
		throw new Error('Should not delete from DB before hook guard')
	},
} as unknown as Db

describe('createAuth API key hooks', () => {
	it('rejects expiresIn: null on POST /api/auth/api-key/update with 400 without touching DB', async () => {
		const auth = createAuth(throwingDb, dummyAuthConfig, ['http://localhost:3001'])
		const response = await auth.handler(
			new Request('http://localhost:3001/api/auth/api-key/update', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({ keyId: 'key-1', expiresIn: null }),
			}),
		)
		expect(response.status).toBe(400)
	})

	it('rejects non-not_ prefix on POST /api/auth/api-key/create with 400 without touching DB', async () => {
		const auth = createAuth(throwingDb, dummyAuthConfig, ['http://localhost:3001'])
		const response = await auth.handler(
			new Request('http://localhost:3001/api/auth/api-key/create', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({ name: 'agent', prefix: 'evil_' }),
			}),
		)
		expect(response.status).toBe(400)
	})

	it('allows prefix not_ on POST /api/auth/api-key/create past the hook guard', async () => {
		const auth = createAuth(throwingDb, dummyAuthConfig, ['http://localhost:3001'])
		const response = await auth.handler(
			new Request('http://localhost:3001/api/auth/api-key/create', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({ name: 'agent', prefix: 'not_' }),
			}),
		)
		expect(response.status).toBe(401)
	})

	it('exposes OAuth server config and disables POST /api/auth/token', async () => {
		const auth = createAuth(throwingDb, dummyAuthConfig, ['http://localhost:3001'])
		expect(typeof auth.api.getOAuthServerConfig).toBe('function')

		const response = await auth.handler(
			new Request('http://localhost:3001/api/auth/token', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
			}),
		)
		expect(response.status).toBe(404)
	})
})

describe('OAuth dynamic client registration hardening', () => {
	it('validates redirect URIs strictly', () => {
		expect(isAllowedRedirectUri('https://claude.ai/api/mcp/auth_callback')).toBe(true)
		expect(isAllowedRedirectUri('http://localhost:8123/cb')).toBe(true)
		expect(isAllowedRedirectUri('http://127.0.0.1:8123/cb')).toBe(true)
		expect(isAllowedRedirectUri('http://[::1]:8123/cb')).toBe(true)

		expect(isAllowedRedirectUri('http://evil.example/cb')).toBe(false)
		expect(isAllowedRedirectUri('javascript:alert(1)')).toBe(false)
		expect(isAllowedRedirectUri('data:text/html,hi')).toBe(false)
		expect(isAllowedRedirectUri('https://user:pass@host.example/cb')).toBe(false)
		expect(isAllowedRedirectUri('https://host.example/cb#frag')).toBe(false)
		expect(isAllowedRedirectUri('not-a-url')).toBe(false)
	})

	it('rejects disallowed redirect_uris, non-public clients, and overlong client_name without touching DB', async () => {
		const auth = createAuth(throwingDb, dummyAuthConfig, ['http://localhost:3001'])

		const badUriResponse = await auth.handler(
			new Request('http://localhost:3001/api/auth/oauth2/register', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({
					client_name: 'BadClient',
					redirect_uris: ['http://evil.example/callback'],
					token_endpoint_auth_method: 'none',
				}),
			}),
		)
		expect(badUriResponse.status).toBe(400)

		const unsupportedAuthResponse = await auth.handler(
			new Request('http://localhost:3001/api/auth/oauth2/register', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({
					client_name: 'PrivateKeyClient',
					redirect_uris: ['https://claude.ai/api/mcp/auth_callback'],
					token_endpoint_auth_method: 'private_key_jwt',
				}),
			}),
		)
		expect(unsupportedAuthResponse.status).toBe(400)

		const longNameResponse = await auth.handler(
			new Request('http://localhost:3001/api/auth/oauth2/register', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({
					client_name: 'a'.repeat(121),
					redirect_uris: ['https://claude.ai/api/mcp/auth_callback'],
					token_endpoint_auth_method: 'none',
				}),
			}),
		)
		expect(longNameResponse.status).toBe(400)
	})
})
