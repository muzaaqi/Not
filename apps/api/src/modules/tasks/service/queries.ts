import { and, asc, count, desc, eq, inArray, isNotNull, isNull, ne, type SQL, sql } from 'drizzle-orm'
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

type ListTasksFilters = {
	status?: TaskStatus
	excludeStatus?: TaskStatus
	parentId?: string
	includeSubtasks?: boolean
	onlySubtasks?: boolean
	cursor?: string
	limit?: number
}

export type TaskStatusCounts = {
	todo: number
	doing: number
	done: number
	open_subtasks: number
}

export type ProjectBoardSnapshot = {
	counts: TaskStatusCounts
	in_progress: PaginatedTasks
	next_tasks: PaginatedTasks
	open_subtasks: PaginatedTasks
}

async function queryTasksInProject(
	db: Db,
	projectId: string,
	filters: ListTasksFilters = {},
): Promise<PaginatedTasks> {
	const limit = resolvePageLimit(filters.limit)
	const conditions: SQL[] = [eq(tasks.projectId, projectId), isNull(tasks.deletedAt)]
	if (filters.status !== undefined) {
		conditions.push(eq(tasks.status, filters.status))
	} else if (filters.excludeStatus !== undefined) {
		conditions.push(ne(tasks.status, filters.excludeStatus))
	}
	if (filters.parentId !== undefined) {
		conditions.push(eq(tasks.parentId, filters.parentId))
	} else if (filters.onlySubtasks) {
		conditions.push(isNotNull(tasks.parentId))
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
}

async function queryStatusCountsInProject(db: Db, projectId: string): Promise<TaskStatusCounts> {
	const statusRows = await db
		.select({ status: tasks.status, total: count() })
		.from(tasks)
		.where(and(eq(tasks.projectId, projectId), isNull(tasks.deletedAt), isNull(tasks.parentId)))
		.groupBy(tasks.status)
	const [subtaskRow] = await db
		.select({ total: count() })
		.from(tasks)
		.where(
			and(
				eq(tasks.projectId, projectId),
				isNull(tasks.deletedAt),
				isNotNull(tasks.parentId),
				ne(tasks.status, 'done'),
			),
		)
	const counts: TaskStatusCounts = {
		todo: 0,
		doing: 0,
		done: 0,
		open_subtasks: Number(subtaskRow?.total ?? 0),
	}
	for (const row of statusRows) {
		counts[row.status] = Number(row.total)
	}
	return counts
}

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
		filters: ListTasksFilters = {},
	): Promise<PaginatedTasks> => {
		await assertProjectMember(db, userId, projectId)
		return queryTasksInProject(db, projectId, filters)
	},

	getProjectBoardSnapshot: async (
		db: Db,
		userId: string,
		projectId: string,
		limits: { inProgressLimit: number; nextTasksLimit: number; openSubtasksLimit: number },
	): Promise<ProjectBoardSnapshot> => {
		await assertProjectMember(db, userId, projectId)
		const counts = await queryStatusCountsInProject(db, projectId)
		const inProgress = await queryTasksInProject(db, projectId, {
			status: 'doing',
			limit: limits.inProgressLimit,
		})
		const nextTasks = await queryTasksInProject(db, projectId, {
			status: 'todo',
			limit: limits.nextTasksLimit,
		})
		const openSubtasks = await queryTasksInProject(db, projectId, {
			onlySubtasks: true,
			excludeStatus: 'done',
			limit: limits.openSubtasksLimit,
		})
		return {
			counts,
			in_progress: inProgress,
			next_tasks: nextTasks,
			open_subtasks: openSubtasks,
		}
	},

	listActive: async (
		db: Db,
		userId: string,
		options: { cursor?: string; limit?: number; allowedProjectIds?: string[] | null } = {},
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
		if (options.allowedProjectIds !== null && options.allowedProjectIds !== undefined) {
			conditions.push(
				options.allowedProjectIds.length > 0
					? inArray(tasks.projectId, options.allowedProjectIds)
					: sql`false`,
			)
		}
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
