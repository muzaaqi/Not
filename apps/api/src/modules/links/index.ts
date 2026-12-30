import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	type AuthProviderOptions,
	assertActorProjectScope,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { PaginationQuerySchema } from '../../utils/pagination'
import { createRealtimeEvent, safePublishRealtime } from '../../utils/realtime'
import { CreateNoteBodySchema, NoteParamsSchema, PaginatedNoteSummariesSchema } from '../notes/model'
import { NotesService } from '../notes/service'
import { PaginatedTasksSchema, TaskParamsSchema } from '../tasks/model'
import { TasksService } from '../tasks/service'
import {
	CreateLinkBodySchema,
	DeletedLinkSchema,
	DeleteLinkQuerySchema,
	ErrorResponseSchema,
	LinkParamsSchema,
	NoteFromTaskResultSchema,
	TaskNoteLinkSchema,
} from './model'
import { LinksService } from './service'

export const linksModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia()
		.get(
			'/tasks/:taskId/notes',
			{
				params: TaskParamsSchema,
				query: PaginationQuerySchema,
				response: {
					200: PaginatedNoteSummariesSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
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
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						return LinksService.listNotesForTask(db, actor.userId, params.taskId, {
							cursor: query.cursor,
							limit: query.limit,
						})
					},
					{ permissions: PERMISSIONS.linksRead },
				),
		)
		.post(
			'/tasks/:taskId/notes',
			{
				params: TaskParamsSchema,
				body: CreateNoteBodySchema,
				response: {
					201: NoteFromTaskResultSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request, set }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						const result = await LinksService.createNoteFromTask(db, params.taskId, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'created',
								projectId: result.note.project_id,
								entityId: result.note.id,
								version: result.note.version,
							}),
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'link.changed',
								action: 'created',
								projectId: result.link.project_id,
								entityId: result.link.id,
								version: result.link.version,
							}),
						)
						set.status = 201
						return result
					},
					{ permissions: PERMISSIONS.linksWrite },
				),
		)
		.get(
			'/notes/:noteId/tasks',
			{
				params: NoteParamsSchema,
				query: PaginationQuerySchema,
				response: {
					200: PaginatedTasksSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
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
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						return LinksService.listTasksForNote(db, actor.userId, params.noteId, {
							cursor: query.cursor,
							limit: query.limit,
						})
					},
					{ permissions: PERMISSIONS.linksRead },
				),
		)
		.post(
			'/links',
			{
				body: CreateLinkBodySchema,
				response: {
					201: TaskNoteLinkSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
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
						const task = await TasksService.getMemberTask(db, actor.userId, body.task_id)
						assertActorProjectScope(actor, task.projectId)
						const note = await NotesService.getMemberNote(db, actor.userId, body.note_id)
						assertActorProjectScope(actor, note.projectId)
						const link = await LinksService.create(db, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'link.changed',
								action: 'created',
								projectId: link.project_id,
								entityId: link.id,
								version: link.version,
							}),
						)
						set.status = 201
						return link
					},
					{ permissions: PERMISSIONS.linksWrite },
				),
		)
		.delete(
			'/links/:linkId',
			{
				params: LinkParamsSchema,
				query: DeleteLinkQuerySchema,
				response: {
					200: DeletedLinkSchema,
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
						const existing = await LinksService.getMemberLink(db, actor.userId, params.linkId)
						assertActorProjectScope(actor, existing.projectId)
						const deleted = await LinksService.remove(
							db,
							actor.userId,
							params.linkId,
							query.expected_version,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'link.changed',
								action: 'deleted',
								projectId: existing.projectId,
								entityId: deleted.id,
								version: deleted.version,
							}),
						)
						return deleted
					},
					{ permissions: PERMISSIONS.linksWrite },
				),
		)
