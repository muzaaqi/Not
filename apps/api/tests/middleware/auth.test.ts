import { describe, expect, it } from 'bun:test'
import type { Db, DbProvider } from '../../src/db/client'
import { projects } from '../../src/db/schema'
import {
	assertActorPermissions,
	assertActorProjectScope,
	assertHumanActor,
	extractBearerApiKey,
	hasAnyPermission,
	resolveActor,
	withAuthenticatedDb,
} from '../../src/middleware/auth'
import {
	assertProjectMember,
	buildAllowedProjectIdsCondition,
	ProjectNotFoundError,
} from '../../src/modules/projects/access'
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
			allowedProjectIds: null,
		})
	})

	it('parses metadata.project_ids into allowedProjectIds and ignores invalid values', async () => {
		const projectIdA = '11111111-1111-4111-8111-111111111111'
		const projectIdB = '22222222-2222-4222-8222-222222222222'
		const actor = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer not_scoped_key' }),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: true,
					error: null,
					key: {
						id: 'key-scoped',
						referenceId: 'user-42',
						name: 'scoped-agent',
						permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
						metadata: { project_ids: [projectIdA, 'not-a-uuid', projectIdB, projectIdA] },
					},
				}),
				getSession: async () => null,
			},
		)
		expect(actor?.allowedProjectIds).toEqual([projectIdA, projectIdB])
	})

	it('fails closed (empty allowedProjectIds) on corrupt or invalid project_ids metadata and lowercases UUIDs', async () => {
		const upperId = '11111111-1111-4111-8111-111111111111'.toUpperCase()
		const actorUpper = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer not_upper' }),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: true,
					error: null,
					key: {
						id: 'key-u',
						referenceId: 'user-1',
						name: 'upper',
						permissions: { projects: ['read'] },
						metadata: { project_ids: [upperId] },
					},
				}),
				getSession: async () => null,
			},
		)
		expect(actorUpper?.allowedProjectIds).toEqual([upperId.toLowerCase()])

		const actorCorrupt = await resolveActor(
			dummyDb,
			new Headers({ authorization: 'Bearer not_corrupt' }),
			dummyAuthConfig,
			[],
			{
				verifyApiKey: async () => ({
					valid: true,
					error: null,
					key: {
						id: 'key-c',
						referenceId: 'user-1',
						name: 'corrupt',
						permissions: { projects: ['read'] },
						metadata: '{not-valid-json',
					},
				}),
				getSession: async () => null,
			},
		)
		expect(actorCorrupt?.allowedProjectIds).toEqual([])
		if (!actorCorrupt) throw new Error('Expected actorCorrupt to be defined')
		expect(() => assertActorProjectScope(actorCorrupt, upperId.toLowerCase())).toThrow(ForbiddenError)
	})
})

describe('assertActorProjectScope and assertHumanActor', () => {
	it('enforces allowedProjectIds for agent actors and allows unrestricted or human actors', () => {
		const projectA = '11111111-1111-4111-8111-111111111111'
		const projectB = '22222222-2222-4222-8222-222222222222'
		expect(() =>
			assertActorProjectScope(
				{ userId: 'u1', kind: 'human', apiKeyId: null, label: null, allowedProjectIds: [projectA] },
				projectB,
			),
		).not.toThrow()
		expect(() =>
			assertActorProjectScope(
				{ userId: 'u1', kind: 'agent', apiKeyId: 'k1', label: 'a', allowedProjectIds: null },
				projectB,
			),
		).not.toThrow()
		expect(() =>
			assertActorProjectScope(
				{ userId: 'u1', kind: 'agent', apiKeyId: 'k1', label: 'a', allowedProjectIds: [projectA] },
				projectA,
			),
		).not.toThrow()
		expect(() =>
			assertActorProjectScope(
				{ userId: 'u1', kind: 'agent', apiKeyId: 'k1', label: 'a', allowedProjectIds: [projectA] },
				projectB,
			),
		).toThrow(ForbiddenError)
	})

	it('assertHumanActor rejects agent actors with ForbiddenError', () => {
		expect(() => assertHumanActor({ userId: 'u1', kind: 'human', apiKeyId: null, label: null })).not.toThrow()
		expect(() => assertHumanActor({ userId: 'u1', kind: 'agent', apiKeyId: 'k1', label: 'agent' })).toThrow(
			ForbiddenError,
		)
	})

	it('hasAnyPermission allows read or write scoped agent keys', () => {
		expect(
			hasAnyPermission({
				userId: 'u1',
				kind: 'agent',
				apiKeyId: 'k1',
				label: 'writer',
				permissions: { tasks: ['write'] },
			}),
		).toBe(true)
		expect(
			hasAnyPermission({
				userId: 'u1',
				kind: 'agent',
				apiKeyId: 'k1',
				label: 'empty',
				permissions: {},
			}),
		).toBe(false)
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

describe('buildAllowedProjectIdsCondition and assertProjectMember scope', () => {
	it('builds undefined for null/undefined, false predicate for empty array, and inArray for non-empty list', () => {
		expect(buildAllowedProjectIdsCondition(projects.id, null)).toBeUndefined()
		expect(buildAllowedProjectIdsCondition(projects.id, undefined)).toBeUndefined()
		expect(buildAllowedProjectIdsCondition(projects.id, [])).toBeDefined()
		expect(
			buildAllowedProjectIdsCondition(projects.id, ['11111111-1111-4111-8111-111111111111']),
		).toBeDefined()
	})

	it('throws 404 when not a member before checking allowedProjectIds (403)', async () => {
		const missingDb = {
			select: () => ({
				from: () => ({
					innerJoin: () => ({
						where: () => ({
							limit: async () => [],
						}),
					}),
				}),
			}),
		} as unknown as Db
		await expect(
			assertProjectMember(missingDb, 'user-1', '22222222-2222-4222-8222-222222222222', {
				allowedProjectIds: ['11111111-1111-4111-8111-111111111111'],
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)

		const memberDb = {
			select: () => ({
				from: () => ({
					innerJoin: () => ({
						where: () => ({
							limit: async () => [
								{
									projectId: '22222222-2222-4222-8222-222222222222',
									userId: 'user-1',
									role: 'owner',
									archivedAt: null,
								},
							],
						}),
					}),
				}),
			}),
		} as unknown as Db
		await expect(
			assertProjectMember(memberDb, 'user-1', '22222222-2222-4222-8222-222222222222', {
				allowedProjectIds: ['11111111-1111-4111-8111-111111111111'],
			}),
		).rejects.toBeInstanceOf(ForbiddenError)
	})
})
