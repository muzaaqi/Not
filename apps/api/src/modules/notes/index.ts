import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import {
	CreateNoteBodySchema,
	DeletedNoteSchema,
	DeleteNoteQuerySchema,
	ErrorResponseSchema,
	ListGlobalNotesQuerySchema,
	ListProjectNotesQuerySchema,
	MoveNoteBodySchema,
	NoteParamsSchema,
	NoteSchema,
	PaginatedNoteSummariesSchema,
	ProjectNotesParamsSchema,
	UpdateNoteBodySchema,
} from './model'
import { NotesService } from './service'

const NOTES_READ = [{ resource: 'notes' as const, action: 'read' as const }]
const NOTES_WRITE = [{ resource: 'notes' as const, action: 'write' as const }]

export const notesModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia()
		.get(
			'/notes',
			{
				query: ListGlobalNotesQuerySchema,
				response: {
					200: PaginatedNoteSummariesSchema,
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
						NotesService.listGlobal(db, actor.userId, {
							includeArchivedProjects: query.include_archived_projects === 'true',
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: NOTES_READ },
				),
		)
		.get(
			'/projects/:projectId/notes',
			{
				params: ProjectNotesParamsSchema,
				query: ListProjectNotesQuerySchema,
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
						NotesService.listByProject(db, actor.userId, params.projectId, {
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: NOTES_READ },
				),
		)
		.post(
			'/projects/:projectId/notes',
			{
				params: ProjectNotesParamsSchema,
				body: CreateNoteBodySchema,
				response: {
					201: NoteSchema,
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
						const note = await NotesService.create(db, params.projectId, body, actor)
						set.status = 201
						return note
					},
					{ permissions: NOTES_WRITE },
				),
		)
		.get(
			'/notes/:noteId',
			{
				params: NoteParamsSchema,
				response: {
					200: NoteSchema,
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
					(db, actor) => NotesService.getById(db, actor.userId, params.noteId),
					{ permissions: NOTES_READ },
				),
		)
		.patch(
			'/notes/:noteId',
			{
				params: NoteParamsSchema,
				body: UpdateNoteBodySchema,
				response: {
					200: NoteSchema,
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
					(db, actor) => NotesService.update(db, actor.userId, params.noteId, body),
					{ permissions: NOTES_WRITE },
				),
		)
		.delete(
			'/notes/:noteId',
			{
				params: NoteParamsSchema,
				query: DeleteNoteQuerySchema,
				response: {
					200: DeletedNoteSchema,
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
					(db, actor) => NotesService.remove(db, actor.userId, params.noteId, query.expected_version),
					{ permissions: NOTES_WRITE },
				),
		)
		.post(
			'/notes/:noteId/move',
			{
				params: NoteParamsSchema,
				body: MoveNoteBodySchema,
				response: {
					200: NoteSchema,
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
					(db, actor) => NotesService.move(db, actor.userId, params.noteId, body),
					{ permissions: NOTES_WRITE },
				),
		)
