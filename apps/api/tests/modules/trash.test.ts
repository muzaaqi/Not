import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { ListTrashQuerySchema, TrashParamsSchema } from '../../src/modules/trash/model'
import { sortTrashItems, TrashService } from '../../src/modules/trash/service'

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

const entityId = '11111111-1111-4111-8111-111111111111'

describe('Trash schemas', () => {
	it('defaults list query and validates entity types', () => {
		expect(ListTrashQuerySchema.parse({})).toEqual({ type: 'all', limit: 30 })
		expect(TrashParamsSchema.safeParse({ entityType: 'task', entityId }).success).toBe(true)
		expect(TrashParamsSchema.safeParse({ entityType: 'link', entityId }).success).toBe(false)
		expect(TrashParamsSchema.safeParse({ entityType: 'note', entityId: 'bad-id' }).success).toBe(false)
	})
})

describe('Trash HTTP route authorization and validation', () => {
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

	it('rejects agent API keys on GET /trash and POST /trash/:entityType/:entityId/restore with 403', async () => {
		const app = buildAppWithActor(agentActor)

		const listResponse = await app.handle(new Request('http://localhost/trash'))
		expect(listResponse.status).toBe(403)

		const restoreResponse = await app.handle(
			new Request(`http://localhost/trash/task/${entityId}/restore`, { method: 'POST' }),
		)
		expect(restoreResponse.status).toBe(403)
	})

	it('rejects invalid entityType or entityId with 422', async () => {
		const app = buildAppWithActor(humanActor)

		const invalidTypeResponse = await app.handle(
			new Request(`http://localhost/trash/invalid/${entityId}/restore`, { method: 'POST' }),
		)
		expect(invalidTypeResponse.status).toBe(422)

		const invalidIdResponse = await app.handle(
			new Request('http://localhost/trash/task/not-a-uuid/restore', { method: 'POST' }),
		)
		expect(invalidIdResponse.status).toBe(422)
	})

	it('exposes list and restore on TrashService and sorts with deleted_at DESC then id DESC', () => {
		expect(typeof TrashService.list).toBe('function')
		expect(typeof TrashService.restore).toBe('function')
		const sorted = sortTrashItems(
			[
				{
					entity_type: 'task',
					id: '11111111-1111-4111-8111-111111111111',
					project_id: entityId,
					project_name: 'General',
					title: 'A',
					deleted_at: '2026-12-29T10:00:00.000Z',
					version: 1,
				},
				{
					entity_type: 'note',
					id: '22222222-2222-4222-8222-222222222222',
					project_id: entityId,
					project_name: 'General',
					title: 'B',
					deleted_at: '2026-12-29T10:00:00.000Z',
					version: 1,
				},
			],
			10,
		)
		expect(sorted.map((item) => item.id)).toEqual([
			'22222222-2222-4222-8222-222222222222',
			'11111111-1111-4111-8111-111111111111',
		])
	})
})
