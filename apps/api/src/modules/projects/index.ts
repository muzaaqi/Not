import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	type AuthProviderOptions,
	assertActorProjectScope,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { createRealtimeEvent, safePublishRealtime } from '../../utils/realtime'
import {
	CreateProjectBodySchema,
	DeletedProjectSchema,
	DeleteProjectQuerySchema,
	ErrorResponseSchema,
	ListProjectsQuerySchema,
	PaginatedProjectsSchema,
	ProjectParamsSchema,
	ProjectSchema,
	UpdateProjectBodySchema,
} from './model'
import { ProjectsService } from './service'

export const projectsModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/projects' })
		.get(
			'',
			{
				query: ListProjectsQuerySchema,
				response: {
					200: PaginatedProjectsSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ query, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) =>
						ProjectsService.list(db, actor.userId, {
							includeArchived: query.include_archived === 'true',
							cursor: query.cursor,
							limit: query.limit,
							allowedProjectIds: actor.allowedProjectIds,
						}),
					{ permissions: PERMISSIONS.projectsRead },
				),
		)
		.get(
			'/:projectId',
			{
				params: ProjectParamsSchema,
				response: {
					200: ProjectSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const project = await ProjectsService.getById(db, actor.userId, params.projectId)
						assertActorProjectScope(actor, project.id)
						return project
					},
					{ permissions: PERMISSIONS.projectsRead },
				),
		)
		.post(
			'',
			{
				body: CreateProjectBodySchema,
				response: {
					201: ProjectSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ body, request, set }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const project = await ProjectsService.create(db, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'project.changed',
								action: 'created',
								projectId: project.id,
								entityId: project.id,
								version: project.version,
							}),
						)
						set.status = 201
						return project
					},
					{ permissions: PERMISSIONS.projectsWrite },
				),
		)
		.patch(
			'/:projectId',
			{
				params: ProjectParamsSchema,
				body: UpdateProjectBodySchema,
				response: {
					200: ProjectSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						await ProjectsService.getById(db, actor.userId, params.projectId)
						assertActorProjectScope(actor, params.projectId)
						const updated = await ProjectsService.update(db, actor.userId, params.projectId, body)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'project.changed',
								action: 'updated',
								projectId: updated.id,
								entityId: updated.id,
								version: updated.version,
							}),
						)
						return updated
					},
					{ permissions: PERMISSIONS.projectsWrite },
				),
		)
		.delete(
			'/:projectId',
			{
				params: ProjectParamsSchema,
				query: DeleteProjectQuerySchema,
				response: {
					200: DeletedProjectSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, query, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						await ProjectsService.getById(db, actor.userId, params.projectId)
						assertActorProjectScope(actor, params.projectId)
						const deleted = await ProjectsService.remove(
							db,
							actor.userId,
							params.projectId,
							query.expected_version,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'project.changed',
								action: 'deleted',
								projectId: params.projectId,
								entityId: deleted.id,
								version: deleted.version,
							}),
						)
						return deleted
					},
					{ permissions: PERMISSIONS.projectsWrite },
				),
		)
