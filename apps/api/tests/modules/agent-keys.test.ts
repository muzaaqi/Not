import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import {
	buildPermissionsForScope,
	parseStoredProjectIds,
	toAgentKeySummary,
} from '../../src/modules/agent-keys/service'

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

	it('parses metadata.project_ids and maps AgentKeySummary accurately', () => {
		const projectId = '11111111-1111-4111-8111-111111111111'
		expect(parseStoredProjectIds({ project_ids: [projectId, 'bad'] })).toEqual([projectId])
		expect(parseStoredProjectIds(JSON.stringify({ project_ids: [projectId] }))).toEqual([projectId])
		expect(parseStoredProjectIds(null)).toBeNull()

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

		const listRes = await app.handle(new Request('http://localhost/agent-keys'))
		expect(listRes.status).toBe(403)

		const createRes = await app.handle(
			new Request('http://localhost/agent-keys', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Escalated', scope: 'read_write' }),
			}),
		)
		expect(createRes.status).toBe(403)

		const deleteRes = await app.handle(
			new Request('http://localhost/agent-keys/key-1', { method: 'DELETE' }),
		)
		expect(deleteRes.status).toBe(403)
	})

	it('rejects invalid request bodies on POST /agent-keys with 422', async () => {
		const humanActor: ActorContext = {
			userId: 'user-1',
			kind: 'human',
			apiKeyId: null,
			label: null,
		}
		const app = buildAppWithActor(humanActor)

		const badRes = await app.handle(
			new Request('http://localhost/agent-keys', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: '', scope: 'invalid' }),
			}),
		)
		expect(badRes.status).toBe(422)
	})
})
