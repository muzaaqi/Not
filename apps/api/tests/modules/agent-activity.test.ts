import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import {
	AgentActivityService,
	toAgentActivity,
} from '../../src/modules/agent-activity/service'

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

describe('toAgentActivity', () => {
	it('maps an agent_activity_log row to snake_case wire format', () => {
		const now = new Date('2026-12-29T05:00:00.000Z')
		const mapped = toAgentActivity({
			id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
			userId: 'user-1',
			apiKeyId: 'key-1',
			apiKeyLabel: 'claude-code',
			projectId: '11111111-1111-4111-8111-111111111111',
			entityType: 'task',
			entityId: '22222222-2222-4222-8222-222222222222',
			action: 'create_task',
			beforeSnapshot: null,
			afterSnapshot: { title: 'Draft API' },
			revertedAt: null,
			createdAt: now,
		})
		expect(mapped).toEqual({
			id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
			api_key_id: 'key-1',
			api_key_label: 'claude-code',
			project_id: '11111111-1111-4111-8111-111111111111',
			entity_type: 'task',
			entity_id: '22222222-2222-4222-8222-222222222222',
			action: 'create_task',
			before_snapshot: null,
			after_snapshot: { title: 'Draft API' },
			reverted_at: null,
			created_at: now.toISOString(),
		})
	})
})

describe('agent-activity HTTP route authorization', () => {
	it('rejects agent API keys on POST /agent-activity/:activityId/revert with 403', async () => {
		const agentActor: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-1',
			label: 'agent',
			permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
		}
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => agentActor,
		})

		const res = await app.handle(
			new Request('http://localhost/agent-activity/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/revert', {
				method: 'POST',
			}),
		)
		expect(res.status).toBe(403)
	})

	it('rejects agent API keys on GET /agent-activity with 403', async () => {
		const agentActor: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-1',
			label: 'agent',
			permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
		}
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => agentActor,
		})

		const res = await app.handle(new Request('http://localhost/agent-activity'))
		expect(res.status).toBe(403)
	})

	it('exposes record, list, and revert methods on AgentActivityService', () => {
		expect(typeof AgentActivityService.record).toBe('function')
		expect(typeof AgentActivityService.list).toBe('function')
		expect(typeof AgentActivityService.revert).toBe('function')
	})
})
