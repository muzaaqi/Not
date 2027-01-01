import { and, count, desc, eq, inArray, isNotNull, isNull, lt, ne, type SQL, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../../db/client'
import { noteRevisions, notes, projectMembers, projects, taskNoteLinks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import type { CardColor } from '../../utils/card-color'
import { ConflictError, HttpError, UnprocessableError, versionConflictError } from '../../utils/errors'
import {
	buildPinnedUpdatedIdCursorCondition,
	decodeCursor,
	encodeCursor,
	formatNullablePgTimestampCursorSql,
	formatPgTimestampCursorSql,
	PinnedUpdatedIdCursorSchema,
	paginateRows,
	resolveNullableTimestampCursor,
	resolvePageLimit,
	resolveTimestampCursor,
} from '../../utils/pagination'
import { LinksService } from '../links/service'
import { assertProjectMember, buildAllowedProjectIdsCondition } from '../projects/access'
import {
	type AppendNoteBody,
	type CreateNoteBody,
	type DeletedNote,
	type ListNoteRevisionsResponse,
	MAX_NOTE_BODY_CHARS,
	type MoveNoteBody,
	NOTE_BODY_PREVIEW_LENGTH,
	type Note,
	type NoteRevision,
	type NoteSummary,
	type PaginatedNoteSummaries,
	type UpdateNoteBody,
} from './model'

export function buildAppendedMarkdown(existingBody: string, content: string, separator = '\n\n'): string {
	const nextBody = existingBody.length === 0 ? content : `${existingBody}${separator}${content}`
	if (nextBody.length > MAX_NOTE_BODY_CHARS) {
		throw new UnprocessableError(
			`Appended note body exceeds maximum length of ${MAX_NOTE_BODY_CHARS} characters`,
		)
	}
	return nextBody
}

export async function insertNoteRevision(
	transaction: Db,
	existing: NoteWireRow,
	actor: ActorContext,
	now: Date,
): Promise<void> {
	const [latest] = await transaction
		.select({
			maxRevision: sql<number>`coalesce(max(${noteRevisions.revisionNumber}), 0)::int`,
		})
		.from(noteRevisions)
		.where(eq(noteRevisions.noteId, existing.id))
	const nextRevisionNumber = (latest?.maxRevision ?? 0) + 1
	await transaction.insert(noteRevisions).values({
		noteId: existing.id,
		revisionNumber: nextRevisionNumber,
		title: existing.title,
		bodyMarkdown: existing.bodyMarkdown,
		createdBy: actor.kind,
		createdByUserId: actor.userId,
		createdByApiKeyId: actor.apiKeyId,
		createdByLabel: actor.label,
		createdAt: now,
	})
}

export class NoteNotFoundError extends HttpError {
	constructor(message = 'Note not found') {
		super(404, message, 'NoteNotFoundError')
	}
}

type NoteBaseWireRow = Pick<
	typeof notes.$inferSelect,
	| 'id'
	| 'projectId'
	| 'title'
	| 'color'
	| 'pinnedAt'
	| 'isContext'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

type NoteWireRow = NoteBaseWireRow & Pick<typeof notes.$inferSelect, 'bodyMarkdown'>
type NoteSummaryWireRow = NoteBaseWireRow & {
	bodyPreview: string
	pinnedAtCursor?: string | null
	updatedAtCursor?: string
}

const noteBaseSelect = {
	id: notes.id,
	projectId: notes.projectId,
	title: notes.title,
	color: notes.color,
	pinnedAt: notes.pinnedAt,
	isContext: notes.isContext,
	createdBy: notes.createdBy,
	createdByLabel: notes.createdByLabel,
	createdAt: notes.createdAt,
	updatedAt: notes.updatedAt,
	version: notes.version,
}

const noteSelect = {
	...noteBaseSelect,
	bodyMarkdown: notes.bodyMarkdown,
}

const noteSummarySelect = {
	...noteBaseSelect,
	bodyPreview: sql<string>`left(${notes.bodyMarkdown}, ${NOTE_BODY_PREVIEW_LENGTH})`,
	pinnedAtCursor: formatNullablePgTimestampCursorSql(notes.pinnedAt),
	updatedAtCursor: formatPgTimestampCursorSql(notes.updatedAt),
}

export function toNote(row: NoteWireRow): Note {
	return {
		id: row.id,
		project_id: row.projectId,
		title: row.title,
		body_markdown: row.bodyMarkdown,
		color: row.color,
		pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
		is_context: row.isContext,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

function toNoteSummary(row: NoteSummaryWireRow): NoteSummary {
	return {
		id: row.id,
		project_id: row.projectId,
		title: row.title,
		body_preview: row.bodyPreview,
		color: row.color,
		pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
		is_context: row.isContext,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

function encodeNoteCursor(note: NoteSummaryWireRow): string {
	return encodeCursor({
		pinned_at: resolveNullableTimestampCursor(note.pinnedAtCursor, note.pinnedAt),
		updated_at: resolveTimestampCursor(note.updatedAtCursor, note.updatedAt),
		id: note.id,
	})
}

function paginateNoteSummaries(rows: NoteSummaryWireRow[], limit: number): PaginatedNoteSummaries {
	return paginateRows(rows, limit, toNoteSummary, encodeNoteCursor)
}

function buildNoteCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, PinnedUpdatedIdCursorSchema)
	return buildPinnedUpdatedIdCursorCondition(
		{ pinnedAt: notes.pinnedAt, updatedAt: notes.updatedAt, id: notes.id },
		cursor,
	)
}

async function requireMemberNote(
	db: Db,
	userId: string,
	noteId: string,
	options: { lock?: 'share' | 'update' } = {},
): Promise<NoteWireRow> {
	const baseQuery = db
		.select(noteSelect)
		.from(notes)
		.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
		.innerJoin(projects, eq(projects.id, notes.projectId))
		.where(
			and(
				eq(notes.id, noteId),
				eq(projectMembers.userId, userId),
				isNull(notes.deletedAt),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			),
		)
		.limit(1)

	const [row] = await (options.lock === 'share'
		? baseQuery.for('share', { of: [notes, projectMembers, projects] })
		: options.lock === 'update'
			? baseQuery.for('update', { of: notes })
			: baseQuery)
	if (!row) throw new NoteNotFoundError()
	return row
}

async function clearProjectContextNote(
	transaction: Db,
	projectId: string,
	exceptNoteId: string | null,
	now: Date,
): Promise<void> {
	const conditions: SQL[] = [
		eq(notes.projectId, projectId),
		eq(notes.isContext, true),
		isNull(notes.deletedAt),
	]
	if (exceptNoteId !== null) {
		conditions.push(ne(notes.id, exceptNoteId))
	}
	await transaction
		.update(notes)
		.set({
			isContext: false,
			updatedAt: now,
			version: sql`${notes.version} + 1`,
		})
		.where(and(...conditions))
}

async function insertNoteRow(
	db: Db,
	projectId: string,
	body: CreateNoteBody,
	actor: ActorContext,
	now: Date,
): Promise<Note> {
	if (body.is_context === true) {
		await clearProjectContextNote(db, projectId, null, now)
	}
	const [created] = await db
		.insert(notes)
		.values({
			projectId,
			title: body.title,
			bodyMarkdown: body.body_markdown ?? '',
			color: body.color ?? null,
			pinnedAt: body.pinned ? now : null,
			isContext: body.is_context === true,
			createdBy: actor.kind,
			createdByUserId: actor.userId,
			createdByApiKeyId: actor.apiKeyId,
			createdByLabel: actor.label,
		})
		.returning(noteSelect)
	if (!created) throw new Error('Failed to create note')
	return toNote(created)
}

export const NotesService = {
	getMemberNote: async (
		db: Db,
		userId: string,
		noteId: string,
		options: { lock?: 'share' | 'update' } = {},
	): Promise<{ id: string; projectId: string }> => {
		const row = await requireMemberNote(db, userId, noteId, options)
		return { id: row.id, projectId: row.projectId }
	},

	listActiveByIdsInProject: async (
		db: Db,
		projectId: string,
		noteIds: string[],
		options: { cursor?: string; limit?: number } = {},
	): Promise<PaginatedNoteSummaries> => {
		const limit = resolvePageLimit(options.limit)
		const cursorCondition =
			options.cursor !== undefined ? buildNoteCursorCondition(options.cursor) : undefined
		if (noteIds.length === 0) return { items: [], next_cursor: null }
		const conditions: SQL[] = [
			eq(notes.projectId, projectId),
			inArray(notes.id, noteIds),
			isNull(notes.deletedAt),
		]
		if (cursorCondition !== undefined) {
			conditions.push(cursorCondition)
		}
		const rows = await db
			.select(noteSummarySelect)
			.from(notes)
			.where(and(...conditions))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt), desc(notes.id))
			.limit(limit + 1)
		return paginateNoteSummaries(rows, limit)
	},

	createInProject: async (
		transaction: Db,
		projectId: string,
		body: CreateNoteBody,
		actor: ActorContext,
		now: Date,
	): Promise<Note> => insertNoteRow(transaction, projectId, body, actor, now),

	listGlobal: async (
		db: Db,
		userId: string,
		options: {
			includeArchivedProjects?: boolean
			cursor?: string
			limit?: number
			allowedProjectIds?: string[] | null
		} = {},
	): Promise<PaginatedNoteSummaries> => {
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [
			eq(projectMembers.userId, userId),
			isNull(notes.deletedAt),
			isNull(projectMembers.deletedAt),
			isNull(projects.deletedAt),
		]
		const scopeCondition = buildAllowedProjectIdsCondition(notes.projectId, options.allowedProjectIds)
		if (scopeCondition) {
			conditions.push(scopeCondition)
		}
		if (!options.includeArchivedProjects) {
			conditions.push(isNull(projects.archivedAt))
		}
		if (options.cursor !== undefined) {
			conditions.push(buildNoteCursorCondition(options.cursor))
		}
		const rows = await db
			.select(noteSummarySelect)
			.from(notes)
			.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
			.innerJoin(projects, eq(projects.id, notes.projectId))
			.where(and(...conditions))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt), desc(notes.id))
			.limit(limit + 1)
		return paginateNoteSummaries(rows, limit)
	},

	listByProject: async (
		db: Db,
		userId: string,
		projectId: string,
		options: { cursor?: string; limit?: number; excludeNoteId?: string } = {},
	): Promise<PaginatedNoteSummaries> => {
		await assertProjectMember(db, userId, projectId)
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [eq(notes.projectId, projectId), isNull(notes.deletedAt)]
		if (options.excludeNoteId !== undefined) {
			conditions.push(ne(notes.id, options.excludeNoteId))
		}
		if (options.cursor !== undefined) {
			conditions.push(buildNoteCursorCondition(options.cursor))
		}
		const rows = await db
			.select(noteSummarySelect)
			.from(notes)
			.where(and(...conditions))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt), desc(notes.id))
			.limit(limit + 1)
		return paginateNoteSummaries(rows, limit)
	},

	getById: async (db: Db, userId: string, noteId: string): Promise<Note> => {
		const row = await requireMemberNote(db, userId, noteId)
		return toNote(row)
	},

	create: async (db: Db, projectId: string, body: CreateNoteBody, actor: ActorContext): Promise<Note> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, actor.userId, projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds: actor.allowedProjectIds,
			})
			return insertNoteRow(transaction, projectId, body, actor, now)
		})
	},

	update: async (
		db: Db,
		userId: string,
		noteId: string,
		body: UpdateNoteBody,
		actor?: ActorContext,
	): Promise<Note> => {
		const initial = await requireMemberNote(db, userId, noteId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds: actor?.allowedProjectIds,
			})
			const existing = await requireMemberNote(transaction, userId, noteId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Note was moved concurrently')
			}
			const contentChanged =
				(body.title !== undefined && body.title !== existing.title) ||
				(body.body_markdown !== undefined && body.body_markdown !== existing.bodyMarkdown)
			const patch: Omit<Partial<typeof notes.$inferInsert>, 'version'> & {
				version: ReturnType<typeof sql>
			} = {
				updatedAt: now,
				version: sql`${notes.version} + 1`,
			}
			if (body.title !== undefined) patch.title = body.title
			if (body.body_markdown !== undefined) patch.bodyMarkdown = body.body_markdown
			if (body.color !== undefined) patch.color = body.color
			if (body.pinned !== undefined) patch.pinnedAt = body.pinned ? (existing.pinnedAt ?? now) : null
			if (body.is_context === true) {
				await clearProjectContextNote(transaction, existing.projectId, noteId, now)
				patch.isContext = true
			} else if (body.is_context === false) {
				patch.isContext = false
			}

			const [updated] = await transaction
				.update(notes)
				.set(patch)
				.where(
					and(
						eq(notes.id, noteId),
						eq(notes.projectId, existing.projectId),
						isNull(notes.deletedAt),
						eq(notes.version, body.expected_version),
					),
				)
				.returning(noteSelect)

			if (!updated) throw versionConflictError(existing.version)
			if (contentChanged && actor) {
				await insertNoteRevision(transaction, existing, actor, now)
			}
			return toNote(updated)
		})
	},

	append: async (
		db: Db,
		userId: string,
		noteId: string,
		body: AppendNoteBody,
		actor: ActorContext,
	): Promise<{ note: Note; before: { title: string; body_markdown: string } }> => {
		const initial = await requireMemberNote(db, userId, noteId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds: actor.allowedProjectIds,
			})
			const existing = await requireMemberNote(transaction, userId, noteId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Note was moved concurrently')
			}
			if (existing.version !== body.expected_version) {
				throw versionConflictError(existing.version)
			}
			const nextBody = buildAppendedMarkdown(existing.bodyMarkdown, body.content, body.separator)
			await insertNoteRevision(transaction, existing, actor, now)
			const [updated] = await transaction
				.update(notes)
				.set({
					bodyMarkdown: nextBody,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(
					and(
						eq(notes.id, noteId),
						eq(notes.projectId, existing.projectId),
						isNull(notes.deletedAt),
						eq(notes.version, body.expected_version),
					),
				)
				.returning(noteSelect)
			if (!updated) throw versionConflictError(existing.version)
			return {
				note: toNote(updated),
				before: {
					title: existing.title,
					body_markdown: existing.bodyMarkdown,
				},
			}
		})
	},

	move: async (
		db: Db,
		userId: string,
		noteId: string,
		body: MoveNoteBody,
		allowedProjectIds?: string[] | null,
	): Promise<Note> => {
		const current = await requireMemberNote(db, userId, noteId)
		await assertProjectMember(db, userId, body.target_project_id, { allowedProjectIds })
		if (body.target_project_id === current.projectId) {
			throw new ConflictError('Note is already in the target project')
		}
		if (current.version !== body.expected_version) {
			throw versionConflictError(current.version)
		}

		const now = new Date()
		const projectIdsToLock = [current.projectId, body.target_project_id].sort()
		return db.transaction(async (transaction) => {
			for (const projectIdToLock of projectIdsToLock) {
				await assertProjectMember(transaction, userId, projectIdToLock, {
					lock: 'share',
					requireUnarchived: true,
					allowedProjectIds,
				})
			}
			const lockedNote = await requireMemberNote(transaction, userId, noteId, { lock: 'update' })
			if (lockedNote.projectId !== current.projectId) {
				throw new ConflictError('Note was moved concurrently')
			}
			if (lockedNote.version !== body.expected_version) {
				throw versionConflictError(lockedNote.version)
			}

			await LinksService.softDeleteActiveLinksForNote(transaction, noteId, now)

			const [moved] = await transaction
				.update(notes)
				.set({
					projectId: body.target_project_id,
					isContext: false,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(
					and(
						eq(notes.id, noteId),
						eq(notes.projectId, lockedNote.projectId),
						isNull(notes.deletedAt),
						eq(notes.version, body.expected_version),
					),
				)
				.returning(noteSelect)

			if (!moved) throw versionConflictError(lockedNote.version)
			return toNote(moved)
		})
	},

	remove: async (
		db: Db,
		userId: string,
		noteId: string,
		expectedVersion: number,
		allowedProjectIds?: string[] | null,
	): Promise<DeletedNote> => {
		const initial = await requireMemberNote(db, userId, noteId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds,
			})
			const existing = await requireMemberNote(transaction, userId, noteId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Note was moved concurrently')
			}
			const [deleted] = await transaction
				.update(notes)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(
					and(
						eq(notes.id, noteId),
						eq(notes.projectId, existing.projectId),
						isNull(notes.deletedAt),
						eq(notes.version, expectedVersion),
					),
				)
				.returning({
					id: notes.id,
					deletedAt: notes.deletedAt,
					version: notes.version,
				})

			if (!deleted?.deletedAt) throw versionConflictError(existing.version)
			await LinksService.softDeleteActiveLinksForNote(transaction, noteId, now)

			return {
				id: deleted.id,
				deleted_at: deleted.deletedAt.toISOString(),
				version: deleted.version,
			}
		})
	},

	softDeleteForRevert: async (
		transaction: Db,
		projectId: string,
		noteId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentNote] = await transaction
			.select({ id: notes.id, version: notes.version })
			.from(notes)
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNull(notes.deletedAt)))
			.limit(1)
			.for('update')
		if (!currentNote) {
			throw new ConflictError('Note is no longer available in this project to revert')
		}
		if (currentNote.version !== expectedAfterVersion) {
			throw new ConflictError('Note was modified after this agent action')
		}
		await transaction
			.update(notes)
			.set({ deletedAt: now, updatedAt: now, version: sql`${notes.version} + 1` })
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNull(notes.deletedAt)))
		await LinksService.softDeleteActiveLinksForNote(transaction, noteId, now)
	},

	restoreSnapshotForRevert: async (
		transaction: Db,
		projectId: string,
		noteId: string,
		snapshot: {
			title?: string
			body_markdown: string
			color?: CardColor | null
			pinned_at?: string | null
		},
		expectedAfterVersion: number | undefined,
		actor: ActorContext,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentNote] = await transaction
			.select(noteSelect)
			.from(notes)
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNull(notes.deletedAt)))
			.limit(1)
			.for('update')
		if (!currentNote) {
			throw new ConflictError('Note is no longer available in this project to revert')
		}
		if (currentNote.version !== expectedAfterVersion) {
			throw new ConflictError('Note was modified after this agent action')
		}
		await insertNoteRevision(transaction, currentNote, actor, now)
		const patch: Omit<Partial<typeof notes.$inferInsert>, 'version'> & {
			version: ReturnType<typeof sql>
		} = {
			title: snapshot.title ?? currentNote.title,
			bodyMarkdown: snapshot.body_markdown,
			updatedAt: now,
			version: sql`${notes.version} + 1`,
		}
		if (snapshot.title !== undefined && snapshot.title.trim().length === 0) {
			throw new ConflictError('Invalid snapshot title for revert')
		}
		if (snapshot.color !== undefined) {
			patch.color = snapshot.color
		}
		if (snapshot.pinned_at !== undefined) {
			if (snapshot.pinned_at === null) {
				patch.pinnedAt = null
			} else {
				const parsedDate = z.iso.datetime().safeParse(snapshot.pinned_at)
				if (!parsedDate.success) {
					throw new ConflictError('Invalid snapshot pinned_at for revert')
				}
				patch.pinnedAt = new Date(parsedDate.data)
			}
		}
		await transaction
			.update(notes)
			.set(patch)
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNull(notes.deletedAt)))
	},

	restoreDeletedForRevert: async (
		transaction: Db,
		projectId: string,
		noteId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [deletedNote] = await transaction
			.select({ id: notes.id, version: notes.version })
			.from(notes)
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNotNull(notes.deletedAt)))
			.limit(1)
			.for('update')
		if (!deletedNote) {
			throw new ConflictError('Note is no longer available in this project to revert')
		}
		if (deletedNote.version !== expectedAfterVersion) {
			throw new ConflictError('Note was modified after this agent action')
		}
		await transaction
			.update(notes)
			.set({
				deletedAt: null,
				updatedAt: now,
				version: sql`${notes.version} + 1`,
			})
			.where(and(eq(notes.id, noteId), eq(notes.projectId, projectId), isNotNull(notes.deletedAt)))
	},

	getProjectContextNote: async (db: Db, userId: string, projectId: string): Promise<Note | null> => {
		await assertProjectMember(db, userId, projectId)
		const [row] = await db
			.select(noteSelect)
			.from(notes)
			.where(and(eq(notes.projectId, projectId), isNull(notes.deletedAt), eq(notes.isContext, true)))
			.orderBy(desc(notes.updatedAt), desc(notes.id))
			.limit(1)
		return row ? toNote(row) : null
	},

	countDeleteImpact: async (
		db: Db,
		userId: string,
		noteId: string,
		allowedProjectIds?: string[] | null,
	): Promise<{ affectedLinkCount: number }> => {
		const existing = await requireMemberNote(db, userId, noteId)
		await assertProjectMember(db, userId, existing.projectId, { allowedProjectIds })
		const [linkCountRow] = await db
			.select({ total: count() })
			.from(taskNoteLinks)
			.where(and(eq(taskNoteLinks.noteId, noteId), isNull(taskNoteLinks.deletedAt)))
		return { affectedLinkCount: Number(linkCountRow?.total ?? 0) }
	},

	listRevisions: async (
		db: Db,
		userId: string,
		noteId: string,
		options: { cursor?: string; limit?: number } = {},
	): Promise<ListNoteRevisionsResponse> => {
		await requireMemberNote(db, userId, noteId)
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [eq(noteRevisions.noteId, noteId)]
		if (options.cursor !== undefined) {
			const decoded = decodeCursor(options.cursor, z.object({ revision_number: z.number().int().min(1) }))
			conditions.push(lt(noteRevisions.revisionNumber, decoded.revision_number))
		}
		const rows = await db
			.select({
				id: noteRevisions.id,
				noteId: noteRevisions.noteId,
				revisionNumber: noteRevisions.revisionNumber,
				title: noteRevisions.title,
				bodyPreview: sql<string>`left(${noteRevisions.bodyMarkdown}, ${NOTE_BODY_PREVIEW_LENGTH})`,
				createdBy: noteRevisions.createdBy,
				createdByLabel: noteRevisions.createdByLabel,
				createdAt: noteRevisions.createdAt,
			})
			.from(noteRevisions)
			.where(and(...conditions))
			.orderBy(desc(noteRevisions.revisionNumber))
			.limit(limit + 1)

		return paginateRows(
			rows,
			limit,
			(row) => ({
				id: row.id,
				note_id: row.noteId,
				revision_number: row.revisionNumber,
				title: row.title,
				body_preview: row.bodyPreview,
				created_by: row.createdBy,
				created_by_label: row.createdByLabel,
				created_at: row.createdAt.toISOString(),
			}),
			(lastRow) => encodeCursor({ revision_number: lastRow.revisionNumber }),
		)
	},

	getRevisionById: async (
		db: Db,
		userId: string,
		noteId: string,
		revisionId: string,
	): Promise<NoteRevision> => {
		await requireMemberNote(db, userId, noteId)
		const [row] = await db
			.select()
			.from(noteRevisions)
			.where(and(eq(noteRevisions.id, revisionId), eq(noteRevisions.noteId, noteId)))
			.limit(1)
		if (!row) throw new NoteNotFoundError('Note revision not found')
		return {
			id: row.id,
			note_id: row.noteId,
			revision_number: row.revisionNumber,
			title: row.title,
			body_markdown: row.bodyMarkdown,
			created_by: row.createdBy,
			created_by_label: row.createdByLabel,
			created_at: row.createdAt.toISOString(),
		}
	},

	restoreRevision: async (
		db: Db,
		userId: string,
		noteId: string,
		revisionId: string,
		expectedVersion: number,
		actor: ActorContext,
	): Promise<Note> => {
		const initial = await requireMemberNote(db, userId, noteId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds: actor.allowedProjectIds,
			})
			const currentNote = await requireMemberNote(transaction, userId, noteId, { lock: 'update' })
			if (currentNote.projectId !== initial.projectId) {
				throw new ConflictError('Note was moved concurrently')
			}
			if (currentNote.version !== expectedVersion) {
				throw versionConflictError(currentNote.version)
			}
			const [revision] = await transaction
				.select()
				.from(noteRevisions)
				.where(and(eq(noteRevisions.id, revisionId), eq(noteRevisions.noteId, noteId)))
				.limit(1)
			if (!revision) {
				throw new NoteNotFoundError('Note revision not found')
			}
			await insertNoteRevision(transaction, currentNote, actor, now)
			const [updated] = await transaction
				.update(notes)
				.set({
					title: revision.title,
					bodyMarkdown: revision.bodyMarkdown,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(
					and(
						eq(notes.id, noteId),
						eq(notes.projectId, currentNote.projectId),
						isNull(notes.deletedAt),
						eq(notes.version, expectedVersion),
					),
				)
				.returning(noteSelect)
			if (!updated) throw versionConflictError(currentNote.version)
			return toNote(updated)
		})
	},
}
