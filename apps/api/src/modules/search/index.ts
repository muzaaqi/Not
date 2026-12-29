import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	type ActorContext,
	type AuthProviderOptions,
	assertActorPermissions,
	PERMISSIONS,
	type PermissionRequirement,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { ForbiddenError } from '../../utils/errors'
import { ErrorResponseSchema, SearchQuerySchema, SearchResponseSchema } from './model'
import { SearchService } from './service'

function canActorAccess(actor: ActorContext, requirements: PermissionRequirement[]): boolean {
	try {
		assertActorPermissions(actor, requirements)
		return true
	} catch {
		return false
	}
}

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
					const canReadTasks = actor.kind !== 'agent' || canActorAccess(actor, PERMISSIONS.tasksRead)
					const canReadNotes = actor.kind !== 'agent' || canActorAccess(actor, PERMISSIONS.notesRead)
					const canReadProjects = actor.kind !== 'agent' || canActorAccess(actor, PERMISSIONS.projectsRead)

					if (query.type === 'tasks' && !canReadTasks) {
						throw new ForbiddenError()
					}
					if (query.type === 'notes' && !canReadNotes) {
						throw new ForbiddenError()
					}
					if (!canReadTasks && !canReadNotes) {
						throw new ForbiddenError()
					}
					return SearchService.search(db, actor.userId, query, {
						allowedProjectIds: actor.allowedProjectIds,
						includeTasks: canReadTasks,
						includeNotes: canReadNotes,
						includeProjectMetadata: canReadProjects,
					})
				},
				{ requireAnyPermission: true },
			),
	)
