import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import {
	assertActorPermissions,
	assertHumanActor,
	PERMISSIONS,
	resolveActor,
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
})
