import { and, desc, eq, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, taskNoteLinks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError, HttpError } from '../../utils/errors'
import { assertProjectMember } from '../projects/access'
import type { CreateNoteBody, DeletedNote, MoveNoteBody, Note, UpdateNoteBody } from './model'

const GLOBAL_NOTES_LIMIT = 100
const PROJECT_NOTES_LIMIT = 200

export class NoteNotFoundError extends HttpError {
	constructor(message = 'Note not found') {
		super(404, message, 'NoteNotFoundError')
	}
}

export type NoteWireRow = Pick<
	typeof notes.$inferSelect,
	| 'id'
	| 'projectId'
	| 'title'
	| 'bodyMarkdown'
	| 'pinnedAt'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

export const noteSelect = {
	id: notes.id,
	projectId: notes.projectId,
	title: notes.title,
	bodyMarkdown: notes.bodyMarkdown,
	pinnedAt: notes.pinnedAt,
	createdBy: notes.createdBy,
	createdByLabel: notes.createdByLabel,
	createdAt: notes.createdAt,
	updatedAt: notes.updatedAt,
	version: notes.version,
}

export function toNote(row: NoteWireRow): Note {
	return {
		id: row.id,
		project_id: row.projectId,
		title: row.title,
		body_markdown: row.bodyMarkdown,
		pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

async function requireMemberNote(db: Db, userId: string, noteId: string): Promise<NoteWireRow> {
	const [row] = await db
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
	if (!row) throw new NoteNotFoundError()
	return row
}

async function softDeleteActiveLinksForNote(transaction: Db, noteId: string, now: Date): Promise<void> {
	await transaction
		.update(taskNoteLinks)
		.set({
			deletedAt: now,
			updatedAt: now,
			version: sql`${taskNoteLinks.version} + 1`,
		})
		.where(and(eq(taskNoteLinks.noteId, noteId), isNull(taskNoteLinks.deletedAt)))
}

export const NotesService = {
	listGlobal: async (
		db: Db,
		userId: string,
		options: { includeArchivedProjects?: boolean } = {},
	): Promise<Note[]> => {
		const conditions = [
			eq(projectMembers.userId, userId),
			isNull(notes.deletedAt),
			isNull(projectMembers.deletedAt),
			isNull(projects.deletedAt),
		]
		if (!options.includeArchivedProjects) {
			conditions.push(isNull(projects.archivedAt))
		}
		const rows = await db
			.select(noteSelect)
			.from(notes)
			.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
			.innerJoin(projects, eq(projects.id, notes.projectId))
			.where(and(...conditions))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt))
			.limit(GLOBAL_NOTES_LIMIT)
		return rows.map(toNote)
	},

	listByProject: async (db: Db, userId: string, projectId: string): Promise<Note[]> => {
		await assertProjectMember(db, userId, projectId)
		const rows = await db
			.select(noteSelect)
			.from(notes)
			.where(and(eq(notes.projectId, projectId), isNull(notes.deletedAt)))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt))
			.limit(PROJECT_NOTES_LIMIT)
		return rows.map(toNote)
	},

	getById: async (db: Db, userId: string, noteId: string): Promise<Note> => {
		const row = await requireMemberNote(db, userId, noteId)
		return toNote(row)
	},

	create: async (db: Db, projectId: string, body: CreateNoteBody, actor: ActorContext): Promise<Note> => {
		await assertProjectMember(db, actor.userId, projectId)
		const now = new Date()
		const [created] = await db
			.insert(notes)
			.values({
				projectId,
				title: body.title,
				bodyMarkdown: body.body_markdown ?? '',
				pinnedAt: body.pinned ? now : null,
				createdBy: actor.kind,
				createdByUserId: actor.userId,
				createdByApiKeyId: actor.apiKeyId,
				createdByLabel: actor.label,
			})
			.returning(noteSelect)
		if (!created) throw new Error('Failed to create note')
		return toNote(created)
	},

	update: async (db: Db, userId: string, noteId: string, body: UpdateNoteBody): Promise<Note> => {
		const existing = await requireMemberNote(db, userId, noteId)
		const now = new Date()
		const patch: Omit<Partial<typeof notes.$inferInsert>, 'version'> & {
			version: ReturnType<typeof sql>
		} = {
			updatedAt: now,
			version: sql`${notes.version} + 1`,
		}
		if (body.title !== undefined) patch.title = body.title
		if (body.body_markdown !== undefined) patch.bodyMarkdown = body.body_markdown
		if (body.pinned !== undefined) patch.pinnedAt = body.pinned ? (existing.pinnedAt ?? now) : null

		const [updated] = await db
			.update(notes)
			.set(patch)
			.where(and(eq(notes.id, noteId), isNull(notes.deletedAt), eq(notes.version, body.expected_version)))
			.returning(noteSelect)

		if (!updated) throw new ConflictError('Version conflict')
		return toNote(updated)
	},

	move: async (db: Db, userId: string, noteId: string, body: MoveNoteBody): Promise<Note> => {
		const current = await requireMemberNote(db, userId, noteId)
		await assertProjectMember(db, userId, body.target_project_id)
		if (body.target_project_id === current.projectId) {
			throw new ConflictError('Note is already in the target project')
		}
		if (current.version !== body.expected_version) {
			throw new ConflictError('Version conflict')
		}

		const now = new Date()
		return db.transaction(async (transaction) => {
			const [lockedNote] = await transaction
				.select({ id: notes.id, version: notes.version })
				.from(notes)
				.where(and(eq(notes.id, noteId), isNull(notes.deletedAt)))
				.limit(1)
				.for('update')
			if (!lockedNote) throw new NoteNotFoundError()
			if (lockedNote.version !== body.expected_version) {
				throw new ConflictError('Version conflict')
			}

			await softDeleteActiveLinksForNote(transaction, noteId, now)

			const [moved] = await transaction
				.update(notes)
				.set({
					projectId: body.target_project_id,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(and(eq(notes.id, noteId), isNull(notes.deletedAt), eq(notes.version, body.expected_version)))
				.returning(noteSelect)

			if (!moved) throw new ConflictError('Version conflict')
			return toNote(moved)
		})
	},

	remove: async (db: Db, userId: string, noteId: string, expectedVersion: number): Promise<DeletedNote> => {
		await requireMemberNote(db, userId, noteId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			const [deleted] = await transaction
				.update(notes)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${notes.version} + 1`,
				})
				.where(and(eq(notes.id, noteId), isNull(notes.deletedAt), eq(notes.version, expectedVersion)))
				.returning({
					id: notes.id,
					deletedAt: notes.deletedAt,
					version: notes.version,
				})

			if (!deleted?.deletedAt) throw new ConflictError('Version conflict')
			await softDeleteActiveLinksForNote(transaction, noteId, now)

			return {
				id: deleted.id,
				deleted_at: deleted.deletedAt.toISOString(),
				version: deleted.version,
			}
		})
	},
}
