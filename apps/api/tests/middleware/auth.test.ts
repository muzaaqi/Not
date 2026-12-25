import { describe, expect, it } from 'bun:test'
import type { Db, DbProvider } from '../../src/db/client'
import {
	assertActorPermissions,
	extractBearerApiKey,
	resolveActor,
	withAuthenticatedDb,
} from '../../src/middleware/auth'
import { ForbiddenError, TooManyRequestsError } from '../../src/utils/errors'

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

describe('extractBearerApiKey', () => {
	it('extracts not_ bearer keys case-insensitively and ignores session tokens or malformed headers', () => {
		expect(extractBearerApiKey(new Headers({ authorization: 'Bearer not_abc123' }))).toBe('not_abc123')
		expect(extractBearerApiKey(new Headers({ authorization: 'bearer   not_xyz_99' }))).toBe('not_xyz_99')
		expect(extractBearerApiKey(new Headers({ authorization: 'Bearer session-token-123' }))).toBeNull()
		expect(extractBearerApiKey(new Headers({ authorization: 'Bearer not_a extra' }))).toBeNull()
		expect(extractBearerApiKey(new Headers({ authorization: 'Basic not_abc123' }))).toBeNull()
		expect(extractBearerApiKey(new Headers())).toBeNull()
	})
})

describe('assertActorPermissions', () => {
	it('allows human actors unconditionally and enforces permissions strictly for agent actors', () => {
		expect(() =>
			assertActorPermissions({ userId: 'user-1', kind: 'human', apiKeyId: null, label: null }, [
				{ resource: 'projects', action: 'write' },
			]),
		).not.toThrow()

		expect(() =>
			assertActorPermissions(
				{
					userId: 'user-1',
					kind: 'agent',
					apiKeyId: 'key-1',
					label: 'claude',
					permissions: { projects: ['read'], tasks: ['read', 'write'] },
				},
				[
					{ resource: 'projects', action: 'read' },
					{ resource: 'tasks', action: 'write' },
				],
			),
		).not.toThrow()

		expect(() =>
			assertActorPermissions(
				{
					userId: 'user-1',
					kind: 'agent',
					apiKeyId: 'key-1',
					label: 'claude',
					permissions: { projects: ['read'] },
				},
				[{ resource: 'projects', action: 'write' }],
			),
		).toThrow(ForbiddenError)

		expect(() =>
			assertActorPermissions(
				{
					userId: 'user-1',
					kind: 'agent',
					apiKeyId: 'key-1',
					label: 'claude',
				},
				[{ resource: 'notes', action: 'read' }],
			),
		).toThrow(ForbiddenError)
	})
})

describe('resolveActor with Bearer not_ API keys', () => {
	it('returns null without falling back to session auth when a not_ key is invalid, expired, or revoked', async () => {
		let sessionCalled = false
		const result = await resolveActor(
			dummyDb,
			new Headers({
				authorization: 'Bearer not_invalid_key',
				cookie: 'better-auth.session_token=valid-cookie',
			}),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: false,
					error: { code: 'INVALID_API_KEY', message: 'Invalid API key' },
					key: null,
				}),
				getSession: async () => {
					sessionCalled = true
					return { user: { id: 'cookie-user' } }
				},
			},
		)
		expect(result).toBeNull()
		expect(sessionCalled).toBe(false)
	})

	it('returns null without falling back to session auth for malformed Bearer not_ headers', async () => {
		for (const headerValue of ['Bearer not_abc extra', 'Bearer not_']) {
			let sessionCalled = false
			const result = await resolveActor(
				dummyDb,
				new Headers({
					authorization: headerValue,
					cookie: 'better-auth.session_token=valid-cookie',
				}),
				dummyAuthConfig,
				[],
				{
					getSession: async () => {
						sessionCalled = true
						return { user: { id: 'cookie-user' } }
					},
				},
			)
			expect(result).toBeNull()
			expect(sessionCalled).toBe(false)
		}
	})

	it('throws TooManyRequestsError (429) with retryAfterSeconds for RATE_LIMITED and USAGE_EXCEEDED', async () => {
		let caughtRateLimit: unknown = null
		try {
			await resolveActor(
				dummyDb,
				new Headers({ authorization: 'Bearer not_limited_key' }),
				dummyAuthConfig,
				[],
				{
					verifyApiKey: async () => ({
						valid: false,
						error: {
							code: 'RATE_LIMITED',
							message: 'Rate limit exceeded',
							details: { tryAgainIn: 45_200 },
						},
						key: null,
					}),
					getSession: async () => null,
				},
			)
		} catch (error) {
			caughtRateLimit = error
		}
		expect(caughtRateLimit).toBeInstanceOf(TooManyRequestsError)
		expect((caughtRateLimit as TooManyRequestsError).retryAfterSeconds).toBe(46)

		await expect(
			resolveActor(dummyDb, new Headers({ authorization: 'Bearer not_exhausted_key' }), dummyAuthConfig, [], {
				verifyApiKey: async () => ({
					valid: false,
					error: { code: 'USAGE_EXCEEDED', message: 'API Key usage exceeded' },
					key: null,
				}),
				getSession: async () => null,
			}),
		).rejects.toBeInstanceOf(TooManyRequestsError)
	})

	it('maps a valid API key into an agent ActorContext with snapshot label and permissions', async () => {
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer not_valid_key' }),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: true,
					error: null,
					key: {
						id: 'key-123',
						referenceId: 'user-42',
						name: 'claude-desktop',
						permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
					},
				}),
				getSession: async () => null,
			},
		)
		expect(actor).toEqual({
			userId: 'user-42',
			kind: 'agent',
			apiKeyId: 'key-123',
			label: 'claude-desktop',
			permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
		})
	})
})

describe('withAuthenticatedDb permission enforcement', () => {
	it('throws ForbiddenError before executing work when agent lacks required scope', async () => {
		let workCalled = false
		await expect(
			withAuthenticatedDb(
				dummyProvider,
				new Headers(),
				{
					resolveActorOverride: async () => ({
						userId: 'user-1',
						kind: 'agent',
						apiKeyId: 'key-1',
						label: 'reader',
						permissions: { tasks: ['read'] },
					}),
				},
				async () => {
					workCalled = true
					return 'ok'
				},
				{ permissions: [{ resource: 'tasks', action: 'write' }] },
			),
		).rejects.toBeInstanceOf(ForbiddenError)
		expect(workCalled).toBe(false)
	})
})
