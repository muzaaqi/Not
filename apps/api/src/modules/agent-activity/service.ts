import { and, desc, eq, inArray, isNull, lt, or, type SQL, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../../db/client'
import {
	agentActivityLog,
	notes,
	taskNoteLinks,
	tasks,
} from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError, HttpError, MAX_PG_INT } from '../../utils/errors'
import {
	decodeCursor,
	encodeCursor,
	formatPgTimestampCursorSql,
	paginateRows,
	resolvePageLimit,
	resolveTimestampCursor,
} from '../../utils/pagination'
import { insertNoteRevision } from '../notes/service'
import { assertProjectMember } from '../projects/access'
import type {
	AgentActivity,
	AgentActivityAction,
	AgentActivityEntity,
	PaginatedAgentActivity,
} from './model'

export class AgentActivityNotFoundError extends HttpError {
	constructor(message = 'Activity entry not found') {
		super(404, message, 'NotFoundError')
	}
}

const ActivityCursorSchema = z.object({
	created_at: z.string(),
	id: z.uuid(),
})

type AgentActivityRow = typeof agentActivityLog.$inferSelect

export type RecordAgentActivityInput = {
	userId: string
	apiKeyId: string | null
	apiKeyLabel: string | null
	projectId: string
	entityType: AgentActivityEntity
	entityId: string
	action: AgentActivityAction
	beforeSnapshot: Record<string, unknown> | null
	afterSnapshot: Record<string, unknown> | null
}

export function toAgentActivity(row: AgentActivityRow): AgentActivity {
	return {
		id: row.id,
		api_key_id: row.apiKeyId,
		api_key_label: row.apiKeyLabel,
		project_id: row.projectId,
		entity_type: row.entityType,
		entity_id: row.entityId,
		action: row.action,
		before_snapshot: row.beforeSnapshot ?? null,
		after_snapshot: row.afterSnapshot ?? null,
		reverted_at: row.revertedAt ? row.revertedAt.toISOString() : null,
		created_at: row.createdAt.toISOString(),
	}
}

function readStringField(snapshot: Record<string, unknown> | null, key: string): string | undefined {
	const value = snapshot?.[key]
	return typeof value === 'string' ? value : undefined
}

function readPositionField(snapshot: Record<string, unknown> | null, key: string): number | undefined {
	const value = snapshot?.[key]
	return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= MAX_PG_INT
		? value
		: undefined
}

export const AgentActivityService = {
	record: async (tx: Db, input: RecordAgentActivityInput): Promise<AgentActivity> => {
		const [created] = await tx
			.insert(agentActivityLog)
			.values({
				userId: input.userId,
				apiKeyId: input.apiKeyId,
				apiKeyLabel: input.apiKeyLabel,
				projectId: input.projectId,
				entityType: input.entityType,
				entityId: input.entityId,
				action: input.action,
				beforeSnapshot: input.beforeSnapshot,
				afterSnapshot: input.afterSnapshot,
			})
			.returning()
		if (!created) throw new Error('Failed to record agent activity')
		return toAgentActivity(created)
	},

	list: async (
		db: Db,
		userId: string,
		options: { projectId?: string; limit?: number; cursor?: string } = {},
	): Promise<PaginatedAgentActivity> => {
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [eq(agentActivityLog.userId, userId)]
		if (options.projectId !== undefined) {
			conditions.push(eq(agentActivityLog.projectId, options.projectId))
		}
		if (options.cursor !== undefined) {
			const decoded = decodeCursor(options.cursor, ActivityCursorSchema)
			const cursorCondition = or(
				lt(agentActivityLog.createdAt, sql`${decoded.created_at}::timestamptz`),
				and(
					eq(agentActivityLog.createdAt, sql`${decoded.created_at}::timestamptz`),
					lt(agentActivityLog.id, decoded.id),
				),
			)
			if (cursorCondition) {
				conditions.push(cursorCondition)
			}
		}

		const rows = await db
			.select({
				id: agentActivityLog.id,
				userId: agentActivityLog.userId,
				apiKeyId: agentActivityLog.apiKeyId,
				apiKeyLabel: agentActivityLog.apiKeyLabel,
				projectId: agentActivityLog.projectId,
				entityType: agentActivityLog.entityType,
				entityId: agentActivityLog.entityId,
				action: agentActivityLog.action,
				beforeSnapshot: agentActivityLog.beforeSnapshot,
				afterSnapshot: agentActivityLog.afterSnapshot,
				revertedAt: agentActivityLog.revertedAt,
				createdAt: agentActivityLog.createdAt,
				createdAtCursor: formatPgTimestampCursorSql(agentActivityLog.createdAt),
			})
			.from(agentActivityLog)
			.where(and(...conditions))
			.orderBy(desc(agentActivityLog.createdAt), desc(agentActivityLog.id))
			.limit(limit + 1)

		return paginateRows(rows, limit, toAgentActivity, (lastRow) =>
			encodeCursor({
				created_at: resolveTimestampCursor(lastRow.createdAtCursor, lastRow.createdAt),
				id: lastRow.id,
			}),
		)
	},

	revert: async (
		db: Db,
		userId: string,
		activityId: string,
		actor: ActorContext,
	): Promise<AgentActivity> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			const [entry] = await transaction
				.select()
				.from(agentActivityLog)
				.where(and(eq(agentActivityLog.id, activityId), eq(agentActivityLog.userId, userId)))
				.limit(1)
				.for('update')
			if (!entry) {
				throw new AgentActivityNotFoundError()
			}
			if (entry.revertedAt !== null) {
				throw new ConflictError('Activity entry was already reverted')
			}

			await assertProjectMember(transaction, userId, entry.projectId, {
				lock: 'share',
				requireUnarchived: true,
			})

			switch (entry.action) {
				case 'create_task': {
					const subtaskRows = await transaction
						.select({ id: tasks.id })
						.from(tasks)
						.where(
							and(
								eq(tasks.parentId, entry.entityId),
								eq(tasks.projectId, entry.projectId),
								isNull(tasks.deletedAt),
							),
						)
					const taskIdsToDelete = [entry.entityId, ...subtaskRows.map((row) => row.id)]
					const [deletedTask] = await transaction
						.update(tasks)
						.set({ deletedAt: now, updatedAt: now, version: sql`${tasks.version} + 1` })
						.where(
							and(
								eq(tasks.id, entry.entityId),
								eq(tasks.projectId, entry.projectId),
								isNull(tasks.deletedAt),
							),
						)
						.returning({ id: tasks.id })
					if (!deletedTask) {
						throw new ConflictError('Task is no longer available in this project to revert')
					}
					if (subtaskRows.length > 0) {
						await transaction
							.update(tasks)
							.set({ deletedAt: now, updatedAt: now, version: sql`${tasks.version} + 1` })
							.where(
								and(
									inArray(tasks.id, subtaskRows.map((row) => row.id)),
									eq(tasks.projectId, entry.projectId),
									isNull(tasks.deletedAt),
								),
							)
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
								inArray(taskNoteLinks.taskId, taskIdsToDelete),
								eq(taskNoteLinks.projectId, entry.projectId),
								isNull(taskNoteLinks.deletedAt),
							),
						)
					break
				}
				case 'update_task': {
					const before = entry.beforeSnapshot
					if (!before) throw new ConflictError('Missing snapshot for revert')
					const title = readStringField(before, 'title')
					const description = readStringField(before, 'description')
					const status = readStringField(before, 'status')
					const position = readPositionField(before, 'position')
					const patch: Omit<Partial<typeof tasks.$inferInsert>, 'version'> & {
						version: ReturnType<typeof sql>
					} = {
						updatedAt: now,
						version: sql`${tasks.version} + 1`,
					}
					if (title !== undefined) patch.title = title
					if (description !== undefined) patch.description = description
					if (status === 'todo' || status === 'doing' || status === 'done') patch.status = status
					if (position !== undefined) patch.position = position
					const [updatedTask] = await transaction
						.update(tasks)
						.set(patch)
						.where(
							and(
								eq(tasks.id, entry.entityId),
								eq(tasks.projectId, entry.projectId),
								isNull(tasks.deletedAt),
							),
						)
						.returning({ id: tasks.id })
					if (!updatedTask) {
						throw new ConflictError('Task is no longer available in this project to revert')
					}
					break
				}
				case 'create_note': {
					const [deletedNote] = await transaction
						.update(notes)
						.set({ deletedAt: now, updatedAt: now, version: sql`${notes.version} + 1` })
						.where(
							and(
								eq(notes.id, entry.entityId),
								eq(notes.projectId, entry.projectId),
								isNull(notes.deletedAt),
							),
						)
						.returning({ id: notes.id })
					if (!deletedNote) {
						throw new ConflictError('Note is no longer available in this project to revert')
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
								eq(taskNoteLinks.noteId, entry.entityId),
								eq(taskNoteLinks.projectId, entry.projectId),
								isNull(taskNoteLinks.deletedAt),
							),
						)
					break
				}
				case 'append_to_note': {
					const before = entry.beforeSnapshot
					const prevBody = readStringField(before, 'body_markdown')
					if (!before || prevBody === undefined) {
						throw new ConflictError('Missing snapshot body_markdown for revert')
					}
					const [currentNote] = await transaction
						.select({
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
						})
						.from(notes)
						.where(
							and(
								eq(notes.id, entry.entityId),
								eq(notes.projectId, entry.projectId),
								isNull(notes.deletedAt),
							),
						)
						.limit(1)
						.for('update')
					if (!currentNote) {
						throw new ConflictError('Note is no longer available in this project to revert')
					}
					await insertNoteRevision(transaction, currentNote, actor, now)
					const prevTitle = readStringField(before, 'title') ?? currentNote.title
					await transaction
						.update(notes)
						.set({
							title: prevTitle,
							bodyMarkdown: prevBody,
							updatedAt: now,
							version: sql`${notes.version} + 1`,
						})
						.where(
							and(
								eq(notes.id, entry.entityId),
								eq(notes.projectId, entry.projectId),
								isNull(notes.deletedAt),
							),
						)
					break
				}
				case 'link_task_note': {
					const [deletedLink] = await transaction
						.update(taskNoteLinks)
						.set({
							deletedAt: now,
							updatedAt: now,
							version: sql`${taskNoteLinks.version} + 1`,
						})
						.where(
							and(
								eq(taskNoteLinks.id, entry.entityId),
								eq(taskNoteLinks.projectId, entry.projectId),
								isNull(taskNoteLinks.deletedAt),
							),
						)
						.returning({ id: taskNoteLinks.id })
					if (!deletedLink) {
						throw new ConflictError('Link is no longer available in this project to revert')
					}
					break
				}
			}

			const [updated] = await transaction
				.update(agentActivityLog)
				.set({ revertedAt: now })
				.where(eq(agentActivityLog.id, entry.id))
				.returning()
			if (!updated) throw new Error('Failed to mark activity as reverted')
			return toAgentActivity(updated)
		})
	},
}
