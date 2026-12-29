import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	assertActorProjectScope,
	type AuthProviderOptions,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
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
						return ProjectsService.update(db, actor.userId, params.projectId, body)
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
						return ProjectsService.remove(db, actor.userId, params.projectId, query.expected_version)
					},
					{ permissions: PERMISSIONS.projectsWrite },
				),
		)
