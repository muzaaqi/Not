import { requireMcpAuth } from '@better-auth/mcp'
import { and, eq } from 'drizzle-orm'
import type { Db, DbProvider } from '../db/client'
import { oauthClients, oauthConsents } from '../db/schema/oauth'
import { withDb } from '../db/with-db'
import { createAuth } from '../utils/auth'
import type { AuthConfig } from '../utils/env'
import { ForbiddenError, HttpError, TooManyRequestsError } from '../utils/errors'
import type { PushDispatcher } from '../utils/fcm'
import { permissionsFromScopes } from '../utils/oauth-scopes'
import type { RealtimePublisher } from '../utils/realtime'

export type ApiKeyResource = 'projects' | 'tasks' | 'notes'
export type ApiKeyAction = 'read' | 'write'
export type PermissionRequirement = { resource: ApiKeyResource; action: ApiKeyAction }
export type ActorPermissions = Partial<Record<ApiKeyResource, ApiKeyAction[]>>

export const PERMISSIONS = {
	projectsRead: [{ resource: 'projects', action: 'read' }] as PermissionRequirement[],
	projectsWrite: [{ resource: 'projects', action: 'write' }] as PermissionRequirement[],
	tasksRead: [{ resource: 'tasks', action: 'read' }] as PermissionRequirement[],
	tasksWrite: [{ resource: 'tasks', action: 'write' }] as PermissionRequirement[],
	notesRead: [{ resource: 'notes', action: 'read' }] as PermissionRequirement[],
	notesWrite: [{ resource: 'notes', action: 'write' }] as PermissionRequirement[],
	linksRead: [
		{ resource: 'tasks', action: 'read' },
		{ resource: 'notes', action: 'read' },
	] as PermissionRequirement[],
	linksWrite: [
		{ resource: 'tasks', action: 'write' },
		{ resource: 'notes', action: 'write' },
	] as PermissionRequirement[],
	projectStateRead: [
		{ resource: 'projects', action: 'read' },
		{ resource: 'tasks', action: 'read' },
		{ resource: 'notes', action: 'read' },
	] as PermissionRequirement[],
}

export type ActorContext = {
	userId: string
	kind: 'human' | 'agent'
	apiKeyId: string | null
	label: string | null
	permissions?: ActorPermissions
	allowedProjectIds?: string[] | null
}

export type AuthProviderOptions = {
	authConfig?: AuthConfig
	getAuthConfig?: () => Promise<AuthConfig | undefined>
	corsOrigins?: string[]
	getCorsOrigins?: () => string[]
	realtimePublisher?: RealtimePublisher
	pushDispatcher?: PushDispatcher
	resolveActorOverride?: (db: Db, headers: Headers) => Promise<ActorContext | null>
}

export type VerifyApiKeyResult = {
	valid: boolean
	error: { code?: string | null; message?: string | null; details?: { tryAgainIn?: number } | null } | null
	key: {
		id: string
		referenceId: string
		name?: string | null
		permissions?: Record<string, string[]> | null
		metadata?: Record<string, unknown> | string | null
	} | null
}

export type VerifiedOAuthToken = {
	userId: string
	clientId: string
	clientName: string | null
	scopes: string[]
	allowedProjectIds?: string[] | null
}

export type ResolveActorDependencies = {
	verifyApiKey?: (key: string) => Promise<VerifyApiKeyResult>
	verifyOAuthAccessToken?: (token: string) => Promise<VerifiedOAuthToken | null>
	getSession?: (headers: Headers) => Promise<{ user: { id: string } } | null>
	allowBearerSession?: boolean
}

const BEARER_TOKEN_PATTERN = /^Bearer\s+(\S+)$/i
const BEARER_API_KEY_PATTERN = /^Bearer\s+(not_\S+)$/i
const BEARER_API_KEY_ATTEMPT_PATTERN = /^Bearer\s+not_/i
const JWT_SHAPE_PATTERN = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const VALID_RESOURCES = new Set<ApiKeyResource>(['projects', 'tasks', 'notes'])
const VALID_ACTIONS = new Set<ApiKeyAction>(['read', 'write'])

export class UnauthorizedError extends HttpError {
	constructor(message = 'Unauthorized') {
		super(401, message, 'UnauthorizedError')
	}
}

export function extractBearerToken(headers: Headers): string | null {
	const authorization = headers.get('authorization')?.trim()
	if (!authorization) return null
	const match = authorization.match(BEARER_TOKEN_PATTERN)
	return match?.[1] ?? null
}

export function extractBearerApiKey(headers: Headers): string | null {
	const authorization = headers.get('authorization')?.trim()
	if (!authorization) return null
	const match = authorization.match(BEARER_API_KEY_PATTERN)
	return match?.[1] ?? null
}

function isBearerApiKeyAttempt(headers: Headers): boolean {
	const authorization = headers.get('authorization')?.trim()
	return authorization ? BEARER_API_KEY_ATTEMPT_PATTERN.test(authorization) : false
}

function resolveRetryAfterSeconds(tryAgainIn: number | undefined): number | undefined {
	if (typeof tryAgainIn !== 'number' || !Number.isFinite(tryAgainIn) || tryAgainIn <= 0) {
		return undefined
	}
	return Math.max(1, Math.ceil(tryAgainIn / 1000))
}

function normalizePermissions(rawPermissions: Record<string, string[]> | null | undefined): ActorPermissions {
	if (!rawPermissions) return {}
	const normalized: ActorPermissions = {}
	for (const [resource, actions] of Object.entries(rawPermissions)) {
		if (!VALID_RESOURCES.has(resource as ApiKeyResource) || !Array.isArray(actions)) continue
		const allowedActions = actions.filter((action): action is ApiKeyAction =>
			VALID_ACTIONS.has(action as ApiKeyAction),
		)
		if (allowedActions.length > 0) {
			normalized[resource as ApiKeyResource] = allowedActions
		}
	}
	return normalized
}

export function parseAllowedProjectIds(rawMetadata: unknown): string[] | null {
	if (rawMetadata === null || rawMetadata === undefined) {
		return null
	}
	let parsed: unknown = rawMetadata
	if (typeof parsed === 'string') {
		try {
			parsed = JSON.parse(parsed)
		} catch {
			return []
		}
	}
	if (parsed === null || typeof parsed !== 'object') {
		return []
	}
	if (!('project_ids' in parsed)) {
		return null
	}
	const rawIds = (parsed as { project_ids?: unknown }).project_ids
	if (!Array.isArray(rawIds)) {
		return []
	}
	const uniqueIds = new Set<string>()
	for (const candidate of rawIds) {
		if (typeof candidate === 'string') {
			const normalized = candidate.trim().toLowerCase()
			if (UUID_PATTERN.test(normalized)) {
				uniqueIds.add(normalized)
			}
		}
	}
	return Array.from(uniqueIds)
}

export function hasAnyPermission(actor: ActorContext): boolean {
	if (actor.kind === 'human') return true
	if (!actor.permissions) return false
	for (const resource of VALID_RESOURCES) {
		const actions = actor.permissions[resource]
		if (actions && (actions.includes('read') || actions.includes('write'))) return true
	}
	return false
}

export function hasAnyReadPermission(actor: ActorContext): boolean {
	if (actor.kind === 'human') return true
	if (!actor.permissions) return false
	for (const resource of VALID_RESOURCES) {
		if (actor.permissions[resource]?.includes('read')) return true
	}
	return false
}

export function assertHumanActor(actor: ActorContext): void {
	if (actor.kind !== 'human') {
		throw new ForbiddenError()
	}
}

export function assertActorProjectScope(actor: ActorContext, projectId: string): void {
	if (actor.kind === 'human') return
	if (actor.allowedProjectIds === null || actor.allowedProjectIds === undefined) return
	if (!actor.allowedProjectIds.includes(projectId.toLowerCase())) {
		throw new ForbiddenError('API key is not scoped to this project')
	}
}

export function assertActorHasAnyReadPermission(actor: ActorContext): void {
	if (!hasAnyReadPermission(actor)) {
		throw new ForbiddenError()
	}
}

export function assertActorPermissions(actor: ActorContext, required: PermissionRequirement[]): void {
	if (actor.kind === 'human' || required.length === 0) return
	const permissions = actor.permissions
	if (!permissions) throw new ForbiddenError()
	for (const requirement of required) {
		const allowedActions = permissions[requirement.resource]
		if (!allowedActions?.includes(requirement.action)) {
			throw new ForbiddenError()
		}
	}
}

export async function verifyActiveOAuthGrant(
	db: Db,
	userId: string,
	clientId: string,
	scopes: string[],
): Promise<{
	clientName: string | null
	effectiveScopes: string[]
	allowedProjectIds: string[] | null
} | null> {
	const [clientRow] = await db
		.select({ name: oauthClients.name, disabled: oauthClients.disabled })
		.from(oauthClients)
		.where(eq(oauthClients.clientId, clientId))
		.limit(1)
	if (!clientRow || clientRow.disabled === true) {
		return null
	}
	const [consentRow] = await db
		.select({
			scopes: oauthConsents.scopes,
			allowedProjectIds: oauthConsents.allowedProjectIds,
		})
		.from(oauthConsents)
		.where(and(eq(oauthConsents.userId, userId), eq(oauthConsents.clientId, clientId)))
		.limit(1)
	if (!consentRow) {
		return null
	}
	const grantedConsentScopes = new Set(consentRow.scopes ?? [])
	const effectiveScopes = scopes.filter((scope) => grantedConsentScopes.has(scope))
	if (effectiveScopes.length === 0) {
		return null
	}
	return {
		clientName: clientRow.name ?? null,
		effectiveScopes,
		allowedProjectIds: consentRow.allowedProjectIds ?? null,
	}
}

async function defaultVerifyOAuthAccessToken(
	db: Db,
	auth: ReturnType<typeof createAuth>,
	authConfig: AuthConfig,
	token: string,
): Promise<VerifiedOAuthToken | null> {
	const baseUrl = authConfig.baseUrl.replace(/\/+$/, '')
	const issuer = `${baseUrl}/api/auth`
	const resource = `${baseUrl}/mcp`
	let verifiedClaims: Record<string, unknown> | null = null
	const handler = requireMcpAuth(
		auth,
		(_request, accessTokenClaims) => {
			verifiedClaims = accessTokenClaims
			return new Response(null, { status: 204 })
		},
		{ resource, issuer },
	)
	const response = await handler(
		new Request(resource, {
			headers: { authorization: `Bearer ${token}` },
		}),
	)
	if (!response.ok || !verifiedClaims) {
		return null
	}
	const claims = verifiedClaims as Record<string, unknown>
	const userId = typeof claims.sub === 'string' && claims.sub.length > 0 ? claims.sub : null
	const clientId =
		typeof claims.client_id === 'string' && claims.client_id.length > 0
			? claims.client_id
			: typeof claims.azp === 'string' && claims.azp.length > 0
				? claims.azp
				: null
	if (!userId || !clientId) {
		return null
	}
	const scopeClaim = typeof claims.scope === 'string' ? claims.scope : ''
	const scopes = scopeClaim
		.split(/\s+/)
		.map((value) => value.trim())
		.filter((value) => value.length > 0)
	const activeGrant = await verifyActiveOAuthGrant(db, userId, clientId, scopes)
	if (!activeGrant) {
		return null
	}
	return {
		userId,
		clientId,
		clientName: activeGrant.clientName,
		scopes: activeGrant.effectiveScopes,
		allowedProjectIds: activeGrant.allowedProjectIds,
	}
}

export async function resolveActor(
	db: Db,
	headers: Headers,
	authConfig: AuthConfig,
	trustedOrigins: string[] = [],
	dependencies: ResolveActorDependencies = {},
): Promise<ActorContext | null> {
	const rawApiKey = extractBearerApiKey(headers)
	if (rawApiKey === null && isBearerApiKeyAttempt(headers)) {
		return null
	}
	const createAuthInstance = () => createAuth(db, authConfig, trustedOrigins)

	if (rawApiKey !== null) {
		const verifyResult = dependencies.verifyApiKey
			? await dependencies.verifyApiKey(rawApiKey)
			: ((await createAuthInstance().api.verifyApiKey({
					body: { key: rawApiKey },
				})) as VerifyApiKeyResult)

		if (!verifyResult.valid || !verifyResult.key) {
			const errorCode = verifyResult.error?.code
			if (errorCode === 'RATE_LIMITED' || errorCode === 'USAGE_EXCEEDED') {
				throw new TooManyRequestsError(
					'Rate limit exceeded',
					resolveRetryAfterSeconds(verifyResult.error?.details?.tryAgainIn),
				)
			}
			return null
		}

		return {
			userId: verifyResult.key.referenceId,
			kind: 'agent',
			apiKeyId: verifyResult.key.id,
			label: verifyResult.key.name ?? null,
			permissions: normalizePermissions(verifyResult.key.permissions),
			allowedProjectIds: parseAllowedProjectIds(verifyResult.key.metadata),
		}
	}

	const bearerToken = extractBearerToken(headers)
	if (bearerToken !== null) {
		const treatAsOAuthToken = dependencies.allowBearerSession === false || JWT_SHAPE_PATTERN.test(bearerToken)
		if (treatAsOAuthToken) {
			const verifiedOAuth = dependencies.verifyOAuthAccessToken
				? await dependencies.verifyOAuthAccessToken(bearerToken)
				: await defaultVerifyOAuthAccessToken(db, createAuthInstance(), authConfig, bearerToken)
			if (!verifiedOAuth) {
				return null
			}
			const permissions = permissionsFromScopes(verifiedOAuth.scopes)
			const actor: ActorContext = {
				userId: verifiedOAuth.userId,
				kind: 'agent',
				apiKeyId: null,
				label: verifiedOAuth.clientName,
				permissions,
				allowedProjectIds: verifiedOAuth.allowedProjectIds ?? null,
			}
			if (!hasAnyPermission(actor)) {
				throw new ForbiddenError('OAuth token does not grant required scopes')
			}
			return actor
		}
	}

	const session = dependencies.getSession
		? await dependencies.getSession(headers)
		: await createAuthInstance().api.getSession({ headers })
	if (!session) return null

	return {
		userId: session.user.id,
		kind: 'human',
		apiKeyId: null,
		label: null,
	}
}

type AuthOptions = {
	permissions?: PermissionRequirement[]
	requireAnyRead?: boolean
	requireAnyPermission?: boolean
	requireHuman?: boolean
	allowBearerSession?: boolean
}

async function resolveActorForRequest(
	headers: Headers,
	options: AuthProviderOptions,
	allowBearerSession = true,
): Promise<(db: Db) => Promise<ActorContext | null>> {
	const resolveActorOverride = options.resolveActorOverride
	if (resolveActorOverride) {
		return (db: Db) => resolveActorOverride(db, headers)
	}
	const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
	if (!authConfig) throw new UnauthorizedError()
	const trustedOrigins = options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	return (db: Db) => resolveActor(db, headers, authConfig, trustedOrigins, { allowBearerSession })
}

async function authenticateActor(
	db: Db,
	resolve: (db: Db) => Promise<ActorContext | null>,
	authOptions: AuthOptions,
): Promise<ActorContext> {
	const actor = await resolve(db)
	if (!actor) throw new UnauthorizedError()
	if (authOptions.requireHuman) {
		assertHumanActor(actor)
	}
	if (authOptions.requireAnyPermission && !hasAnyPermission(actor)) {
		throw new ForbiddenError()
	}
	if (authOptions.requireAnyRead) {
		assertActorHasAnyReadPermission(actor)
	}
	if (authOptions.permissions) {
		assertActorPermissions(actor, authOptions.permissions)
	}
	return actor
}

export async function withAuthenticatedDb<Result>(
	acquireDb: DbProvider,
	headers: Headers,
	options: AuthProviderOptions,
	work: (db: Db, actor: ActorContext) => Promise<Result>,
	authOptions: AuthOptions = {},
): Promise<Result> {
	const resolve = await resolveActorForRequest(headers, options, authOptions.allowBearerSession)
	return withDb(acquireDb, async (db) => {
		const actor = await authenticateActor(db, resolve, authOptions)
		return work(db, actor)
	})
}

export async function withAuthenticatedStreamingDb(
	acquireDb: DbProvider,
	request: Request,
	options: AuthProviderOptions,
	work: (db: Db, actor: ActorContext) => Promise<Response>,
	authOptions: AuthOptions = {},
): Promise<Response> {
	if (request.signal.aborted) {
		return new Response(null, { status: 499 })
	}
	const resolve = await resolveActorForRequest(request.headers, options, authOptions.allowBearerSession)
	const handle = await acquireDb()
	let releasePromise: Promise<void> | null = null
	const releaseOnce = () => {
		if (!releasePromise) {
			releasePromise = handle.release()
		}
		return releasePromise
	}

	try {
		const actor = await authenticateActor(handle.db, resolve, authOptions)
		const response = await work(handle.db, actor)
		const contentType = response.headers.get('content-type') ?? ''
		if (!contentType.includes('text/event-stream') || response.body === null) {
			await releaseOnce()
			return response
		}

		const reader = response.body.getReader()
		const onAbort = () => {
			void reader.cancel().catch(() => {})
			void releaseOnce()
		}
		const cleanupAndRelease = async () => {
			request.signal.removeEventListener('abort', onAbort)
			await releaseOnce()
		}
		if (request.signal.aborted) {
			await reader.cancel().catch(() => {})
			await releaseOnce()
			return new Response(null, {
				status: response.status,
				statusText: response.statusText,
				headers: response.headers,
			})
		}
		request.signal.addEventListener('abort', onAbort, { once: true })

		const stream = new ReadableStream<Uint8Array>({
			pull: async (controller) => {
				try {
					const chunk = await reader.read()
					if (chunk.done) {
						await cleanupAndRelease()
						controller.close()
						return
					}
					controller.enqueue(chunk.value)
				} catch (error) {
					await cleanupAndRelease()
					controller.error(error)
				}
			},
			cancel: async (reason) => {
				try {
					await reader.cancel(reason)
				} finally {
					await cleanupAndRelease()
				}
			},
		})
		return new Response(stream, {
			status: response.status,
			statusText: response.statusText,
			headers: response.headers,
		})
	} catch (error) {
		await releaseOnce()
		throw error
	}
}
