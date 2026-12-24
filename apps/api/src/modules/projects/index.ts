import { Elysia } from 'elysia'
import { z } from 'zod'
import type { DbProvider } from '../../db/client'
import { withDb } from '../../db/with-db'
import { CreateProjectBodySchema, ProjectSchema } from './model'
import { ProjectsService } from './service'

/**
 * Project routes: definitions only, no business logic.
 * Elysia 2 argument order is (path, hook, handler).
 * Collection routes use an empty path so the URL is exactly /projects (no trailing slash).
 *
 * Used in: src/app.ts
 */
export const projectsModule = (acquireDb: DbProvider) =>
	new Elysia({ prefix: '/projects' })
		.get('', { response: z.array(ProjectSchema) }, () => withDb(acquireDb, (db) => ProjectsService.list(db)))
		.post('', { body: CreateProjectBodySchema, response: ProjectSchema }, ({ body }) =>
			withDb(acquireDb, (db) => ProjectsService.create(db, body)),
		)
