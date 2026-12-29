import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { CreateAgentKeyBodySchema } from '../../src/modules/agent-keys/model'
import {
	AgentKeysService,
	buildPermissionsForScope,
	enforceAgentKeyCreateRateLimit,
	toAgentKeySummary,
} from '../../src/modules/agent-keys/service'
import { createAuth } from '../../src/utils/auth'
import { TooManyRequestsError } from '../../src/utils/errors'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

const dummyDb = {} as unknown as Db
const dummyProvider: DbProvider = async () => ({
	db: dummyDb,
	release: async () => {},
})

function buildAppWithActor(actor: ActorContext) {
	return createApp(dummyProvider, {
		authConfig: dummyAuthConfig,
		corsOrigins: ['http://localhost:3000'],
		resolveActorOverride: async () => actor,
	})
}

function createFakeRateLimitDb() {
	const store = new Map<string, { id: string; key: string; count: number; lastRequest: number }>()
	return {
		store,
		db: {
			insert: () => ({
				values: (values: { id: string; key: string; count: number; lastRequest: number }) => ({
					onConflictDoUpdate: (options: {
						set: { count: unknown; lastRequest: unknown }
					}) => ({
						returning: async () => {
							const existing = store.get(values.key)
							if (!existing) {
								store.set(values.key, { ...values })
								return [{ count: values.count, lastRequest: values.lastRequest }]
							}
							const windowElapsed = values.lastRequest - existing.lastRequest >= 60_000
							const nextCount = windowElapsed ? 1 : existing.count + 1
							const nextLastRequest = windowElapsed ? values.lastRequest : existing.lastRequest
							const updated = {
								...existing,
								count: nextCount,
								lastRequest: nextLastRequest,
							}
							store.set(values.key, updated)
							void options
							return [{ count: updated.count, lastRequest: updated.lastRequest }]
						},
					}),
				}),
			}),
		} as unknown as Db,
	}
}

describe('agent-keys helpers', () => {
	it('builds least-privilege read_only and read_write permissions', () => {
		expect(buildPermissionsForScope('read_only')).toEqual({
			projects: ['read'],
			tasks: ['read'],
			notes: ['read'],
		})
		expect(buildPermissionsForScope('read_write')).toEqual({
			projects: ['read'],
			tasks: ['read', 'write'],
			notes: ['read', 'write'],
		})
	})

	it('maps AgentKeySummary accurately from metadata.project_ids', () => {
		const projectId = '11111111-1111-4111-8111-111111111111'
		const now = new Date('2026-12-29T00:00:00.000Z')
		const summary = toAgentKeySummary({
			id: 'key_1',
			name: 'Claude Desktop',
			start: 'not_abcd',
			enabled: true,
			createdAt: now,
			expiresAt: null,
			permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
			metadata: { project_ids: [projectId] },
		})
		expect(summary).toEqual({
			id: 'key_1',
			name: 'Claude Desktop',
			start: 'not_abcd',
			scope: 'read_write',
			project_ids: [projectId],
			enabled: true,
			created_at: now.toISOString(),
			expires_at: null,
		})
	})

	it('rejects empty project_ids arrays while allowing null or omitted', () => {
		expect(
			CreateAgentKeyBodySchema.safeParse({
				name: 'Scoped',
				scope: 'read_write',
				project_ids: [],
			}).success,
		).toBe(false)
		expect(
			CreateAgentKeyBodySchema.safeParse({
				name: 'All projects',
				scope: 'read_only',
				project_ids: null,
			}).success,
		).toBe(true)
		expect(
			CreateAgentKeyBodySchema.safeParse({
				name: 'Omitted',
				scope: 'read_only',
			}).success,
		).toBe(true)
	})
})

describe('auth hooks.before metadata protection', () => {
	it('blocks client HTTP metadata on /api-key/create while allowing server-side calls', async () => {
		const auth = createAuth(dummyDb, dummyAuthConfig, ['http://localhost:3000'])
		const beforeHook = auth.options.hooks?.before as unknown as (
			context: Record<string, unknown>,
		) => Promise<void>
		expect(typeof beforeHook).toBe('function')

		await expect(
			beforeHook({
				path: '/api-key/create',
				body: { metadata: { project_ids: ['11111111-1111-4111-8111-111111111111'] } },
				request: new Request('http://localhost:3001/api/auth/api-key/create', { method: 'POST' }),
			}),
		).rejects.toThrow('API key metadata cannot be modified directly')

		await expect(
			beforeHook({
				path: '/api-key/update',
				body: { metadata: { project_ids: null } },
				headers: new Headers(),
			}),
		).rejects.toThrow('API key metadata cannot be modified directly')

		await expect(
			beforeHook({
				path: '/api-key/create',
				body: { metadata: { project_ids: ['11111111-1111-4111-8111-111111111111'] } },
			}),
		).resolves.toBeUndefined()
	})
})

describe('enforceAgentKeyCreateRateLimit', () => {
	it('allows 5 requests per 60s window, throws TooManyRequestsError on the 6th, and resets after window', async () => {
		const { db } = createFakeRateLimitDb()
		const startTime = new Date('2026-12-29T10:00:00.000Z')

		for (let attempt = 0; attempt < 5; attempt += 1) {
			await enforceAgentKeyCreateRateLimit(db, 'user-1', startTime)
		}

		let caught: unknown
		try {
			await enforceAgentKeyCreateRateLimit(db, 'user-1', new Date(startTime.getTime() + 10_000))
		} catch (error) {
			caught = error
		}
		expect(caught).toBeInstanceOf(TooManyRequestsError)
		expect((caught as TooManyRequestsError).retryAfterSeconds).toBe(50)

		await expect(
			enforceAgentKeyCreateRateLimit(db, 'user-1', new Date(startTime.getTime() + 60_000)),
		).resolves.toBeUndefined()
	})
})

describe('agent-keys HTTP route authorization', () => {
	const agentActor: ActorContext = {
		userId: 'user-1',
		kind: 'agent',
		apiKeyId: 'key-1',
		label: 'agent',
		permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
	}

	it('rejects agent API keys on GET, POST, and DELETE /agent-keys with 403', async () => {
		const app = buildAppWithActor(agentActor)

		const listResponse = await app.handle(new Request('http://localhost/agent-keys'))
		expect(listResponse.status).toBe(403)

		const createResponse = await app.handle(
			new Request('http://localhost/agent-keys', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Escalated', scope: 'read_write' }),
			}),
		)
		expect(createResponse.status).toBe(403)

		const deleteResponse = await app.handle(
			new Request('http://localhost/agent-keys/key-1', { method: 'DELETE' }),
		)
		expect(deleteResponse.status).toBe(403)
	})

	it('rejects invalid request bodies on POST /agent-keys with 422', async () => {
		const humanActor: ActorContext = {
			userId: 'user-1',
			kind: 'human',
			apiKeyId: null,
			label: null,
		}
		const app = buildAppWithActor(humanActor)

		const invalidResponse = await app.handle(
			new Request('http://localhost/agent-keys', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: '', scope: 'invalid' }),
			}),
		)
		expect(invalidResponse.status).toBe(422)

		const emptyProjectsResponse = await app.handle(
			new Request('http://localhost/agent-keys', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Scoped', scope: 'read_write', project_ids: [] }),
			}),
		)
		expect(emptyProjectsResponse.status).toBe(422)
	})

	it('exposes list, create, and revoke methods on AgentKeysService', () => {
		expect(typeof AgentKeysService.list).toBe('function')
		expect(typeof AgentKeysService.create).toBe('function')
		expect(typeof AgentKeysService.revoke).toBe('function')
	})
})
