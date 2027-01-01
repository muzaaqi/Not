import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import { oauthClients, oauthConsents } from '../../src/db/schema/oauth'
import {
	assertActorPermissions,
	assertHumanActor,
	PERMISSIONS,
	resolveActor,
	verifyActiveOAuthGrant,
} from '../../src/middleware/auth'
import { ForbiddenError } from '../../src/utils/errors'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

const dummyDb = {} as Db

describe('resolveActor OAuth support', () => {
	it('resolves a read-only OAuth token into an agent actor that cannot write or call human-only routes', async () => {
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer header.payload.signature' }),
			dummyAuthConfig,
			[],
			{
				verifyOAuthAccessToken: async () => ({
					userId: 'user-1',
					clientId: 'client-1',
					clientName: 'Claude',
					scopes: ['openid', 'not:read'],
				}),
				getSession: async () => {
					throw new Error('getSession must not be called for bearer tokens')
				},
			},
		)

		expect(actor).toEqual({
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: null,
			label: 'Claude',
			permissions: {
				projects: ['read'],
				tasks: ['read'],
				notes: ['read'],
			},
			allowedProjectIds: null,
		})
		expect(actor).not.toBeNull()
		if (!actor) return
		expect(() => assertActorPermissions(actor, PERMISSIONS.tasksRead)).not.toThrow()
		expect(() => assertActorPermissions(actor, PERMISSIONS.tasksWrite)).toThrow(ForbiddenError)
		expect(() => assertHumanActor(actor)).toThrow(ForbiddenError)
	})

	it('throws ForbiddenError when a verified OAuth token grants neither not:read nor not:write', async () => {
		await expect(
			resolveActor(
				dummyDb,
				new Headers({ authorization: 'Bearer header.empty.signature' }),
				dummyAuthConfig,
				[],
				{
					verifyOAuthAccessToken: async () => ({
						userId: 'user-1',
						clientId: 'client-1',
						clientName: 'EmptyClient',
						scopes: ['openid'],
					}),
				},
			),
		).rejects.toThrow(ForbiddenError)
	})

	it('never calls verifyOAuthAccessToken for Bearer not_ API keys', async () => {
		let oauthCalled = false
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer not_test123' }),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: true,
					error: null,
					key: {
						id: 'key-1',
						referenceId: 'user-1',
						name: 'Antigravity',
						permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
						metadata: null,
					},
				}),
				verifyOAuthAccessToken: async () => {
					oauthCalled = true
					return null
				},
			},
		)

		expect(oauthCalled).toBe(false)
		expect(actor?.apiKeyId).toBe('key-1')
	})

	it('returns null for an invalid JWT bearer token without falling back to getSession', async () => {
		let sessionCalled = false
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer invalid.jwt.token' }),
			dummyAuthConfig,
			[],
			{
				verifyOAuthAccessToken: async () => null,
				getSession: async () => {
					sessionCalled = true
					return { user: { id: 'user-1' } }
				},
			},
		)

		expect(actor).toBeNull()
		expect(sessionCalled).toBe(false)
	})

	it('returns null for an opaque non-JWT bearer token when allowBearerSession is false', async () => {
		let sessionCalled = false
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer opaque-session-token' }),
			dummyAuthConfig,
			[],
			{
				allowBearerSession: false,
				verifyOAuthAccessToken: async () => null,
				getSession: async () => {
					sessionCalled = true
					return { user: { id: 'user-1' } }
				},
			},
		)

		expect(actor).toBeNull()
		expect(sessionCalled).toBe(false)
	})

	it('keeps opaque bearer session fallback enabled by default for mobile clients', async () => {
		let oauthCalled = false
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer opaque_session_token_abc123' }),
			dummyAuthConfig,
			[],
			{
				verifyOAuthAccessToken: async () => {
					oauthCalled = true
					return null
				},
				getSession: async () => ({ user: { id: 'user-1' } }),
			},
		)

		expect(oauthCalled).toBe(false)
		expect(actor).toEqual({
			userId: 'user-1',
			kind: 'human',
			apiKeyId: null,
			label: null,
		})
	})

	it('rejects disabled clients, revoked consents, and downgraded scopes in verifyActiveOAuthGrant', async () => {
		const makeGrantDb = (
			clientRow: { name: string | null; disabled: boolean | null } | null,
			consentRow: { scopes: string[] } | null,
		) =>
			({
				select: () => ({
					from: (table: unknown) => ({
						where: () => ({
							limit: async () => {
								if (table === oauthClients) return clientRow ? [clientRow] : []
								if (table === oauthConsents) return consentRow ? [consentRow] : []
								return []
							},
						}),
					}),
				}),
			}) as unknown as Db

		expect(
			await verifyActiveOAuthGrant(
				makeGrantDb({ name: 'Claude', disabled: false }, { scopes: ['openid', 'not:read', 'not:write'] }),
				'user-1',
				'client-1',
				['openid', 'not:read'],
			),
		).toEqual({
			clientName: 'Claude',
			effectiveScopes: ['openid', 'not:read'],
			allowedProjectIds: null,
		})

		expect(
			await verifyActiveOAuthGrant(
				makeGrantDb({ name: 'Claude', disabled: true }, { scopes: ['not:read'] }),
				'user-1',
				'client-1',
				['not:read'],
			),
		).toBeNull()

		expect(
			await verifyActiveOAuthGrant(
				makeGrantDb({ name: 'Claude', disabled: false }, null),
				'user-1',
				'client-1',
				['not:read'],
			),
		).toBeNull()

		expect(
			await verifyActiveOAuthGrant(
				makeGrantDb({ name: 'Claude', disabled: false }, { scopes: ['not:read'] }),
				'user-1',
				'client-1',
				['not:read', 'not:write'],
			),
		).toEqual({
			clientName: 'Claude',
			effectiveScopes: ['not:read'],
			allowedProjectIds: null,
		})
	})
})
