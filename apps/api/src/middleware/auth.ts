import type { Db } from '../db/client'
import { createAuth } from '../utils/auth'
import type { AuthConfig } from '../utils/env'

export type ActorContext = {
	userId: string
	actor: 'human' | 'agent'
	apiKeyId: string | null
	label: string | null
}

export class UnauthorizedError extends Error {
	readonly status = 401

	constructor(message = 'Unauthorized') {
		super(message)
		this.name = 'UnauthorizedError'
	}
}

export async function resolveActor(
	db: Db,
	headers: Headers,
	authConfig: AuthConfig,
): Promise<ActorContext | null> {
	const auth = createAuth(db, authConfig)
	const session = await auth.api.getSession({ headers })
	if (!session) return null

	return {
		userId: session.user.id,
		actor: 'human',
		apiKeyId: null,
		label: null,
	}
}
