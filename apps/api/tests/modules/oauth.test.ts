import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'https://api.not.muzone.my.id',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

function makeDummyDbProvider(): DbProvider {
	const db = {
		select: () => ({
			from: () => ({
				where: () => ({
					limit: async () => [],
				}),
			}),
		}),
	} as unknown as Db
	return async () => ({
		db,
		release: async () => {},
	})
}

describe('OAuth discovery endpoints', () => {
	it('serves /.well-known/oauth-authorization-server with S256 and required endpoints', async () => {
		const app = createApp(makeDummyDbProvider(), { authConfig: dummyAuthConfig })
		const response = await app.handle(
			new Request('https://api.not.muzone.my.id/.well-known/oauth-authorization-server'),
		)

		expect(response.status).toBe(200)
		expect(response.headers.get('access-control-allow-origin')).toBe('*')
		expect(response.headers.get('x-content-type-options')).toBe('nosniff')
		const body = (await response.json()) as Record<string, unknown>
		expect(body.issuer).toBe('https://api.not.muzone.my.id/api/auth')
		expect(typeof body.authorization_endpoint).toBe('string')
		expect(typeof body.token_endpoint).toBe('string')
		expect(typeof body.registration_endpoint).toBe('string')
		expect(body.code_challenge_methods_supported).toContain('S256')
	})

	it('serves /.well-known/oauth-protected-resource and /mcp path variant', async () => {
		const app = createApp(makeDummyDbProvider(), { authConfig: dummyAuthConfig })
		for (const path of [
			'/.well-known/oauth-protected-resource',
			'/.well-known/oauth-protected-resource/mcp',
		]) {
			const response = await app.handle(new Request(`https://api.not.muzone.my.id${path}`))
			expect(response.status).toBe(200)
			expect(response.headers.get('access-control-allow-origin')).toBe('*')
			const body = (await response.json()) as Record<string, unknown>
			expect(body.resource).toBe('https://api.not.muzone.my.id/mcp')
			expect(body.authorization_servers).toEqual(['https://api.not.muzone.my.id/api/auth'])
		}
	})
})
