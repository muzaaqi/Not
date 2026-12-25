import type { Db } from '../db/client'
import { createAuth } from '../utils/auth'
import type { AuthConfig } from '../utils/env'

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

export class HttpError extends Error {
	readonly status: number

	constructor(status: number, message: string, name: string) {
		super(message)
		this.status = status
		this.name = name
	}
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
