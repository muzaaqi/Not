import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import { createRealtimeEvent, safePublishRealtime } from '../../utils/realtime'
import {
	AgentActivityParamsSchema,
	AgentActivitySchema,
	ErrorResponseSchema,
	ListAgentActivityQuerySchema,
	PaginatedAgentActivitySchema,
} from './model'
import { AgentActivityService } from './service'

export const agentActivityModule = (acquireDb: DbProvider, authOptions: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/agent-activity' })
		.get(
			'',
			{
				query: ListAgentActivityQuerySchema,
				response: {
					200: PaginatedAgentActivitySchema,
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
					(db, actor) =>
						AgentActivityService.list(db, actor.userId, {
							projectId: query.project_id,
							limit: query.limit,
							cursor: query.cursor,
						}),
					{ requireHuman: true },
				),
		)
		.post(
			'/:activityId/revert',
			{
				params: AgentActivityParamsSchema,
				response: {
					200: AgentActivitySchema,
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
						const reverted = await AgentActivityService.revert(db, actor.userId, params.activityId, actor)
						safePublishRealtime(
							authOptions.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type:
									reverted.entity_type === 'project'
										? 'project.changed'
										: reverted.entity_type === 'task'
											? 'task.changed'
											: reverted.entity_type === 'note'
												? 'note.changed'
												: 'link.changed',
								action: 'reverted',
								projectId: reverted.project_id,
								entityId: reverted.entity_id,
							}),
						)
						return reverted
					},
					{ requireHuman: true },
				),
		)
