import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import { oauthAccessTokens, oauthConsents, oauthRefreshTokens } from '../../src/db/schema/oauth'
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

function makeFakeDb(options: {
	consents: FakeRow[]
	refreshTokens?: Array<{ id: string; userId: string; clientId: string }>
	accessTokens?: Array<{ id: string; userId: string; clientId: string }>
}) {
	const consents = [...options.consents]
	const refreshTokens = [...(options.refreshTokens ?? [])]
	const accessTokens = [...(options.accessTokens ?? [])]
	const deletedFromTables: string[] = []
	let transactionCount = 0

	const deleteHandler = (table: unknown) => ({
		where: () => ({
			returning: async () => {
				if (table === oauthConsents) {
					deletedFromTables.push('oauth_consents')
					const index = consents.findIndex((row) => row.userId === 'user-1' && row.clientId === 'claude-1')
					if (index === -1) return []
					const [removed] = consents.splice(index, 1)
					return [{ id: removed.id }]
				}
				if (table === oauthRefreshTokens) {
					deletedFromTables.push('oauth_refresh_tokens')
					const index = refreshTokens.findIndex(
						(row) => row.userId === 'user-1' && row.clientId === 'claude-1',
					)
					if (index === -1) return []
					const [removed] = refreshTokens.splice(index, 1)
					return [{ id: removed.id }]
				}
				if (table === oauthAccessTokens) {
					deletedFromTables.push('oauth_access_tokens')
					const index = accessTokens.findIndex(
						(row) => row.userId === 'user-1' && row.clientId === 'claude-1',
					)
					if (index === -1) return []
					const [removed] = accessTokens.splice(index, 1)
					return [{ id: removed.id }]
				}
				return []
			},
		}),
	})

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
		delete: deleteHandler,
		transaction: async <Result>(work: (transaction: Db) => Promise<Result>): Promise<Result> => {
			transactionCount += 1
			return work({ delete: deleteHandler } as unknown as Db)
		},
	} as unknown as Db

	return {
		db,
		consents,
		refreshTokens,
		accessTokens,
		deletedFromTables,
		getTransactionCount: () => transactionCount,
	}
}

describe('OAuth connections endpoints', () => {
	it('returns 401 when unauthenticated and 403 for non-human actors', async () => {
		const { db } = makeFakeDb({ consents: [] })
		const acquireDb: DbProvider = async () => ({ db, release: async () => {} })

		const unauthApp = createApp(acquireDb, { resolveActorOverride: async () => null })
		const unauthenticatedResponse = await unauthApp.handle(new Request('http://localhost/oauth/connections'))
		expect(unauthenticatedResponse.status).toBe(401)

		const agentApp = createApp(acquireDb, { resolveActorOverride: async () => agentActor })
		const agentListResponse = await agentApp.handle(new Request('http://localhost/oauth/connections'))
		expect(agentListResponse.status).toBe(403)

		const agentDeleteResponse = await agentApp.handle(
			new Request('http://localhost/oauth/connections/claude-1', { method: 'DELETE' }),
		)
		expect(agentDeleteResponse.status).toBe(403)
	})

	it('lists active OAuth connections mapped to snake_case fields for the current human', async () => {
		const createdAt = new Date('2027-01-01T00:00:00.000Z')
		const { db } = makeFakeDb({
			consents: [
				{
					id: 'consent-1',
					clientId: 'claude-1',
					userId: 'user-1',
					scopes: ['not:read', 'not:write'],
					createdAt,
					clientName: 'Claude',
					redirectUris: ['https://claude.ai/api/mcp/auth_callback'],
				},
			],
		})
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
				allowed_project_ids: null,
				created_at: '2027-01-01T00:00:00.000Z',
			},
		])
	})

	it('revokes consent and all tokens inside a transaction, including leftover tokens without consent', async () => {
		const fixture = makeFakeDb({
			consents: [
				{
					id: 'consent-1',
					clientId: 'claude-1',
					userId: 'user-1',
					scopes: ['not:read'],
					createdAt: new Date('2027-01-01T00:00:00.000Z'),
					clientName: 'Claude',
					redirectUris: ['https://claude.ai/api/mcp/auth_callback'],
				},
			],
			refreshTokens: [{ id: 'refresh-1', userId: 'user-1', clientId: 'claude-1' }],
			accessTokens: [{ id: 'access-1', userId: 'user-1', clientId: 'claude-1' }],
		})

		await expect(OAuthConnectionsService.revoke(fixture.db, 'user-1', 'claude-1')).resolves.toEqual({
			revoked: true,
		})
		expect(fixture.getTransactionCount()).toBe(1)
		expect(fixture.deletedFromTables).toEqual([
			'oauth_consents',
			'oauth_refresh_tokens',
			'oauth_access_tokens',
		])
		expect(fixture.consents).toHaveLength(0)
		expect(fixture.refreshTokens).toHaveLength(0)
		expect(fixture.accessTokens).toHaveLength(0)

		const leftoverFixture = makeFakeDb({
			consents: [],
			refreshTokens: [{ id: 'refresh-orphan', userId: 'user-1', clientId: 'claude-1' }],
		})
		await expect(OAuthConnectionsService.revoke(leftoverFixture.db, 'user-1', 'claude-1')).resolves.toEqual({
			revoked: true,
		})
		expect(leftoverFixture.refreshTokens).toHaveLength(0)

		const emptyFixture = makeFakeDb({ consents: [] })
		await expect(OAuthConnectionsService.revoke(emptyFixture.db, 'user-1', 'missing-client')).rejects.toThrow(
			HttpError,
		)
	})
})
