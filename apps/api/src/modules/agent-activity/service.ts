import { and, desc, eq, lt, or, type SQL, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { agentActivityLog } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { type CardColor, CardColorSchema } from '../../utils/card-color'
import { ConflictError, HttpError } from '../../utils/errors'
import {
	decodeCursor,
	encodeCursor,
	formatPgTimestampCursorSql,
	paginateRows,
	resolvePageLimit,
	resolveTimestampCursor,
} from '../../utils/pagination'
import { LinksService } from '../links/service'
import { NOTE_BODY_PREVIEW_LENGTH } from '../notes/model'
import { NotesService } from '../notes/service'
import { assertProjectMember } from '../projects/access'
import { ProjectsService } from '../projects/service'
import { TasksService } from '../tasks/service'
import {
	ActivityCursorSchema,
	type AgentActivity,
	type AgentActivityAction,
	type AgentActivityEntity,
	type PaginatedAgentActivity,
} from './model'

export class AgentActivityNotFoundError extends HttpError {
	constructor(message = 'Activity entry not found') {
		super(404, message, 'NotFoundError')
	}
}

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

export type AgentActivityRevertDependencies = {
	assertMember: typeof assertProjectMember
	softDeleteProject: typeof ProjectsService.softDeleteForRevert
	restoreProject: typeof ProjectsService.restoreSnapshotForRevert
	restoreDeletedProject: typeof ProjectsService.restoreDeletedForRevert
	softDeleteTask: typeof TasksService.softDeleteForRevert
	restoreTask: typeof TasksService.restoreSnapshotForRevert
	restoreDeletedTask: typeof TasksService.restoreDeletedForRevert
	softDeleteNote: typeof NotesService.softDeleteForRevert
	restoreNote: typeof NotesService.restoreSnapshotForRevert
	restoreDeletedNote: typeof NotesService.restoreDeletedForRevert
	softDeleteLink: typeof LinksService.softDeleteForRevert
	restoreDeletedLink: typeof LinksService.restoreDeletedForRevert
}

const defaultRevertDependencies: AgentActivityRevertDependencies = {
	assertMember: assertProjectMember,
	softDeleteProject: ProjectsService.softDeleteForRevert,
	restoreProject: ProjectsService.restoreSnapshotForRevert,
	restoreDeletedProject: ProjectsService.restoreDeletedForRevert,
	softDeleteTask: TasksService.softDeleteForRevert,
	restoreTask: TasksService.restoreSnapshotForRevert,
	restoreDeletedTask: TasksService.restoreDeletedForRevert,
	softDeleteNote: NotesService.softDeleteForRevert,
	restoreNote: NotesService.restoreSnapshotForRevert,
	restoreDeletedNote: NotesService.restoreDeletedForRevert,
	softDeleteLink: LinksService.softDeleteForRevert,
	restoreDeletedLink: LinksService.restoreDeletedForRevert,
}

export function sanitizeActivitySnapshot(
	snapshot: Record<string, unknown> | null,
): Record<string, unknown> | null {
	if (!snapshot) return null
	const bodyMarkdown = snapshot.body_markdown
	if (typeof bodyMarkdown === 'string' && bodyMarkdown.length > NOTE_BODY_PREVIEW_LENGTH) {
		return {
			...snapshot,
			body_markdown: bodyMarkdown.slice(0, NOTE_BODY_PREVIEW_LENGTH),
			body_markdown_truncated: true,
		}
	}
	return snapshot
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
		before_snapshot: sanitizeActivitySnapshot(row.beforeSnapshot ?? null),
		after_snapshot: sanitizeActivitySnapshot(row.afterSnapshot ?? null),
		reverted_at: row.revertedAt ? row.revertedAt.toISOString() : null,
		created_at: row.createdAt.toISOString(),
	}
}

function readStringField(snapshot: Record<string, unknown> | null, key: string): string | undefined {
	const value = snapshot?.[key]
	return typeof value === 'string' ? value : undefined
}

function readNullableStringField(
	snapshot: Record<string, unknown> | null,
	key: string,
): string | null | undefined {
	if (!snapshot || !(key in snapshot)) return undefined
	const value = snapshot[key]
	if (value === null) return null
	return typeof value === 'string' ? value : undefined
}

function readNullableCardColorField(snapshot: Record<string, unknown> | null): CardColor | null | undefined {
	if (!snapshot || !('color' in snapshot)) return undefined
	const value = snapshot.color
	if (value === null) return null
	const parsed = CardColorSchema.safeParse(value)
	return parsed.success ? parsed.data : undefined
}

function readNoteSnapshotForRevert(
	before: Record<string, unknown> | null,
	options: { includeMetadata?: boolean } = {},
): { title?: string; body_markdown: string; color?: CardColor | null; pinned_at?: string | null } {
	const previousBody = readStringField(before, 'body_markdown')
	if (!before || previousBody === undefined) {
		throw new ConflictError('Missing snapshot body_markdown for revert')
	}
	const previousTitle = readStringField(before, 'title')
	if (!options.includeMetadata) {
		return { title: previousTitle, body_markdown: previousBody }
	}
	return {
		title: previousTitle,
		body_markdown: previousBody,
		color: readNullableCardColorField(before),
		pinned_at: readNullableStringField(before, 'pinned_at'),
	}
}

export const AgentActivityService = {
	record: async (transaction: Db, input: RecordAgentActivityInput): Promise<AgentActivity> => {
		const [created] = await transaction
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
		dependencies: AgentActivityRevertDependencies = defaultRevertDependencies,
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

			if (entry.action !== 'delete_project') {
				await dependencies.assertMember(transaction, userId, entry.projectId, {
					lock: 'share',
					requireUnarchived: entry.action !== 'update_project',
				})
			}

			const rawVersion = entry.afterSnapshot?.version
			const expectedAfterVersion =
				typeof rawVersion === 'number' && Number.isInteger(rawVersion) && rawVersion >= 1
					? rawVersion
					: undefined

			switch (entry.action) {
				case 'create_project':
					await dependencies.softDeleteProject(transaction, entry.projectId, expectedAfterVersion, now)
					break
				case 'update_project': {
					const before = entry.beforeSnapshot
					if (!before) throw new ConflictError('Missing snapshot for revert')
					await dependencies.restoreProject(transaction, entry.projectId, before, expectedAfterVersion, now)
					break
				}
				case 'delete_project':
					await dependencies.restoreDeletedProject(
						transaction,
						userId,
						entry.projectId,
						expectedAfterVersion,
						now,
					)
					break
				case 'create_task':
				case 'duplicate_task':
					await dependencies.softDeleteTask(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
				case 'update_task': {
					const before = entry.beforeSnapshot
					if (!before) throw new ConflictError('Missing snapshot for revert')
					await dependencies.restoreTask(
						transaction,
						entry.projectId,
						entry.entityId,
						before,
						expectedAfterVersion,
						now,
					)
					break
				}
				case 'delete_task':
					await dependencies.restoreDeletedTask(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
				case 'move_task':
				case 'reorder_tasks':
					throw new ConflictError(`Reverting ${entry.action} is not supported automatically`)
				case 'create_note':
					await dependencies.softDeleteNote(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
				case 'update_note':
					await dependencies.restoreNote(
						transaction,
						entry.projectId,
						entry.entityId,
						readNoteSnapshotForRevert(entry.beforeSnapshot, { includeMetadata: true }),
						expectedAfterVersion,
						actor,
						now,
					)
					break
				case 'append_to_note':
				case 'restore_note_revision':
					await dependencies.restoreNote(
						transaction,
						entry.projectId,
						entry.entityId,
						readNoteSnapshotForRevert(entry.beforeSnapshot),
						expectedAfterVersion,
						actor,
						now,
					)
					break
				case 'move_note':
					throw new ConflictError(`Reverting ${entry.action} is not supported automatically`)
				case 'delete_note':
					await dependencies.restoreDeletedNote(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
				case 'link_task_note':
					await dependencies.softDeleteLink(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
				case 'unlink_task_note':
					await dependencies.restoreDeletedLink(
						transaction,
						entry.projectId,
						entry.entityId,
						expectedAfterVersion,
						now,
					)
					break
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
