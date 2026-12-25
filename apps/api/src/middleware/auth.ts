import type { Db, DbProvider } from '../db/client'
import { withDb } from '../db/with-db'
import { createAuth } from '../utils/auth'
import type { AuthConfig } from '../utils/env'
import { ForbiddenError, HttpError, TooManyRequestsError } from '../utils/errors'

export type ApiKeyResource = 'projects' | 'tasks' | 'notes'
export type ApiKeyAction = 'read' | 'write'
export type PermissionRequirement = { resource: ApiKeyResource; action: ApiKeyAction }
export type ActorPermissions = Partial<Record<ApiKeyResource, ApiKeyAction[]>>

export type ActorContext = {
	userId: string
	kind: 'human' | 'agent'
	apiKeyId: string | null
	label: string | null
	permissions?: ActorPermissions
}

export type AuthProviderOptions = {
	authConfig?: AuthConfig
	getAuthConfig?: () => Promise<AuthConfig | undefined>
	corsOrigins?: string[]
	getCorsOrigins?: () => string[]
	resolveActorOverride?: (db: Db, headers: Headers) => Promise<ActorContext | null>
}

export type VerifyApiKeyResult = {
	valid: boolean
	error: { code?: string | null; message?: string | null } | null
	key: {
		id: string
		referenceId: string
		name?: string | null
		permissions?: Record<string, string[]> | null
	} | null
}

type ResolveActorDependencies = {
	verifyApiKey?: (key: string) => Promise<VerifyApiKeyResult>
	getSession?: (headers: Headers) => Promise<{ user: { id: string } } | null>
}

const BEARER_API_KEY_PATTERN = /^Bearer\s+(not_\S+)$/i
const VALID_RESOURCES = new Set<ApiKeyResource>(['projects', 'tasks', 'notes'])
const VALID_ACTIONS = new Set<ApiKeyAction>(['read', 'write'])

export class UnauthorizedError extends HttpError {
	constructor(message = 'Unauthorized') {
		super(401, message, 'UnauthorizedError')
	}
}

export function extractBearerApiKey(headers: Headers): string | null {
	const authorization = headers.get('authorization')?.trim()
	if (!authorization) return null
	const match = authorization.match(BEARER_API_KEY_PATTERN)
	return match?.[1] ?? null
}

function normalizePermissions(raw: Record<string, string[]> | null | undefined): ActorPermissions {
	if (!raw) return {}
	const normalized: ActorPermissions = {}
	for (const [resource, actions] of Object.entries(raw)) {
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

export function assertActorPermissions(actor: ActorContext, required: PermissionRequirement[]): void {
	if (actor.kind === 'human' || required.length === 0) return
	const permissions = actor.permissions
	if (!permissions) throw new ForbiddenError()
	for (const requirement of required) {
		const allowedActions = permissions[requirement.resource]
		if (!allowedActions || !allowedActions.includes(requirement.action)) {
			throw new ForbiddenError()
		}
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
	const createAuthInstance = () => createAuth(db, authConfig, trustedOrigins)

	if (rawApiKey !== null) {
		const verifyResult = dependencies.verifyApiKey
			? await dependencies.verifyApiKey(rawApiKey)
			: ((await createAuthInstance().api.verifyApiKey({
					body: { key: rawApiKey },
				})) as VerifyApiKeyResult)

		if (!verifyResult.valid || !verifyResult.key) {
			if (verifyResult.error?.code === 'RATE_LIMITED') {
				throw new TooManyRequestsError()
			}
			return null
		}

		return {
			userId: verifyResult.key.referenceId,
			kind: 'agent',
			apiKeyId: verifyResult.key.id,
			label: verifyResult.key.name ?? null,
			permissions: normalizePermissions(verifyResult.key.permissions),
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

export async function withAuthenticatedDb<Result>(
	acquireDb: DbProvider,
	headers: Headers,
	options: AuthProviderOptions,
	work: (db: Db, actor: ActorContext) => Promise<Result>,
	authOptions: { permissions?: PermissionRequirement[] } = {},
): Promise<Result> {
	const resolveActorOverride = options.resolveActorOverride
	let resolve: (db: Db) => Promise<ActorContext | null>
	if (resolveActorOverride) {
		resolve = (db) => resolveActorOverride(db, headers)
	} else {
		const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
		if (!authConfig) throw new UnauthorizedError()
		const trustedOrigins = options.getCorsOrigins?.() ?? options.corsOrigins ?? []
		resolve = (db) => resolveActor(db, headers, authConfig, trustedOrigins)
	}
	return withDb(acquireDb, async (db) => {
		const actor = await resolve(db)
		if (!actor) throw new UnauthorizedError()
		if (authOptions.permissions) {
			assertActorPermissions(actor, authOptions.permissions)
		}
		return work(db, actor)
	})
}
