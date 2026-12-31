import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { RegisterPushTokenBodySchema, UnregisterPushTokenBodySchema } from '../../src/modules/devices/model'
import { DevicesService } from '../../src/modules/devices/service'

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

const VALID_TOKEN = 'fcm-device-token-1234567890-abcdef'

function buildAppWithActor(actor: ActorContext | null) {
	return createApp(dummyProvider, {
		authConfig: dummyAuthConfig,
		corsOrigins: ['http://localhost:3000'],
		resolveActorOverride: async () => actor,
	})
}

type FakeTokenRow = {
	id: string
	userId: string
	token: string
	platform: 'android'
	deletedAt: Date | null
	lastSeenAt: Date
	version: number
}

function createFakeDevicesDb(initialRows: FakeTokenRow[] = []) {
	const rows = [...initialRows]
	let idCounter = initialRows.length + 1
	let selectCount = 0

	const makeDb = () => ({
		transaction: async <Result>(work: (transaction: unknown) => Promise<Result>) => work(makeDb()),
		select: () => ({
			from: () => ({
				where: () => ({
					orderBy: async () => rows.filter((row) => row.deletedAt === null),
					limit: async () => {
						selectCount += 1
						return selectCount === 1 ? [] : rows.filter((row) => row.deletedAt === null)
					},
				}),
			}),
		}),
		insert: () => ({
			values: (values: { userId: string; token: string; platform: 'android'; lastSeenAt: Date }) => {
				rows.push({
					id: `row-${idCounter++}`,
					userId: values.userId,
					token: values.token,
					platform: values.platform,
					deletedAt: null,
					lastSeenAt: values.lastSeenAt,
					version: 1,
				})
				return {
					returning: async () => [rows[rows.length - 1]],
				}
			},
		}),
		update: () => ({
			set: (values: { deletedAt?: Date | null; lastSeenAt?: Date }) => ({
				where: async () => {
					for (const row of rows) {
						if (row.deletedAt === null && values.deletedAt !== undefined) {
							row.deletedAt = values.deletedAt
							row.version += 1
						}
					}
					return []
				},
			}),
		}),
	})

	return { db: makeDb() as unknown as Db, rows }
}

describe('devices schemas and authorization', () => {
	const agentActor: ActorContext = {
		userId: 'user-1',
		kind: 'agent',
		apiKeyId: 'key-1',
		label: 'Antigravity',
		permissions: { projects: ['read', 'write'], tasks: ['read', 'write'], notes: ['read', 'write'] },
	}
	const humanActor: ActorContext = {
		userId: 'user-1',
		kind: 'human',
		apiKeyId: null,
		label: null,
	}

	it('validates push token schemas', () => {
		expect(RegisterPushTokenBodySchema.parse({ token: ` ${VALID_TOKEN} ` })).toEqual({
			token: VALID_TOKEN,
			platform: 'android',
		})
		expect(RegisterPushTokenBodySchema.safeParse({ token: 'short' }).success).toBe(false)
		expect(UnregisterPushTokenBodySchema.safeParse({ token: '' }).success).toBe(false)
	})

	it('rejects unauthenticated requests with 401 and agent API keys with 403', async () => {
		const unauthApp = buildAppWithActor(null)
		expect(
			(
				await unauthApp.handle(
					new Request('http://localhost/devices/push-token', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ token: VALID_TOKEN, platform: 'android' }),
					}),
				)
			).status,
		).toBe(401)

		const agentApp = buildAppWithActor(agentActor)
		expect(
			(
				await agentApp.handle(
					new Request('http://localhost/devices/push-token', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ token: VALID_TOKEN, platform: 'android' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await agentApp.handle(
					new Request('http://localhost/devices/push-token', {
						method: 'DELETE',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ token: VALID_TOKEN }),
					}),
				)
			).status,
		).toBe(403)
	})

	it('rejects invalid token body with 422', async () => {
		const app = buildAppWithActor(humanActor)
		const response = await app.handle(
			new Request('http://localhost/devices/push-token', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ token: 'too-short', platform: 'android' }),
			}),
		)
		expect(response.status).toBe(422)
	})

	it('transfers token ownership atomically when another user registers the same token', async () => {
		const { db, rows } = createFakeDevicesDb([
			{
				id: 'row-1',
				userId: 'user-a',
				token: VALID_TOKEN,
				platform: 'android',
				deletedAt: null,
				lastSeenAt: new Date('2026-12-30T00:00:00.000Z'),
				version: 1,
			},
		])

		const result = await DevicesService.registerPushToken(
			db,
			{ userId: 'user-b', kind: 'human', apiKeyId: null, label: null },
			{ token: VALID_TOKEN, platform: 'android' },
		)

		expect(result).toEqual({ registered: true })
		expect(rows).toHaveLength(2)
		expect(rows[0]?.userId).toBe('user-a')
		expect(rows[0]?.deletedAt).not.toBeNull()
		expect(rows[1]?.userId).toBe('user-b')
		expect(rows[1]?.deletedAt).toBeNull()
	})

	it('caps active tokens per user and soft-deletes overflow rows', async () => {
		const initialRows: FakeTokenRow[] = Array.from({ length: 10 }, (_, index) => ({
			id: `row-${index + 1}`,
			userId: 'user-a',
			token: `fcm-token-existing-${String(index + 1).padStart(10, '0')}`,
			platform: 'android',
			deletedAt: null,
			lastSeenAt: new Date(Date.UTC(2026, 11, 30, 0, index)),
			version: 1,
		}))
		const { db, rows } = createFakeDevicesDb(initialRows)

		const result = await DevicesService.registerPushToken(
			db,
			{ userId: 'user-a', kind: 'human', apiKeyId: null, label: null },
			{ token: VALID_TOKEN, platform: 'android' },
		)

		expect(result).toEqual({ registered: true })
		expect(rows.length).toBe(11)
		expect(rows.some((row) => row.deletedAt !== null)).toBe(true)
	})

	it('exposes registerPushToken, unregisterPushToken, listActiveTokensForUser, and markTokenInvalid', () => {
		expect(typeof DevicesService.registerPushToken).toBe('function')
		expect(typeof DevicesService.unregisterPushToken).toBe('function')
		expect(typeof DevicesService.listActiveTokensForUser).toBe('function')
		expect(typeof DevicesService.markTokenInvalid).toBe('function')
	})
})
