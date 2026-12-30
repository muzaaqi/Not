import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import { publishRealtimeChange, resolveRealtimeEventType } from '../../utils/realtime'
import {
	ErrorResponseSchema,
	ListTrashQuerySchema,
	ListTrashResponseSchema,
	RestoreTrashResponseSchema,
	TrashParamsSchema,
} from './model'
import { TrashService } from './service'

export const trashModule = (acquireDb: DbProvider, authOptions: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/trash' })
		.get(
			'',
			{
				query: ListTrashQuerySchema,
				response: {
					200: ListTrashResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ request, query }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => TrashService.list(db, actor.userId, query),
					{ requireHuman: true },
				),
		)
		.post(
			'/:entityType/:entityId/restore',
			{
				params: TrashParamsSchema,
				response: {
					200: RestoreTrashResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ request, params }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					async (db, actor) => {
						const { response, projectId } = await TrashService.restoreWithProject(
							db,
							actor.userId,
							params.entityType,
							params.entityId,
						)
						publishRealtimeChange(authOptions.realtimePublisher, actor.userId, {
							type: resolveRealtimeEventType(params.entityType),
							action: 'updated',
							projectId,
							entityId: response.id,
							version: response.version,
						})
						return response
					},
					{ requireHuman: true },
				),
		)
