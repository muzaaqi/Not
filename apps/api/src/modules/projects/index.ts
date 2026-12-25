import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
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
					422: ErrorResponseSchema,
				},
			},
			({ query, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					ProjectsService.list(db, actor.userId, {
						includeArchived: query.include_archived === 'true',
						cursor: query.cursor,
						limit: query.limit,
					}),
				),
		)
		.get(
			'/:projectId',
			{
				params: ProjectParamsSchema,
				response: {
					200: ProjectSchema,
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					ProjectsService.getById(db, actor.userId, params.projectId),
				),
		)
		.post(
			'',
			{
				body: CreateProjectBodySchema,
				response: {
					201: ProjectSchema,
					401: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ body, request, set }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, async (db, actor) => {
					const project = await ProjectsService.create(db, body, actor)
					set.status = 201
					return project
				}),
		)
		.patch(
			'/:projectId',
			{
				params: ProjectParamsSchema,
				body: UpdateProjectBodySchema,
				response: {
					200: ProjectSchema,
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, body, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					ProjectsService.update(db, actor.userId, params.projectId, body),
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
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, query, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					ProjectsService.remove(db, actor.userId, params.projectId, query.expected_version),
				),
		)
