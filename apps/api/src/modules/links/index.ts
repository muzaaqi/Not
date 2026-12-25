import { Elysia } from 'elysia'
import { z } from 'zod'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import { NoteParamsSchema, NoteSchema } from '../notes/model'
import { TaskParamsSchema, TaskSchema } from '../tasks/model'
import {
	CreateLinkBodySchema,
	CreateNoteFromTaskBodySchema,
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
				response: {
					200: z.array(NoteSchema),
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					LinksService.listNotesForTask(db, actor.userId, params.taskId),
				),
		)
		.post(
			'/tasks/:taskId/notes',
			{
				params: TaskParamsSchema,
				body: CreateNoteFromTaskBodySchema,
				response: {
					201: NoteFromTaskResultSchema,
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, body, request, set }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, async (db, actor) => {
					const result = await LinksService.createNoteFromTask(db, params.taskId, body, actor)
					set.status = 201
					return result
				}),
		)
		.get(
			'/notes/:noteId/tasks',
			{
				params: NoteParamsSchema,
				response: {
					200: z.array(TaskSchema),
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					LinksService.listTasksForNote(db, actor.userId, params.noteId),
				),
		)
		.post(
			'/links',
			{
				body: CreateLinkBodySchema,
				response: {
					201: TaskNoteLinkSchema,
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ body, request, set }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, async (db, actor) => {
					const link = await LinksService.create(db, body, actor)
					set.status = 201
					return link
				}),
		)
		.delete(
			'/links/:linkId',
			{
				params: LinkParamsSchema,
				query: DeleteLinkQuerySchema,
				response: {
					200: DeletedLinkSchema,
					401: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ params, query, request }) =>
				withAuthenticatedDb(acquireDb, request.headers, options, (db, actor) =>
					LinksService.remove(db, actor.userId, params.linkId, query.expected_version),
				),
		)
