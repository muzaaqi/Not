import { and, eq, gt, isNull, lt, or, type SQL, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../../../db/client'
import { projectMembers, projects, tasks } from '../../../db/schema'
import { ConflictError, HttpError, MAX_PG_INT } from '../../../utils/errors'
import {
	CursorTimestampSchema,
	decodeCursor,
	encodeCursor,
	requireSql,
	resolveTimestampCursor,
} from '../../../utils/pagination'
import type { ActiveTask, Task, TaskStatus } from '../model'

export const POSITION_STEP = 1024
export const MAX_SUBTASKS_PER_TASK = 200

export class TaskNotFoundError extends HttpError {
	constructor(message = 'Task not found') {
		super(404, message, 'TaskNotFoundError')
	}
}

export type TaskWireRow = Pick<
	typeof tasks.$inferSelect,
	| 'id'
	| 'projectId'
	| 'parentId'
	| 'title'
	| 'status'
	| 'description'
	| 'color'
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

export const taskSelect = {
	id: tasks.id,
	projectId: tasks.projectId,
	parentId: tasks.parentId,
	title: tasks.title,
	status: tasks.status,
	description: tasks.description,
	color: tasks.color,
	position: tasks.position,
	createdBy: tasks.createdBy,
	createdByLabel: tasks.createdByLabel,
	createdAt: tasks.createdAt,
	updatedAt: tasks.updatedAt,
	version: tasks.version,
}

export const activeTaskSelect = {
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
		color: row.color,
		position: row.position,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

export function toActiveTask(
	row: TaskWireRow & { projectName: string; projectIcon: string | null },
): ActiveTask {
	return {
		...toTask(row),
		project_name: row.projectName,
		project_icon: row.projectIcon,
	}
}

export function buildTaskPositionCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, TaskPositionCursorSchema)
	const createdAtValue = sql`${cursor.created_at}::timestamptz`
	return requireSql(
		or(
			gt(tasks.position, cursor.position),
			and(eq(tasks.position, cursor.position), gt(tasks.createdAt, createdAtValue)),
			and(eq(tasks.position, cursor.position), eq(tasks.createdAt, createdAtValue), gt(tasks.id, cursor.id)),
		),
	)
}

export function buildActiveTaskCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, ActiveTaskCursorSchema)
	const updatedAtValue = sql`${cursor.updated_at}::timestamptz`
	return requireSql(
		or(
			lt(tasks.updatedAt, updatedAtValue),
			and(eq(tasks.updatedAt, updatedAtValue), lt(tasks.id, cursor.id)),
		),
	)
}

export function encodeTaskPositionCursor(task: TaskWireRow & { createdAtCursor?: string }): string {
	return encodeCursor({
		position: task.position,
		created_at: resolveTimestampCursor(task.createdAtCursor, task.createdAt),
		id: task.id,
	})
}

export function encodeActiveTaskCursor(task: TaskWireRow & { updatedAtCursor?: string }): string {
	return encodeCursor({
		updated_at: resolveTimestampCursor(task.updatedAtCursor, task.updatedAt),
		id: task.id,
	})
}

export async function requireMemberTask(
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

export function parentCondition(parentId: string | null) {
	return parentId === null ? isNull(tasks.parentId) : eq(tasks.parentId, parentId)
}

export async function computeNextPosition(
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
