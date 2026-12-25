import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import { PaginationQuerySchema } from '../../utils/pagination'
import { CreateNoteBodySchema, NoteParamsSchema, PaginatedNoteSummariesSchema } from '../notes/model'
import { PaginatedTasksSchema, TaskParamsSchema } from '../tasks/model'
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

const LINKS_READ = [
	{ resource: 'tasks' as const, action: 'read' as const },
	{ resource: 'notes' as const, action: 'read' as const },
]
const LINKS_WRITE = [
	{ resource: 'tasks' as const, action: 'write' as const },
	{ resource: 'notes' as const, action: 'write' as const },
]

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
					(db, actor) =>
						LinksService.listNotesForTask(db, actor.userId, params.taskId, {
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: LINKS_READ },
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
						const result = await LinksService.createNoteFromTask(db, params.taskId, body, actor)
						set.status = 201
						return result
					},
					{ permissions: LINKS_WRITE },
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
					(db, actor) =>
						LinksService.listTasksForNote(db, actor.userId, params.noteId, {
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: LINKS_READ },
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
						const link = await LinksService.create(db, body, actor)
						set.status = 201
						return link
					},
					{ permissions: LINKS_WRITE },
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
					(db, actor) => LinksService.remove(db, actor.userId, params.linkId, query.expected_version),
					{ permissions: LINKS_WRITE },
				),
		)
