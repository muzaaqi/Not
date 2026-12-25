import { and, asc, desc, eq, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, taskNoteLinks, tasks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError, HttpError } from '../../utils/errors'
import type { Note } from '../notes/model'
import { NoteNotFoundError, noteSelect, toNote } from '../notes/service'
import type { Task } from '../tasks/model'
import { TaskNotFoundError, taskSelect, toTask } from '../tasks/service'
import type {
	CreateLinkBody,
	CreateNoteFromTaskBody,
	DeletedLink,
	NoteFromTaskResult,
	TaskNoteLink,
} from './model'

const LINKS_LIST_LIMIT = 200
const UNIQUE_VIOLATION_CODE = '23505'
const RAISE_EXCEPTION_CODE = 'P0001'
const MAX_ERROR_CAUSE_DEPTH = 5

export class LinkNotFoundError extends HttpError {
	constructor(message = 'Link not found') {
		super(404, message, 'LinkNotFoundError')
	}
}

type TaskNoteLinkWireRow = Pick<
	typeof taskNoteLinks.$inferSelect,
	| 'id'
	| 'projectId'
	| 'taskId'
	| 'noteId'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

const linkSelect = {
	id: taskNoteLinks.id,
	projectId: taskNoteLinks.projectId,
	taskId: taskNoteLinks.taskId,
	noteId: taskNoteLinks.noteId,
	createdBy: taskNoteLinks.createdBy,
	createdByLabel: taskNoteLinks.createdByLabel,
	createdAt: taskNoteLinks.createdAt,
	updatedAt: taskNoteLinks.updatedAt,
	version: taskNoteLinks.version,
}

function findPgError(error: unknown, depth = 0): { code: string; message: string } | null {
	if (typeof error !== 'object' || error === null || depth > MAX_ERROR_CAUSE_DEPTH) return null
	if ('code' in error && typeof error.code === 'string') {
		const message = 'message' in error && typeof error.message === 'string' ? error.message : ''
		return { code: error.code, message }
	}
	if ('cause' in error) return findPgError(error.cause, depth + 1)
	return null
}

function mapLinkInsertError(error: unknown): Error | null {
	const pgError = findPgError(error)
	if (!pgError) return null
	if (pgError.code === UNIQUE_VIOLATION_CODE) {
		return new ConflictError('Link already exists')
	}
	if (pgError.code === RAISE_EXCEPTION_CODE) {
		if (pgError.message.includes('same project')) {
			return new ConflictError('Task and note must belong to the same project')
		}
		if (pgError.message.includes('missing or deleted')) {
			return new LinkNotFoundError()
		}
	}
	return null
}

export function toTaskNoteLink(row: TaskNoteLinkWireRow): TaskNoteLink {
	return {
		id: row.id,
		project_id: row.projectId,
		task_id: row.taskId,
		note_id: row.noteId,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

async function requireMemberTaskProject(
	db: Db,
	userId: string,
	taskId: string,
): Promise<{ id: string; projectId: string }> {
	const [row] = await db
		.select({ id: tasks.id, projectId: tasks.projectId })
		.from(tasks)
		.innerJoin(projectMembers, eq(projectMembers.projectId, tasks.projectId))
		.innerJoin(projects, eq(projects.id, tasks.projectId))
		.where(
			and(
				eq(tasks.id, taskId),
				eq(projectMembers.userId, userId),
				isNull(tasks.deletedAt),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			),
		)
		.limit(1)
	if (!row) throw new TaskNotFoundError()
	return row
}

async function requireMemberNoteProject(
	db: Db,
	userId: string,
	noteId: string,
): Promise<{ id: string; projectId: string }> {
	const [row] = await db
		.select({ id: notes.id, projectId: notes.projectId })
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

async function requireMemberLink(db: Db, userId: string, linkId: string): Promise<TaskNoteLinkWireRow> {
	const [row] = await db
		.select(linkSelect)
		.from(taskNoteLinks)
		.innerJoin(projectMembers, eq(projectMembers.projectId, taskNoteLinks.projectId))
		.innerJoin(projects, eq(projects.id, taskNoteLinks.projectId))
		.where(
			and(
				eq(taskNoteLinks.id, linkId),
				eq(projectMembers.userId, userId),
				isNull(taskNoteLinks.deletedAt),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			),
		)
		.limit(1)
	if (!row) throw new LinkNotFoundError()
	return row
}

export const LinksService = {
	listNotesForTask: async (db: Db, userId: string, taskId: string): Promise<Note[]> => {
		await requireMemberTaskProject(db, userId, taskId)
		const rows = await db
			.select(noteSelect)
			.from(notes)
			.innerJoin(taskNoteLinks, eq(taskNoteLinks.noteId, notes.id))
			.where(and(eq(taskNoteLinks.taskId, taskId), isNull(taskNoteLinks.deletedAt), isNull(notes.deletedAt)))
			.orderBy(sql`${notes.pinnedAt} DESC NULLS LAST`, desc(notes.updatedAt))
			.limit(LINKS_LIST_LIMIT)
		return rows.map(toNote)
	},

	listTasksForNote: async (db: Db, userId: string, noteId: string): Promise<Task[]> => {
		await requireMemberNoteProject(db, userId, noteId)
		const rows = await db
			.select(taskSelect)
			.from(tasks)
			.innerJoin(taskNoteLinks, eq(taskNoteLinks.taskId, tasks.id))
			.where(and(eq(taskNoteLinks.noteId, noteId), isNull(taskNoteLinks.deletedAt), isNull(tasks.deletedAt)))
			.orderBy(asc(tasks.position), asc(tasks.createdAt))
			.limit(LINKS_LIST_LIMIT)
		return rows.map(toTask)
	},

	create: async (db: Db, body: CreateLinkBody, actor: ActorContext): Promise<TaskNoteLink> => {
		const task = await requireMemberTaskProject(db, actor.userId, body.task_id)
		const note = await requireMemberNoteProject(db, actor.userId, body.note_id)
		if (task.projectId !== note.projectId) {
			throw new ConflictError('Task and note must belong to the same project')
		}

		try {
			const [created] = await db
				.insert(taskNoteLinks)
				.values({
					projectId: task.projectId,
					taskId: task.id,
					noteId: note.id,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(linkSelect)
			if (!created) throw new Error('Failed to create link')
			return toTaskNoteLink(created)
		} catch (error) {
			const mapped = mapLinkInsertError(error)
			if (mapped) throw mapped
			throw error
		}
	},

	createNoteFromTask: async (
		db: Db,
		taskId: string,
		body: CreateNoteFromTaskBody,
		actor: ActorContext,
	): Promise<NoteFromTaskResult> => {
		await requireMemberTaskProject(db, actor.userId, taskId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			const [lockedTask] = await transaction
				.select({ id: tasks.id, projectId: tasks.projectId })
				.from(tasks)
				.where(and(eq(tasks.id, taskId), isNull(tasks.deletedAt)))
				.limit(1)
				.for('share')
			if (!lockedTask) throw new TaskNotFoundError()

			const [createdNote] = await transaction
				.insert(notes)
				.values({
					projectId: lockedTask.projectId,
					title: body.title,
					bodyMarkdown: body.body_markdown ?? '',
					pinnedAt: body.pinned ? now : null,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(noteSelect)
			if (!createdNote) throw new Error('Failed to create note')

			const [createdLink] = await transaction
				.insert(taskNoteLinks)
				.values({
					projectId: lockedTask.projectId,
					taskId: lockedTask.id,
					noteId: createdNote.id,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(linkSelect)
			if (!createdLink) throw new Error('Failed to create link')

			return {
				note: toNote(createdNote),
				link: toTaskNoteLink(createdLink),
			}
		})
	},

	remove: async (db: Db, userId: string, linkId: string, expectedVersion: number): Promise<DeletedLink> => {
		await requireMemberLink(db, userId, linkId)
		const now = new Date()
		const [deleted] = await db
			.update(taskNoteLinks)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${taskNoteLinks.version} + 1`,
			})
			.where(
				and(
					eq(taskNoteLinks.id, linkId),
					isNull(taskNoteLinks.deletedAt),
					eq(taskNoteLinks.version, expectedVersion),
				),
			)
			.returning({
				id: taskNoteLinks.id,
				deletedAt: taskNoteLinks.deletedAt,
				version: taskNoteLinks.version,
			})
		if (!deleted?.deletedAt) throw new ConflictError('Version conflict')
		return {
			id: deleted.id,
			deleted_at: deleted.deletedAt.toISOString(),
			version: deleted.version,
		}
	},
}
