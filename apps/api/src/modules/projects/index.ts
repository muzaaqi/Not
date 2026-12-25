import { Elysia } from 'elysia'
import { z } from 'zod'
import type { Db, DbProvider } from '../../db/client'
import { withDb } from '../../db/with-db'
import { type ActorContext, resolveActor, UnauthorizedError } from '../../middleware/auth'
import type { AuthConfig } from '../../utils/env'
import { CreateProjectBodySchema, ProjectSchema } from './model'
import { ProjectsService } from './service'

export type ProjectsModuleOptions = {
	authConfig?: AuthConfig
	getAuthConfig?: () => Promise<AuthConfig | undefined>
	resolveActorOverride?: (db: Db, headers: Headers) => Promise<ActorContext | null>
}

const ProjectParamsSchema = z.object({
	projectId: z.uuid(),
})

async function requireActor(
	db: Db,
	headers: Headers,
	options: ProjectsModuleOptions,
): Promise<ActorContext> {
	if (options.resolveActorOverride) {
		const actor = await options.resolveActorOverride(db, headers)
		if (!actor) throw new UnauthorizedError()
		return actor
	}
	const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
	if (!authConfig) throw new UnauthorizedError()
	const actor = await resolveActor(db, headers, authConfig)
	if (!actor) throw new UnauthorizedError()
	return actor
}

export const projectsModule = (acquireDb: DbProvider, options: ProjectsModuleOptions = {}) =>
	new Elysia({ prefix: '/projects' })
		.get('', { response: z.array(ProjectSchema) }, ({ request }) =>
			withDb(acquireDb, async (db) => {
				const actor = await requireActor(db, request.headers, options)
				return ProjectsService.list(db, actor.userId)
			}),
		)
		.get('/:projectId', { params: ProjectParamsSchema, response: ProjectSchema }, ({ params, request }) =>
			withDb(acquireDb, async (db) => {
				const actor = await requireActor(db, request.headers, options)
				return ProjectsService.getById(db, actor.userId, params.projectId)
			}),
		)
		.post('', { body: CreateProjectBodySchema, response: ProjectSchema }, ({ body, request }) =>
			withDb(acquireDb, async (db) => {
				const actor = await requireActor(db, request.headers, options)
				return ProjectsService.create(db, body, actor)
			}),
		)
