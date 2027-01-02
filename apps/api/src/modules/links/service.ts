import { and, eq, inArray, isNotNull, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, taskNoteLinks, tasks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError, HttpError, versionConflictError } from '../../utils/errors'
import { findPgError, PG_RAISE_EXCEPTION, PG_UNIQUE_VIOLATION } from '../../utils/pg-errors'
import type { CreateNoteBody } from '../notes/model'
import { NotesService } from '../notes/service'
import { assertProjectMember } from '../projects/access'
import { TasksService } from '../tasks/service'
import type {
	CreateLinkBody,
	DeletedLink,
	NoteFromTaskResult,
	PaginatedLinkedNoteSummaries,
	PaginatedLinkedTasks,
	TaskNoteLink,
} from './model'

export class LinkNotFoundError extends HttpError {
	constructor(message = 'Link not found') {
		super(404, message, 'LinkNotFoundError')
	}
}

export class LinkTargetNotFoundError extends HttpError {
	constructor(message = 'Task or note not found') {
		super(404, message, 'LinkTargetNotFoundError')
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

function mapLinkInsertError(error: unknown): Error | null {
	const pgError = findPgError(error)
	if (!pgError) return null
	if (pgError.code === PG_UNIQUE_VIOLATION) {
		return new ConflictError('Link already exists')
	}
	if (pgError.code === PG_RAISE_EXCEPTION) {
		if (pgError.message.includes('same project')) {
			return new ConflictError('Task and note must belong to the same project')
		}
		if (pgError.message.includes('missing or deleted')) {
			return new LinkTargetNotFoundError()
		}
	}
	return null
}

async function runMappedLinkWrite<Result>(action: () => Promise<Result>): Promise<Result> {
	try {
		return await action()
	} catch (error) {
		const mapped = mapLinkInsertError(error)
		if (mapped) throw mapped
		throw error
	}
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

async function requireMemberLink(
	db: Db,
	userId: string,
	linkId: string,
	options: { lock?: 'update' } = {},
): Promise<TaskNoteLinkWireRow> {
	const baseQuery = db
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
	const [row] = await (options.lock ? baseQuery.for('update', { of: taskNoteLinks }) : baseQuery)
	if (!row) throw new LinkNotFoundError()
	return row
}

async function softDeleteActiveLinks(
	transaction: Db,
	targetCondition: ReturnType<typeof eq> | ReturnType<typeof inArray>,
	now: Date,
): Promise<void> {
	await transaction
		.update(taskNoteLinks)
		.set({
			deletedAt: now,
			updatedAt: now,
			version: sql`${taskNoteLinks.version} + 1`,
		})
		.where(and(targetCondition, isNull(taskNoteLinks.deletedAt)))
}

function attachLinkMeta<Item extends { id: string }>(
	items: readonly Item[],
	linkMetaById: ReadonlyMap<string, { id: string; version: number }>,
): Array<Item & { link_id: string; link_version: number }> {
	return items.flatMap((item) => {
		const linkMeta = linkMetaById.get(item.id)
		if (!linkMeta) {
			return []
		}
		return [{ ...item, link_id: linkMeta.id, link_version: linkMeta.version }]
	})
}

export const LinksService = {
	getMemberLink: async (
		db: Db,
		userId: string,
		linkId: string,
	): Promise<{ id: string; projectId: string }> => {
		const row = await requireMemberLink(db, userId, linkId)
		return { id: row.id, projectId: row.projectId }
	},

	getById: async (db: Db, userId: string, linkId: string): Promise<TaskNoteLink> => {
		const row = await requireMemberLink(db, userId, linkId)
		return toTaskNoteLink(row)
	},

	softDeleteActiveLinksForNote: async (transaction: Db, noteId: string, now: Date): Promise<void> =>
		softDeleteActiveLinks(transaction, eq(taskNoteLinks.noteId, noteId), now),

	softDeleteActiveLinksForTasks: async (transaction: Db, taskIds: string[], now: Date): Promise<void> => {
		if (taskIds.length === 0) return
		await softDeleteActiveLinks(transaction, inArray(taskNoteLinks.taskId, taskIds), now)
	},

	listNotesForTask: async (
		db: Db,
		userId: string,
		taskId: string,
		options: { cursor?: string; limit?: number } = {},
	): Promise<PaginatedLinkedNoteSummaries> => {
		const task = await TasksService.getMemberTask(db, userId, taskId)
		const linkRows = await db
			.select({
				id: taskNoteLinks.id,
				noteId: taskNoteLinks.noteId,
				version: taskNoteLinks.version,
			})
			.from(taskNoteLinks)
			.where(
				and(
					eq(taskNoteLinks.projectId, task.projectId),
					eq(taskNoteLinks.taskId, task.id),
					isNull(taskNoteLinks.deletedAt),
				),
			)
		const linkMetaByNoteId = new Map<string, { id: string; version: number }>()
		for (const linkRow of linkRows) {
			linkMetaByNoteId.set(linkRow.noteId, { id: linkRow.id, version: linkRow.version })
		}
		const noteIds = linkRows.map((linkRow) => linkRow.noteId)
		const result = await NotesService.listActiveByIdsInProject(db, task.projectId, noteIds, options)
		return {
			items: attachLinkMeta(result.items, linkMetaByNoteId),
			next_cursor: result.next_cursor,
		}
	},

	listTasksForNote: async (
		db: Db,
		userId: string,
		noteId: string,
		options: { cursor?: string; limit?: number } = {},
	): Promise<PaginatedLinkedTasks> => {
		const note = await NotesService.getMemberNote(db, userId, noteId)
		const linkRows = await db
			.select({
				id: taskNoteLinks.id,
				taskId: taskNoteLinks.taskId,
				version: taskNoteLinks.version,
			})
			.from(taskNoteLinks)
			.where(
				and(
					eq(taskNoteLinks.projectId, note.projectId),
					eq(taskNoteLinks.noteId, note.id),
					isNull(taskNoteLinks.deletedAt),
				),
			)
		const linkMetaByTaskId = new Map<string, { id: string; version: number }>()
		for (const linkRow of linkRows) {
			linkMetaByTaskId.set(linkRow.taskId, { id: linkRow.id, version: linkRow.version })
		}
		const taskIds = linkRows.map((linkRow) => linkRow.taskId)
		const result = await TasksService.listActiveByIdsInProject(db, note.projectId, taskIds, options)
		return {
			items: attachLinkMeta(result.items, linkMetaByTaskId),
			next_cursor: result.next_cursor,
		}
	},

	create: async (db: Db, body: CreateLinkBody, actor: ActorContext): Promise<TaskNoteLink> =>
		runMappedLinkWrite(() =>
			db.transaction(async (transaction) => {
				const task = await TasksService.getMemberTask(transaction, actor.userId, body.task_id, {
					lock: 'share',
				})
				const note = await NotesService.getMemberNote(transaction, actor.userId, body.note_id, {
					lock: 'share',
				})
				if (task.projectId !== note.projectId) {
					throw new ConflictError('Task and note must belong to the same project')
				}
				await assertProjectMember(transaction, actor.userId, task.projectId, {
					lock: 'share',
					requireUnarchived: true,
					allowedProjectIds: actor.allowedProjectIds,
				})

				const [created] = await transaction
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
			}),
		),

	createNoteFromTask: async (
		db: Db,
		taskId: string,
		body: CreateNoteBody,
		actor: ActorContext,
	): Promise<NoteFromTaskResult> => {
		const now = new Date()
		return runMappedLinkWrite(() =>
			db.transaction(async (transaction) => {
				const lockedTask = await TasksService.getMemberTask(transaction, actor.userId, taskId, {
					lock: 'share',
				})
				await assertProjectMember(transaction, actor.userId, lockedTask.projectId, {
					lock: 'share',
					requireUnarchived: true,
					allowedProjectIds: actor.allowedProjectIds,
				})

				const createdNote = await NotesService.createInProject(
					transaction,
					lockedTask.projectId,
					body,
					actor,
					now,
				)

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
					note: createdNote,
					link: toTaskNoteLink(createdLink),
				}
			}),
		)
	},

	remove: async (
		db: Db,
		userId: string,
		linkId: string,
		expectedVersion: number,
		allowedProjectIds?: string[] | null,
	): Promise<DeletedLink> => {
		const initial = await requireMemberLink(db, userId, linkId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds,
			})
			const existing = await requireMemberLink(transaction, userId, linkId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Link was moved concurrently')
			}
			const [deleted] = await transaction
				.update(taskNoteLinks)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${taskNoteLinks.version} + 1`,
				})
				.where(
					and(
						eq(taskNoteLinks.id, linkId),
						eq(taskNoteLinks.projectId, existing.projectId),
						isNull(taskNoteLinks.deletedAt),
						eq(taskNoteLinks.version, expectedVersion),
					),
				)
				.returning({
					id: taskNoteLinks.id,
					deletedAt: taskNoteLinks.deletedAt,
					version: taskNoteLinks.version,
				})
			if (!deleted?.deletedAt) throw versionConflictError(existing.version)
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
		linkId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentLink] = await transaction
			.select({ id: taskNoteLinks.id, version: taskNoteLinks.version })
			.from(taskNoteLinks)
			.where(
				and(
					eq(taskNoteLinks.id, linkId),
					eq(taskNoteLinks.projectId, projectId),
					isNull(taskNoteLinks.deletedAt),
				),
			)
			.limit(1)
			.for('update')
		if (!currentLink) {
			throw new ConflictError('Link is no longer available in this project to revert')
		}
		if (currentLink.version !== expectedAfterVersion) {
			throw new ConflictError('Link was modified after this agent action')
		}
		await transaction
			.update(taskNoteLinks)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${taskNoteLinks.version} + 1`,
			})
			.where(
				and(
					eq(taskNoteLinks.id, linkId),
					eq(taskNoteLinks.projectId, projectId),
					isNull(taskNoteLinks.deletedAt),
				),
			)
	},

	restoreDeletedForRevert: async (
		transaction: Db,
		projectId: string,
		linkId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [linkRow] = await transaction
			.select({
				id: taskNoteLinks.id,
				taskId: taskNoteLinks.taskId,
				noteId: taskNoteLinks.noteId,
				version: taskNoteLinks.version,
			})
			.from(taskNoteLinks)
			.where(
				and(
					eq(taskNoteLinks.id, linkId),
					eq(taskNoteLinks.projectId, projectId),
					isNotNull(taskNoteLinks.deletedAt),
				),
			)
			.limit(1)
			.for('update')
		if (!linkRow) {
			throw new ConflictError('Link is no longer available in this project to revert')
		}
		if (linkRow.version !== expectedAfterVersion) {
			throw new ConflictError('Link was modified after this agent action')
		}
		const [activeTask] = await transaction
			.select({ id: tasks.id })
			.from(tasks)
			.where(and(eq(tasks.id, linkRow.taskId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
			.limit(1)
		const [activeNote] = await transaction
			.select({ id: notes.id })
			.from(notes)
			.where(and(eq(notes.id, linkRow.noteId), eq(notes.projectId, projectId), isNull(notes.deletedAt)))
			.limit(1)
		if (!activeTask || !activeNote) {
			throw new ConflictError('Linked task or note is no longer active in this project')
		}
		await runMappedLinkWrite(async () => {
			await transaction
				.update(taskNoteLinks)
				.set({
					deletedAt: null,
					updatedAt: now,
					version: sql`${taskNoteLinks.version} + 1`,
				})
				.where(
					and(
						eq(taskNoteLinks.id, linkId),
						eq(taskNoteLinks.projectId, projectId),
						isNotNull(taskNoteLinks.deletedAt),
					),
				)
		})
	},
}
