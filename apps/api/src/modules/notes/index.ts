import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import {
	type AuthProviderOptions,
	assertActorProjectScope,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { createRealtimeEvent, safePublishRealtime } from '../../utils/realtime'
import { assertProjectMember } from '../projects/access'
import {
	CreateNoteBodySchema,
	DeletedNoteSchema,
	DeleteNoteQuerySchema,
	ErrorResponseSchema,
	ListGlobalNotesQuerySchema,
	ListNoteRevisionsQuerySchema,
	ListNoteRevisionsResponseSchema,
	ListProjectNotesQuerySchema,
	MoveNoteBodySchema,
	NoteParamsSchema,
	NoteRevisionParamsSchema,
	NoteRevisionSchema,
	NoteSchema,
	PaginatedNoteSummariesSchema,
	ProjectNotesParamsSchema,
	RestoreNoteRevisionBodySchema,
	UpdateNoteBodySchema,
} from './model'
import { NotesService } from './service'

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
							allowedProjectIds: actor.allowedProjectIds,
						}),
					{ permissions: PERMISSIONS.notesRead },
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
					async (db, actor) => {
						await assertProjectMember(db, actor.userId, params.projectId, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						return NotesService.listByProject(db, actor.userId, params.projectId, {
							cursor: query.cursor,
							limit: query.limit,
						})
					},
					{ permissions: PERMISSIONS.notesRead },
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
						await assertProjectMember(db, actor.userId, params.projectId, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						const note = await NotesService.create(db, params.projectId, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'created',
								projectId: note.project_id,
								entityId: note.id,
								version: note.version,
							}),
						)
						set.status = 201
						return note
					},
					{ permissions: PERMISSIONS.notesWrite },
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						return NotesService.getById(db, actor.userId, params.noteId)
					},
					{ permissions: PERMISSIONS.notesRead },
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						const updated = await NotesService.update(db, actor.userId, params.noteId, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'updated',
								projectId: updated.project_id,
								entityId: updated.id,
								version: updated.version,
							}),
						)
						return updated
					},
					{ permissions: PERMISSIONS.notesWrite },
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						const deleted = await NotesService.remove(
							db,
							actor.userId,
							params.noteId,
							query.expected_version,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'deleted',
								projectId: note.projectId,
								entityId: deleted.id,
								version: deleted.version,
							}),
						)
						return deleted
					},
					{ permissions: PERMISSIONS.notesWrite },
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						await assertProjectMember(db, actor.userId, body.target_project_id, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						const moved = await NotesService.move(
							db,
							actor.userId,
							params.noteId,
							body,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'moved',
								projectId: moved.project_id,
								entityId: moved.id,
								version: moved.version,
							}),
						)
						return moved
					},
					{ permissions: PERMISSIONS.notesWrite },
				),
		)
		.get(
			'/notes/:noteId/revisions',
			{
				params: NoteParamsSchema,
				query: ListNoteRevisionsQuerySchema,
				response: {
					200: ListNoteRevisionsResponseSchema,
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
						return NotesService.listRevisions(db, actor.userId, params.noteId, {
							cursor: query.cursor,
							limit: query.limit,
						})
					},
					{ permissions: PERMISSIONS.notesRead },
				),
		)
		.get(
			'/notes/:noteId/revisions/:revisionId',
			{
				params: NoteRevisionParamsSchema,
				response: {
					200: NoteRevisionSchema,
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						return NotesService.getRevisionById(db, actor.userId, params.noteId, params.revisionId)
					},
					{ permissions: PERMISSIONS.notesRead },
				),
		)
		.post(
			'/notes/:noteId/revisions/:revisionId/restore',
			{
				params: NoteRevisionParamsSchema,
				body: RestoreNoteRevisionBodySchema,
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
					async (db, actor) => {
						const note = await NotesService.getMemberNote(db, actor.userId, params.noteId)
						assertActorProjectScope(actor, note.projectId)
						const restored = await NotesService.restoreRevision(
							db,
							actor.userId,
							params.noteId,
							params.revisionId,
							body.expected_version,
							actor,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'note.changed',
								action: 'updated',
								projectId: restored.project_id,
								entityId: restored.id,
								version: restored.version,
							}),
						)
						return restored
					},
					{ permissions: PERMISSIONS.notesWrite },
				),
		)
