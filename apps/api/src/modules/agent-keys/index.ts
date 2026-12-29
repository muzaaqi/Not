import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	type AuthProviderOptions,
	UnauthorizedError,
	withAuthenticatedDb,
} from '../../middleware/auth'
import {
	AgentKeyListResponseSchema,
	AgentKeyParamsSchema,
	CreateAgentKeyBodySchema,
	CreateAgentKeyResponseSchema,
	DeletedAgentKeySchema,
	ErrorResponseSchema,
} from './model'
import { AgentKeysService } from './service'

export const agentKeysModule = (acquireDb: DbProvider, authOptions: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/agent-keys' })
		.get(
			'',
			{
				response: {
					200: AgentKeyListResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
				},
			},
			({ request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => AgentKeysService.list(db, actor),
					{ requireHuman: true },
				),
		)
		.post(
			'',
			{
				body: CreateAgentKeyBodySchema,
				response: {
					201: CreateAgentKeyResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			async ({ request, body, set }) => {
				const authConfig = authOptions.authConfig ?? (await authOptions.getAuthConfig?.())
				if (!authConfig) {
					throw new UnauthorizedError()
				}
				const trustedOrigins = authOptions.getCorsOrigins?.() ?? authOptions.corsOrigins ?? []
				const result = await withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => AgentKeysService.create(db, actor, body, authConfig, trustedOrigins),
					{ requireHuman: true },
				)
				set.status = 201
				return result
			},
		)
		.delete(
			'/:keyId',
			{
				params: AgentKeyParamsSchema,
				response: {
					200: DeletedAgentKeySchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
				},
			},
			({ request, params }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => AgentKeysService.revoke(db, actor, params.keyId),
					{ requireHuman: true },
				),
		)
