import { and, asc, desc, eq, gt, inArray, isNull, lt, or, type SQL, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../../db/client'
import { projectMembers, projects, tasks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError, HttpError, MAX_PG_INT, UnprocessableError } from '../../utils/errors'
import {
	CursorTimestampSchema,
	decodeCursor,
	encodeCursor,
	formatPgTimestampCursorSql,
	resolvePageLimit,
	slicePage,
} from '../../utils/pagination'
import { LinksService } from '../links/service'
import { assertProjectMember } from '../projects/access'
import type {
	ActiveTask,
	CreateTaskBody,
	DeletedTask,
	MoveTaskBody,
	PaginatedActiveTasks,
	PaginatedTasks,
	ReorderTasksBody,
	Task,
	TaskStatus,
	UpdateTaskBody,
} from './model'

export const POSITION_STEP = 1024
const MAX_SUBTASKS_PER_TASK = 200

export class TaskNotFoundError extends HttpError {
	constructor(message = 'Task not found') {
		super(404, message, 'TaskNotFoundError')
	}
}

type TaskWireRow = Pick<
	typeof tasks.$inferSelect,
	| 'id'
	| 'projectId'
	| 'parentId'
	| 'title'
	| 'status'
	| 'description'
	| 'position'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

const TaskPositionCursorSchema = z.object({
	position: z.number().int().min(0).max(MAX_PG_INT),
	created_at: CursorTimestampSchema,
	id: z.uuid(),
})

const ActiveTaskCursorSchema = z.object({
	updated_at: CursorTimestampSchema,
	id: z.uuid(),
})

const taskSelect = {
	id: tasks.id,
	projectId: tasks.projectId,
	parentId: tasks.parentId,
	title: tasks.title,
	status: tasks.status,
	description: tasks.description,
	position: tasks.position,
	createdBy: tasks.createdBy,
	createdByLabel: tasks.createdByLabel,
	createdAt: tasks.createdAt,
	updatedAt: tasks.updatedAt,
	version: tasks.version,
}

const activeTaskSelect = {
	...taskSelect,
	projectName: projects.name,
	projectIcon: projects.icon,
}

export function toTask(row: TaskWireRow): Task {
	return {
		id: row.id,
		project_id: row.projectId,
		parent_id: row.parentId,
		title: row.title,
		status: row.status,
		description: row.description,
		position: row.position,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

function toActiveTask(row: TaskWireRow & { projectName: string; projectIcon: string | null }): ActiveTask {
	return {
		...toTask(row),
		project_name: row.projectName,
		project_icon: row.projectIcon,
	}
}

function buildTaskPositionCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, TaskPositionCursorSchema)
	const createdAtValue = sql`${cursor.created_at}::timestamptz`
	return or(
		gt(tasks.position, cursor.position),
		and(eq(tasks.position, cursor.position), gt(tasks.createdAt, createdAtValue)),
		and(eq(tasks.position, cursor.position), eq(tasks.createdAt, createdAtValue), gt(tasks.id, cursor.id)),
	) as SQL
}

function buildActiveTaskCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, ActiveTaskCursorSchema)
	const updatedAtValue = sql`${cursor.updated_at}::timestamptz`
	return or(
		lt(tasks.updatedAt, updatedAtValue),
		and(eq(tasks.updatedAt, updatedAtValue), lt(tasks.id, cursor.id)),
	) as SQL
}

function encodeTaskPositionCursor(task: TaskWireRow & { createdAtCursor?: string }): string {
	return encodeCursor({
		position: task.position,
		created_at: task.createdAtCursor ?? task.createdAt.toISOString(),
		id: task.id,
	})
}

async function requireMemberTask(
	db: Db,
	userId: string,
	taskId: string,
	options: { lock?: 'share' | 'update' } = {},
): Promise<TaskWireRow> {
	const baseQuery = db
		.select(taskSelect)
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

	const [row] = await (options.lock === 'share'
		? baseQuery.for('share', { of: [tasks, projectMembers, projects] })
		: options.lock === 'update'
			? baseQuery.for('update', { of: tasks })
			: baseQuery)
	if (!row) throw new TaskNotFoundError()
	return row
}

function parentCondition(parentId: string | null) {
	return parentId === null ? isNull(tasks.parentId) : eq(tasks.parentId, parentId)
}

async function computeNextPosition(
	db: Db,
	projectId: string,
	status: TaskStatus,
	parentId: string | null,
): Promise<number> {
	const [row] = await db
		.select({ maxPosition: sql<number | null>`max(${tasks.position})` })
		.from(tasks)
		.where(
			and(
				eq(tasks.projectId, projectId),
				eq(tasks.status, status),
				isNull(tasks.deletedAt),
				parentCondition(parentId),
			),
		)
	const currentMax = row?.maxPosition ?? 0
	const nextPosition = currentMax + POSITION_STEP
	if (nextPosition > MAX_PG_INT) {
		throw new ConflictError('Column position limit reached; reorder tasks to rebalance positions')
	}
	return nextPosition
}

export const TasksService = {
	getMemberTask: async (
		db: Db,
		userId: string,
		taskId: string,
		options: { lock?: 'share' | 'update' } = {},
	): Promise<{ id: string; projectId: string }> => {
		const row = await requireMemberTask(db, userId, taskId, options)
		return { id: row.id, projectId: row.projectId }
	},

	listActiveByIdsInProject: async (
		db: Db,
		projectId: string,
		taskIds: string[],
		options: { cursor?: string; limit?: number } = {},
	): Promise<PaginatedTasks> => {
		const limit = resolvePageLimit(options.limit)
		if (taskIds.length === 0) return { items: [], next_cursor: null }
		const conditions: SQL[] = [
			eq(tasks.projectId, projectId),
			inArray(tasks.id, taskIds),
			isNull(tasks.deletedAt),
		]
		if (options.cursor !== undefined) {
			conditions.push(buildTaskPositionCursorCondition(options.cursor))
		}
		const rows = await db
			.select({
				...taskSelect,
				createdAtCursor: formatPgTimestampCursorSql(tasks.createdAt),
			})
			.from(tasks)
			.where(and(...conditions))
			.orderBy(asc(tasks.position), asc(tasks.createdAt), asc(tasks.id))
			.limit(limit + 1)
		const page = slicePage(rows, limit, encodeTaskPositionCursor)
		return {
			items: page.items.map(toTask),
			next_cursor: page.next_cursor,
		}
	},

	list: async (
		db: Db,
		userId: string,
		projectId: string,
		filters: {
			status?: TaskStatus
			parentId?: string
			includeSubtasks?: boolean
			cursor?: string
			limit?: number
		} = {},
	): Promise<PaginatedTasks> => {
		await assertProjectMember(db, userId, projectId)
		const limit = resolvePageLimit(filters.limit)
		const conditions: SQL[] = [eq(tasks.projectId, projectId), isNull(tasks.deletedAt)]
		if (filters.status !== undefined) {
			conditions.push(eq(tasks.status, filters.status))
		}
		if (filters.parentId !== undefined) {
			conditions.push(eq(tasks.parentId, filters.parentId))
		} else if (!filters.includeSubtasks) {
			conditions.push(isNull(tasks.parentId))
		}
		if (filters.cursor !== undefined) {
			conditions.push(buildTaskPositionCursorCondition(filters.cursor))
		}
		const rows = await db
			.select({
				...taskSelect,
				createdAtCursor: formatPgTimestampCursorSql(tasks.createdAt),
			})
			.from(tasks)
			.where(and(...conditions))
			.orderBy(asc(tasks.position), asc(tasks.createdAt), asc(tasks.id))
			.limit(limit + 1)
		const page = slicePage(rows, limit, encodeTaskPositionCursor)
		return {
			items: page.items.map(toTask),
			next_cursor: page.next_cursor,
		}
	},

	listActive: async (
		db: Db,
		userId: string,
		options: { cursor?: string; limit?: number } = {},
	): Promise<PaginatedActiveTasks> => {
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [
			eq(projectMembers.userId, userId),
			eq(tasks.status, 'doing'),
			isNull(tasks.deletedAt),
			isNull(projectMembers.deletedAt),
			isNull(projects.deletedAt),
			isNull(projects.archivedAt),
		]
		if (options.cursor !== undefined) {
			conditions.push(buildActiveTaskCursorCondition(options.cursor))
		}
		const rows = await db
			.select({
				...activeTaskSelect,
				updatedAtCursor: formatPgTimestampCursorSql(tasks.updatedAt),
			})
			.from(tasks)
			.innerJoin(projectMembers, eq(projectMembers.projectId, tasks.projectId))
			.innerJoin(projects, eq(projects.id, tasks.projectId))
			.where(and(...conditions))
			.orderBy(desc(tasks.updatedAt), desc(tasks.id))
			.limit(limit + 1)
		const page = slicePage(rows, limit, (lastTask) =>
			encodeCursor({
				updated_at: lastTask.updatedAtCursor ?? lastTask.updatedAt.toISOString(),
				id: lastTask.id,
			}),
		)
		return {
			items: page.items.map(toActiveTask),
			next_cursor: page.next_cursor,
		}
	},

	getById: async (db: Db, userId: string, taskId: string): Promise<Task> => {
		const row = await requireMemberTask(db, userId, taskId)
		return toTask(row)
	},

	create: async (
		db: Db,
		userId: string,
		projectId: string,
		body: CreateTaskBody,
		actor: ActorContext,
	): Promise<Task> => {
		const parentId = body.parent_id ?? null
		const status = body.status ?? 'todo'

		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, projectId, {
				lock: 'share',
				requireUnarchived: true,
			})
			if (parentId !== null) {
				const [parent] = await transaction
					.select({ id: tasks.id, parentId: tasks.parentId })
					.from(tasks)
					.where(and(eq(tasks.id, parentId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
					.limit(1)
					.for('share')
				if (!parent) throw new TaskNotFoundError('Parent task not found')
				if (parent.parentId !== null) {
					throw new UnprocessableError('Subtasks cannot have nested subtasks')
				}
				const existingSubtasks = await transaction
					.select({ id: tasks.id })
					.from(tasks)
					.where(and(eq(tasks.parentId, parentId), isNull(tasks.deletedAt)))
				if (existingSubtasks.length >= MAX_SUBTASKS_PER_TASK) {
					throw new ConflictError('Subtask limit reached for this task')
				}
			}

			const position = body.position ?? (await computeNextPosition(transaction, projectId, status, parentId))
			const [created] = await transaction
				.insert(tasks)
				.values({
					projectId,
					parentId,
					title: body.title,
					status,
					description: body.description ?? '',
					position,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(taskSelect)

			if (!created) throw new Error('Failed to create task')
			return toTask(created)
		})
	},

	update: async (db: Db, userId: string, taskId: string, body: UpdateTaskBody): Promise<Task> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			const existing = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			await assertProjectMember(transaction, userId, existing.projectId, {
				lock: 'share',
				requireUnarchived: true,
			})
			const patch: Omit<Partial<typeof tasks.$inferInsert>, 'version'> & {
				version: ReturnType<typeof sql>
			} = {
				updatedAt: now,
				version: sql`${tasks.version} + 1`,
			}
			if (body.title !== undefined) patch.title = body.title
			if (body.description !== undefined) patch.description = body.description
			if (body.status !== undefined) patch.status = body.status
			if (body.position !== undefined) patch.position = body.position

			const [updated] = await transaction
				.update(tasks)
				.set(patch)
				.where(
					and(
						eq(tasks.id, taskId),
						eq(tasks.projectId, existing.projectId),
						isNull(tasks.deletedAt),
						eq(tasks.version, body.expected_version),
					),
				)
				.returning(taskSelect)

			if (!updated) throw new ConflictError('Version conflict')
			return toTask(updated)
		})
	},

	remove: async (db: Db, userId: string, taskId: string, expectedVersion: number): Promise<DeletedTask> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			const existing = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			await assertProjectMember(transaction, userId, existing.projectId, {
				lock: 'share',
				requireUnarchived: true,
			})
			const [deleted] = await transaction
				.update(tasks)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${tasks.version} + 1`,
				})
				.where(
					and(
						eq(tasks.id, taskId),
						eq(tasks.projectId, existing.projectId),
						isNull(tasks.deletedAt),
						eq(tasks.version, expectedVersion),
					),
				)
				.returning({
					id: tasks.id,
					deletedAt: tasks.deletedAt,
					version: tasks.version,
				})

			if (!deleted?.deletedAt) throw new ConflictError('Version conflict')

			const allSubtasks = await transaction
				.select({ id: tasks.id })
				.from(tasks)
				.where(eq(tasks.parentId, taskId))
				.orderBy(asc(tasks.id))
				.for('update')

			await transaction
				.update(tasks)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${tasks.version} + 1`,
				})
				.where(and(eq(tasks.parentId, taskId), isNull(tasks.deletedAt)))

			const affectedTaskIds = [taskId, ...allSubtasks.map((subtask) => subtask.id)]
			await LinksService.softDeleteActiveLinksForTasks(transaction, affectedTaskIds, now)

			return {
				id: deleted.id,
				deleted_at: deleted.deletedAt.toISOString(),
				version: deleted.version,
			}
		})
	},

	move: async (db: Db, userId: string, taskId: string, body: MoveTaskBody): Promise<Task> => {
		const current = await requireMemberTask(db, userId, taskId)
		await assertProjectMember(db, userId, body.target_project_id)
		if (current.parentId !== null) {
			throw new ConflictError('Subtasks cannot be moved independently')
		}
		if (body.target_project_id === current.projectId) {
			throw new ConflictError('Task is already in the target project')
		}
		if (current.version !== body.expected_version) {
			throw new ConflictError('Version conflict')
		}

		const nextStatus = body.status ?? current.status
		const now = new Date()
		const projectIdsToLock = [current.projectId, body.target_project_id].sort()
		return db.transaction(async (transaction) => {
			for (const projectIdToLock of projectIdsToLock) {
				await assertProjectMember(transaction, userId, projectIdToLock, {
					lock: 'share',
					requireUnarchived: true,
				})
			}
			const lockedParent = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			if (lockedParent.projectId !== current.projectId) {
				throw new ConflictError('Task was moved concurrently')
			}
			if (lockedParent.parentId !== null) {
				throw new ConflictError('Subtasks cannot be moved independently')
			}
			if (lockedParent.version !== body.expected_version) {
				throw new ConflictError('Version conflict')
			}

			const subtasks = await transaction
				.select({ id: tasks.id })
				.from(tasks)
				.where(eq(tasks.parentId, taskId))
				.orderBy(asc(tasks.id))
				.for('update')
			const affectedTaskIds = [taskId, ...subtasks.map((subtask) => subtask.id)]

			await LinksService.softDeleteActiveLinksForTasks(transaction, affectedTaskIds, now)

			const nextPosition =
				body.position ?? (await computeNextPosition(transaction, body.target_project_id, nextStatus, null))

			const [moved] = await transaction
				.update(tasks)
				.set({
					projectId: body.target_project_id,
					status: nextStatus,
					position: nextPosition,
					updatedAt: now,
					version: sql`${tasks.version} + 1`,
				})
				.where(
					and(
						eq(tasks.id, taskId),
						eq(tasks.projectId, lockedParent.projectId),
						isNull(tasks.deletedAt),
						isNull(tasks.parentId),
						eq(tasks.version, body.expected_version),
					),
				)
				.returning(taskSelect)

			if (!moved) throw new ConflictError('Version conflict')

			await transaction
				.update(tasks)
				.set({
					updatedAt: now,
					version: sql`${tasks.version} + 1`,
				})
				.where(and(eq(tasks.parentId, taskId), isNull(tasks.deletedAt)))

			return toTask(moved)
		})
	},

	duplicate: async (db: Db, userId: string, taskId: string, actor: ActorContext): Promise<Task> => {
		return db.transaction(async (transaction) => {
			const current = await requireMemberTask(transaction, userId, taskId, { lock: 'share' })
			await assertProjectMember(transaction, userId, current.projectId, {
				lock: 'share',
				requireUnarchived: true,
			})

			const nextPosition = await computeNextPosition(
				transaction,
				current.projectId,
				current.status,
				current.parentId,
			)
			const [duplicated] = await transaction
				.insert(tasks)
				.values({
					projectId: current.projectId,
					parentId: current.parentId,
					title: current.title,
					status: current.status,
					description: current.description,
					position: nextPosition,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(taskSelect)

			if (!duplicated) throw new Error('Failed to duplicate task')

			if (current.parentId === null) {
				const subtasks = await transaction
					.select(taskSelect)
					.from(tasks)
					.where(and(eq(tasks.parentId, taskId), isNull(tasks.deletedAt)))
					.orderBy(asc(tasks.position), asc(tasks.createdAt))

				if (subtasks.length > MAX_SUBTASKS_PER_TASK) {
					throw new ConflictError('Subtask limit reached for this task')
				}
				if (subtasks.length > 0) {
					await transaction.insert(tasks).values(
						subtasks.map((subtask, index) => ({
							projectId: current.projectId,
							parentId: duplicated.id,
							title: subtask.title,
							status: subtask.status,
							description: subtask.description,
							position: (index + 1) * POSITION_STEP,
							createdBy: actor.kind,
							createdByUserId: actor.userId,
							createdByApiKeyId: actor.apiKeyId,
							createdByLabel: actor.label,
						})),
					)
				}
			}

			return toTask(duplicated)
		})
	},

	reorder: async (db: Db, userId: string, projectId: string, body: ReorderTasksBody): Promise<Task[]> => {
		const parentId = body.parent_id ?? null
		const itemIds = body.items.map((item) => item.id)
		const now = new Date()

		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, projectId, {
				lock: 'share',
				requireUnarchived: true,
			})
			const existingRows = await transaction
				.select({ id: tasks.id })
				.from(tasks)
				.where(
					and(
						eq(tasks.projectId, projectId),
						eq(tasks.status, body.status),
						inArray(tasks.id, itemIds),
						isNull(tasks.deletedAt),
						parentCondition(parentId),
					),
				)
				.orderBy(asc(tasks.id))
				.for('update')

			if (existingRows.length !== itemIds.length) {
				throw new TaskNotFoundError('One or more tasks were not found in this column')
			}

			const reordered: Task[] = []
			for (let index = 0; index < body.items.length; index += 1) {
				const item = body.items[index]
				if (!item) continue
				const [updated] = await transaction
					.update(tasks)
					.set({
						position: (index + 1) * POSITION_STEP,
						updatedAt: now,
						version: sql`${tasks.version} + 1`,
					})
					.where(
						and(
							eq(tasks.id, item.id),
							eq(tasks.projectId, projectId),
							eq(tasks.status, body.status),
							isNull(tasks.deletedAt),
							eq(tasks.version, item.expected_version),
							parentCondition(parentId),
						),
					)
					.returning(taskSelect)

				if (!updated) throw new ConflictError('Version conflict')
				reordered.push(toTask(updated))
			}
			return reordered
		})
	},
}
