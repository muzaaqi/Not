import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import { createAuth } from '../../src/utils/auth'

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
