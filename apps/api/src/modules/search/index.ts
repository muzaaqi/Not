import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	assertActorPermissions,
	type AuthProviderOptions,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { ForbiddenError } from '../../utils/errors'
import { ErrorResponseSchema, SearchQuerySchema, SearchResponseSchema } from './model'
import { SearchService } from './service'

export const searchModule = (acquireDb: DbProvider, authOptions: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/search' }).get(
		'',
		{
			query: SearchQuerySchema,
			response: {
				200: SearchResponseSchema,
				401: ErrorResponseSchema,
				403: ErrorResponseSchema,
				404: ErrorResponseSchema,
				422: ErrorResponseSchema,
				429: ErrorResponseSchema,
			},
		},
		({ request, query }) =>
			withAuthenticatedDb(
				acquireDb,
				request.headers,
				authOptions,
				(db, actor) => {
					let canReadTasks = true
					let canReadNotes = true
					if (actor.kind === 'agent') {
						try {
							assertActorPermissions(actor, PERMISSIONS.tasksRead)
						} catch {
							canReadTasks = false
						}
						try {
							assertActorPermissions(actor, PERMISSIONS.notesRead)
						} catch {
							canReadNotes = false
						}
						if (query.type === 'tasks' && !canReadTasks) {
							throw new ForbiddenError()
						}
						if (query.type === 'notes' && !canReadNotes) {
							throw new ForbiddenError()
						}
						if (!canReadTasks && !canReadNotes) {
							throw new ForbiddenError()
						}
					}
					return SearchService.search(db, actor.userId, query, {
						allowedProjectIds: actor.allowedProjectIds,
						includeTasks: canReadTasks,
						includeNotes: canReadNotes,
					})
				},
				{ requireAnyPermission: true },
			),
	)
