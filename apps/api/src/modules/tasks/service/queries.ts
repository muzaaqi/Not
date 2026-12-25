import { and, asc, desc, eq, inArray, isNull, type SQL } from 'drizzle-orm'
import type { Db } from '../../../db/client'
import { projectMembers, projects, tasks } from '../../../db/schema'
import { formatPgTimestampCursorSql, paginateRows, resolvePageLimit } from '../../../utils/pagination'
import { assertProjectMember } from '../../projects/access'
import type { PaginatedActiveTasks, PaginatedTasks, Task, TaskStatus } from '../model'
import {
	activeTaskSelect,
	buildActiveTaskCursorCondition,
	buildTaskPositionCursorCondition,
	encodeActiveTaskCursor,
	encodeTaskPositionCursor,
	requireMemberTask,
	taskSelect,
	toActiveTask,
	toTask,
} from './shared'

export const taskQueries = {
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
		const cursorCondition =
			options.cursor !== undefined ? buildTaskPositionCursorCondition(options.cursor) : undefined
		if (taskIds.length === 0) return { items: [], next_cursor: null }
		const conditions: SQL[] = [
			eq(tasks.projectId, projectId),
			inArray(tasks.id, taskIds),
			isNull(tasks.deletedAt),
		]
		if (cursorCondition !== undefined) {
			conditions.push(cursorCondition)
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
		return paginateRows(rows, limit, toTask, encodeTaskPositionCursor)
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
		return paginateRows(rows, limit, toTask, encodeTaskPositionCursor)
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
		return paginateRows(rows, limit, toActiveTask, encodeActiveTaskCursor)
	},

	getById: async (db: Db, userId: string, taskId: string): Promise<Task> => {
		const row = await requireMemberTask(db, userId, taskId)
		return toTask(row)
	},
}
