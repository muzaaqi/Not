import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { OAuthConnectionsService } from '../../src/modules/oauth/service'
import { HttpError } from '../../src/utils/errors'

const humanActor: ActorContext = {
	userId: 'user-1',
	kind: 'human',
	apiKeyId: null,
	label: null,
}

const agentActor: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-1',
	label: 'Antigravity',
	permissions: { projects: ['read', 'write'], tasks: ['read', 'write'], notes: ['read', 'write'] },
	allowedProjectIds: null,
}

type FakeRow = {
	id: string
	clientId: string
	userId: string
	scopes: string[]
	createdAt: Date | null
	clientName: string | null
	redirectUris: string[]
}

function makeFakeDb(initialConsents: FakeRow[]) {
	const consents = [...initialConsents]
	const deletedTables: string[] = []
	const db = {
		select: () => ({
			from: () => ({
				innerJoin: () => ({
					where: () => ({
						orderBy: async () =>
							consents
								.filter((row) => row.userId === 'user-1')
								.map((row) => ({
									clientId: row.clientId,
									clientName: row.clientName,
									redirectUris: row.redirectUris,
									scopes: row.scopes,
									createdAt: row.createdAt,
								})),
					}),
				}),
			}),
		}),
		delete: () => ({
			where: () => ({
				returning: async () => {
					deletedTables.push('deleted')
					const idx = consents.findIndex((row) => row.userId === 'user-1' && row.clientId === 'claude-1')
					if (deletedTables.length === 1) {
						if (idx === -1) return []
						consents.splice(idx, 1)
						return [{ id: 'consent-1' }]
					}
					return []
				},
			}),
		}),
	} as unknown as Db
	return { db, consents, deletedTables }
}

describe('OAuth connections endpoints', () => {
	it('returns 401 when unauthenticated and 403 for non-human actors', async () => {
		const { db } = makeFakeDb([])
		const acquireDb: DbProvider = async () => ({ db, release: async () => {} })

		const unauthApp = createApp(acquireDb, { resolveActorOverride: async () => null })
		const unauthRes = await unauthApp.handle(new Request('http://localhost/oauth/connections'))
		expect(unauthRes.status).toBe(401)

		const agentApp = createApp(acquireDb, { resolveActorOverride: async () => agentActor })
		const agentListRes = await agentApp.handle(new Request('http://localhost/oauth/connections'))
		expect(agentListRes.status).toBe(403)

		const agentDeleteRes = await agentApp.handle(
			new Request('http://localhost/oauth/connections/claude-1', { method: 'DELETE' }),
		)
		expect(agentDeleteRes.status).toBe(403)
	})

	it('lists active OAuth connections mapped to snake_case fields for the current human', async () => {
		const createdAt = new Date('2027-01-01T00:00:00.000Z')
		const { db } = makeFakeDb([
			{
				id: 'consent-1',
				clientId: 'claude-1',
				userId: 'user-1',
				scopes: ['not:read', 'not:write'],
				createdAt,
				clientName: 'Claude',
				redirectUris: ['https://claude.ai/api/mcp/auth_callback'],
			},
		])
		const acquireDb: DbProvider = async () => ({ db, release: async () => {} })
		const app = createApp(acquireDb, { resolveActorOverride: async () => humanActor })

		const response = await app.handle(new Request('http://localhost/oauth/connections'))
		expect(response.status).toBe(200)
		const body = (await response.json()) as { data: unknown[] }
		expect(body.data).toEqual([
			{
				client_id: 'claude-1',
				client_name: 'Claude',
				redirect_host: 'claude.ai',
				scopes: ['not:read', 'not:write'],
				created_at: '2027-01-01T00:00:00.000Z',
			},
		])
	})

	it('revokes consent and throws NotFoundError when connection does not exist for user', async () => {
		const { db } = makeFakeDb([
			{
				id: 'consent-1',
				clientId: 'claude-1',
				userId: 'user-1',
				scopes: ['not:read'],
				createdAt: new Date('2027-01-01T00:00:00.000Z'),
				clientName: 'Claude',
				redirectUris: ['https://claude.ai/api/mcp/auth_callback'],
			},
		])

		await expect(OAuthConnectionsService.revoke(db, 'user-1', 'claude-1')).resolves.toEqual({
			revoked: true,
		})

		const { db: emptyDb } = makeFakeDb([])
		await expect(OAuthConnectionsService.revoke(emptyDb, 'user-1', 'missing-client')).rejects.toThrow(
			HttpError,
		)
	})
})
