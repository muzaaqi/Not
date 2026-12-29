import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { DeleteAccountBodySchema } from '../../src/modules/account/model'
import {
	AccountService,
	buildAccountRateLimitKeys,
	enforceAccountRateLimit,
} from '../../src/modules/account/service'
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

describe('DeleteAccountBodySchema', () => {
	it('accepts exact DELETE MY ACCOUNT confirmation and rejects anything else', () => {
		expect(DeleteAccountBodySchema.safeParse({ confirm: 'DELETE MY ACCOUNT' }).success).toBe(true)
		expect(DeleteAccountBodySchema.safeParse({ confirm: 'delete my account' }).success).toBe(false)
		expect(DeleteAccountBodySchema.safeParse({ confirm: '' }).success).toBe(false)
	})
})

describe('enforceAccountRateLimit', () => {
	it('allows 3 requests per 15-minute window and throws TooManyRequestsError on the 4th', async () => {
		const store = new Map<string, { count: number; lastRequest: number }>()
		const fakeRateLimitDb = {
			insert: () => ({
				values: (values: { key: string; count: number; lastRequest: number }) => ({
					onConflictDoUpdate: () => ({
						returning: async () => {
							const existing = store.get(values.key)
							if (!existing) {
								store.set(values.key, { count: 1, lastRequest: values.lastRequest })
								return [{ count: 1, lastRequest: values.lastRequest }]
							}
							const windowElapsed = values.lastRequest - existing.lastRequest >= 15 * 60_000
							const next = {
								count: windowElapsed ? 1 : existing.count + 1,
								lastRequest: windowElapsed ? values.lastRequest : existing.lastRequest,
							}
							store.set(values.key, next)
							return [next]
						},
					}),
				}),
			}),
		} as unknown as Db

		const start = new Date('2026-12-29T12:00:00.000Z')
		await enforceAccountRateLimit(fakeRateLimitDb, 'user-1', 'export', start)
		await enforceAccountRateLimit(fakeRateLimitDb, 'user-1', 'export', start)
		await enforceAccountRateLimit(fakeRateLimitDb, 'user-1', 'export', start)

		await expect(enforceAccountRateLimit(fakeRateLimitDb, 'user-1', 'export', start)).rejects.toBeInstanceOf(
			TooManyRequestsError,
		)
	})
})

describe('account HTTP routes authorization and validation', () => {
	const agentActor: ActorContext = {
		userId: 'user-1',
		kind: 'agent',
		apiKeyId: 'key-1',
		label: 'agent',
		permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
	}
	const humanActor: ActorContext = {
		userId: 'user-1',
		kind: 'human',
		apiKeyId: null,
		label: null,
	}

	it('rejects agent API keys on GET /account/export and DELETE /account with 403', async () => {
		const app = buildAppWithActor(agentActor)

		const exportResponse = await app.handle(new Request('http://localhost/account/export'))
		expect(exportResponse.status).toBe(403)

		const deleteResponse = await app.handle(
			new Request('http://localhost/account', {
				method: 'DELETE',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ confirm: 'DELETE MY ACCOUNT' }),
			}),
		)
		expect(deleteResponse.status).toBe(403)
	})

	it('rejects DELETE /account with wrong confirmation text with 422', async () => {
		const app = buildAppWithActor(humanActor)
		const response = await app.handle(
			new Request('http://localhost/account', {
				method: 'DELETE',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ confirm: 'nope' }),
			}),
		)
		expect(response.status).toBe(422)
	})

	it('builds exact rate_limits deletion keys without wildcards', () => {
		expect(buildAccountRateLimitKeys('user-1')).toEqual([
			'account:export:user-1',
			'account:delete:user-1',
			'agent-keys:create:user-1',
		])
		expect(typeof AccountService.exportZip).toBe('function')
		expect(typeof AccountService.deleteAccount).toBe('function')
	})
})
