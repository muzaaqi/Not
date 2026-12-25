import type { Db, DbProvider } from '../db/client'
import { withDb } from '../db/with-db'
import { createAuth } from '../utils/auth'
import type { AuthConfig } from '../utils/env'
import { HttpError } from '../utils/errors'

export type ActorContext = {
	userId: string
	kind: 'human' | 'agent'
	apiKeyId: string | null
	label: string | null
}

export type AuthProviderOptions = {
	authConfig?: AuthConfig
	getAuthConfig?: () => Promise<AuthConfig | undefined>
	corsOrigins?: string[]
	getCorsOrigins?: () => string[]
	resolveActorOverride?: (db: Db, headers: Headers) => Promise<ActorContext | null>
}

export class UnauthorizedError extends HttpError {
	constructor(message = 'Unauthorized') {
		super(401, message, 'UnauthorizedError')
	}
}

export async function resolveActor(
	db: Db,
	headers: Headers,
	authConfig: AuthConfig,
	trustedOrigins: string[] = [],
): Promise<ActorContext | null> {
	const auth = createAuth(db, authConfig, trustedOrigins)
	const session = await auth.api.getSession({ headers })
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
		return work(db, actor)
	})
}
