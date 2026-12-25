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
	if (resolveActorOverride) {
		return withDb(acquireDb, async (db) => {
			const actor = await resolveActorOverride(db, headers)
			if (!actor) throw new UnauthorizedError()
			return work(db, actor)
		})
	}
	const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
	if (!authConfig) throw new UnauthorizedError()
	const trustedOrigins = options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	return withDb(acquireDb, async (db) => {
		const actor = await resolveActor(db, headers, authConfig, trustedOrigins)
		if (!actor) throw new UnauthorizedError()
		return work(db, actor)
	})
}
