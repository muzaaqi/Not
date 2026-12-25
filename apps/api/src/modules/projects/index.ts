import { Elysia } from 'elysia'
import { z } from 'zod'
import type { DbProvider } from '../../db/client'
import { withDb } from '../../db/with-db'
import {
	type ActorContext,
	type AuthProviderOptions,
	resolveActor,
	UnauthorizedError,
} from '../../middleware/auth'
import type { AuthConfig } from '../../utils/env'
import { CreateProjectBodySchema, ErrorResponseSchema, ProjectParamsSchema, ProjectSchema } from './model'
import { ProjectsService } from './service'

async function resolveConfiguredAuth(options: AuthProviderOptions): Promise<AuthConfig | undefined> {
	return options.authConfig ?? (await options.getAuthConfig?.())
}

async function withAuthenticatedDb<Result>(
	acquireDb: DbProvider,
	headers: Headers,
	options: AuthProviderOptions,
	work: (db: Parameters<typeof ProjectsService.list>[0], actor: ActorContext) => Promise<Result>,
): Promise<Result> {
	const resolveActorOverride = options.resolveActorOverride
	if (resolveActorOverride) {
		return withDb(acquireDb, async (db) => {
			const actor = await resolveActorOverride(db, headers)
			if (!actor) throw new UnauthorizedError()
			return work(db, actor)
		})
	}
	const authConfig = await resolveConfiguredAuth(options)
	if (!authConfig) throw new UnauthorizedError()
	const trustedOrigins = options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	return withDb(acquireDb, async (db) => {
		const actor = await resolveActor(db, headers, authConfig, trustedOrigins)
		if (!actor) throw new UnauthorizedError()
		return work(db, actor)
	})
}

export const projectsModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/projects' })
		.get(
			'',
			{
				response: {
					200: z.array(ProjectSchema),
					401: ErrorResponseSchema,
				},
			},
			({ request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					ProjectsService.list(db, actor.userId),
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
