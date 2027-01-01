import { and, asc, count, eq, inArray, isNotNull, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../../db/client'
import { taskNoteLinks, tasks } from '../../../db/schema'
import type { ActorContext } from '../../../middleware/auth'
import { CardColorSchema } from '../../../utils/card-color'
import { ConflictError, MAX_PG_INT, UnprocessableError, versionConflictError } from '../../../utils/errors'
import { LinksService } from '../../links/service'
import { assertProjectMember } from '../../projects/access'
import type {
	CreateTaskBody,
	DeletedTask,
	MoveTaskBody,
	ReorderTasksBody,
	Task,
	TaskStatus,
	UpdateTaskBody,
} from '../model'
import {
	computeNextPosition,
	MAX_SUBTASKS_PER_TASK,
	POSITION_STEP,
	parentCondition,
	requireMemberTask,
	TaskNotFoundError,
	taskSelect,
	toTask,
} from './shared'

export const taskMutations = {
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
				allowedProjectIds: actor.allowedProjectIds,
			})
			if (parentId !== null) {
				const [parent] = await transaction
					.select({ id: tasks.id, parentId: tasks.parentId })
					.from(tasks)
					.where(and(eq(tasks.id, parentId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
					.limit(1)
					.for('update')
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
					color: body.color ?? null,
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

	update: async (
		db: Db,
		userId: string,
		taskId: string,
		body: UpdateTaskBody,
		allowedProjectIds?: string[] | null,
	): Promise<Task> => {
		const initial = await requireMemberTask(db, userId, taskId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds,
			})
			const existing = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Task was moved concurrently')
			}
			const patch: Omit<Partial<typeof tasks.$inferInsert>, 'version'> & {
				version: ReturnType<typeof sql>
			} = {
				updatedAt: now,
				version: sql`${tasks.version} + 1`,
			}
			if (body.title !== undefined) patch.title = body.title
			if (body.description !== undefined) patch.description = body.description
			if (body.status !== undefined) patch.status = body.status
			if (body.color !== undefined) patch.color = body.color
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

			if (!updated) throw versionConflictError(existing.version)
			return toTask(updated)
		})
	},

	remove: async (
		db: Db,
		userId: string,
		taskId: string,
		expectedVersion: number,
		allowedProjectIds?: string[] | null,
	): Promise<DeletedTask> => {
		const initial = await requireMemberTask(db, userId, taskId)
		const now = new Date()
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds,
			})
			const existing = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			if (existing.projectId !== initial.projectId) {
				throw new ConflictError('Task was moved concurrently')
			}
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

			if (!deleted?.deletedAt) throw versionConflictError(existing.version)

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

	move: async (
		db: Db,
		userId: string,
		taskId: string,
		body: MoveTaskBody,
		allowedProjectIds?: string[] | null,
	): Promise<Task> => {
		const current = await requireMemberTask(db, userId, taskId)
		await assertProjectMember(db, userId, body.target_project_id, { allowedProjectIds })
		if (current.parentId !== null) {
			throw new ConflictError('Subtasks cannot be moved independently')
		}
		if (body.target_project_id === current.projectId) {
			throw new ConflictError('Task is already in the target project')
		}
		if (current.version !== body.expected_version) {
			throw versionConflictError(current.version)
		}

		const nextStatus = body.status ?? current.status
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
			const lockedParent = await requireMemberTask(transaction, userId, taskId, { lock: 'update' })
			if (lockedParent.projectId !== current.projectId) {
				throw new ConflictError('Task was moved concurrently')
			}
			if (lockedParent.parentId !== null) {
				throw new ConflictError('Subtasks cannot be moved independently')
			}
			if (lockedParent.version !== body.expected_version) {
				throw versionConflictError(lockedParent.version)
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

			if (!moved) throw versionConflictError(lockedParent.version)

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

	countDeleteImpact: async (
		db: Db,
		userId: string,
		taskId: string,
		allowedProjectIds?: string[] | null,
	): Promise<{ affectedSubtaskCount: number; affectedLinkCount: number }> => {
		const existing = await requireMemberTask(db, userId, taskId)
		await assertProjectMember(db, userId, existing.projectId, { allowedProjectIds })
		const activeSubtasks = await db
			.select({ id: tasks.id })
			.from(tasks)
			.where(and(eq(tasks.parentId, taskId), isNull(tasks.deletedAt)))
		const affectedTaskIds = [taskId, ...activeSubtasks.map((subtask) => subtask.id)]
		const [linkCountRow] = await db
			.select({ total: count() })
			.from(taskNoteLinks)
			.where(and(inArray(taskNoteLinks.taskId, affectedTaskIds), isNull(taskNoteLinks.deletedAt)))
		return {
			affectedSubtaskCount: activeSubtasks.length,
			affectedLinkCount: Number(linkCountRow?.total ?? 0),
		}
	},

	duplicateWithCount: async (
		db: Db,
		userId: string,
		taskId: string,
		actor: ActorContext,
		options: { status?: TaskStatus } = {},
	): Promise<{ task: Task; copiedSubtaskCount: number }> => {
		const initial = await requireMemberTask(db, userId, taskId)
		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, initial.projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds: actor.allowedProjectIds,
			})
			const current = await requireMemberTask(transaction, userId, taskId, { lock: 'share' })
			if (current.projectId !== initial.projectId) {
				throw new ConflictError('Task was moved concurrently')
			}

			const nextStatus = options.status ?? current.status
			const nextPosition = await computeNextPosition(
				transaction,
				current.projectId,
				nextStatus,
				current.parentId,
			)
			const [duplicated] = await transaction
				.insert(tasks)
				.values({
					projectId: current.projectId,
					parentId: current.parentId,
					title: current.title,
					status: nextStatus,
					description: current.description,
					color: current.color,
					position: nextPosition,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(taskSelect)

			if (!duplicated) throw new Error('Failed to duplicate task')

			let copiedSubtaskCount = 0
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
							status: options.status ?? subtask.status,
							description: subtask.description,
							color: subtask.color,
							position: (index + 1) * POSITION_STEP,
							createdBy: actor.kind,
							createdByUserId: actor.userId,
							createdByApiKeyId: actor.apiKeyId,
							createdByLabel: actor.label,
						})),
					)
					copiedSubtaskCount = subtasks.length
				}
			}

			return { task: toTask(duplicated), copiedSubtaskCount }
		})
	},

	duplicate: async (
		db: Db,
		userId: string,
		taskId: string,
		actor: ActorContext,
		options: { status?: TaskStatus } = {},
	): Promise<Task> => {
		const result = await taskMutations.duplicateWithCount(db, userId, taskId, actor, options)
		return result.task
	},

	reorder: async (
		db: Db,
		userId: string,
		projectId: string,
		body: ReorderTasksBody,
		allowedProjectIds?: string[] | null,
	): Promise<Task[]> => {
		const parentId = body.parent_id ?? null
		const itemIds = body.items.map((item) => item.id)
		const now = new Date()

		return db.transaction(async (transaction) => {
			await assertProjectMember(transaction, userId, projectId, {
				lock: 'share',
				requireUnarchived: true,
				allowedProjectIds,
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

				if (!updated) throw versionConflictError()
				reordered.push(toTask(updated))
			}
			return reordered
		})
	},

	softDeleteForRevert: async (
		transaction: Db,
		projectId: string,
		taskId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [parentTask] = await transaction
			.select({ id: tasks.id, version: tasks.version })
			.from(tasks)
			.where(and(eq(tasks.id, taskId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
			.limit(1)
			.for('update')
		if (!parentTask) {
			throw new ConflictError('Task is no longer available in this project to revert')
		}
		if (parentTask.version !== expectedAfterVersion) {
			throw new ConflictError('Task was modified after this agent action')
		}
		const subtaskRows = await transaction
			.select({ id: tasks.id })
			.from(tasks)
			.where(and(eq(tasks.parentId, taskId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
			.orderBy(asc(tasks.id))
			.for('update')
		const taskIdsToDelete = [taskId, ...subtaskRows.map((row) => row.id)]
		await transaction
			.update(tasks)
			.set({ deletedAt: now, updatedAt: now, version: sql`${tasks.version} + 1` })
			.where(and(inArray(tasks.id, taskIdsToDelete), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
		await LinksService.softDeleteActiveLinksForTasks(transaction, taskIdsToDelete, now)
	},

	restoreSnapshotForRevert: async (
		transaction: Db,
		projectId: string,
		taskId: string,
		snapshot: Record<string, unknown>,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentTask] = await transaction
			.select({ id: tasks.id, version: tasks.version })
			.from(tasks)
			.where(and(eq(tasks.id, taskId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
			.limit(1)
			.for('update')
		if (!currentTask) {
			throw new ConflictError('Task is no longer available in this project to revert')
		}
		if (currentTask.version !== expectedAfterVersion) {
			throw new ConflictError('Task was modified after this agent action')
		}
		const patch: Omit<Partial<typeof tasks.$inferInsert>, 'version'> & {
			version: ReturnType<typeof sql>
		} = {
			updatedAt: now,
			version: sql`${tasks.version} + 1`,
		}
		if ('title' in snapshot) {
			if (typeof snapshot.title !== 'string' || snapshot.title.trim().length === 0) {
				throw new ConflictError('Invalid snapshot title for revert')
			}
			patch.title = snapshot.title.trim()
		}
		if ('description' in snapshot) {
			if (typeof snapshot.description !== 'string') {
				throw new ConflictError('Invalid snapshot description for revert')
			}
			patch.description = snapshot.description
		}
		if ('status' in snapshot) {
			if (snapshot.status !== 'todo' && snapshot.status !== 'doing' && snapshot.status !== 'done') {
				throw new ConflictError('Invalid snapshot status for revert')
			}
			patch.status = snapshot.status
		}
		if ('color' in snapshot) {
			const parsedColor = CardColorSchema.nullable().safeParse(snapshot.color)
			if (!parsedColor.success) {
				throw new ConflictError('Invalid snapshot color for revert')
			}
			patch.color = parsedColor.data
		}
		if ('position' in snapshot) {
			if (
				typeof snapshot.position !== 'number' ||
				!Number.isInteger(snapshot.position) ||
				snapshot.position < 0 ||
				snapshot.position > MAX_PG_INT
			) {
				throw new ConflictError('Invalid snapshot position for revert')
			}
			patch.position = snapshot.position
		}
		await transaction
			.update(tasks)
			.set(patch)
			.where(and(eq(tasks.id, taskId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
	},

	restoreDeletedForRevert: async (
		transaction: Db,
		projectId: string,
		taskId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [deletedTask] = await transaction
			.select({
				id: tasks.id,
				version: tasks.version,
				parentId: tasks.parentId,
			})
			.from(tasks)
			.where(and(eq(tasks.id, taskId), eq(tasks.projectId, projectId), isNotNull(tasks.deletedAt)))
			.limit(1)
			.for('update')
		if (!deletedTask) {
			throw new ConflictError('Task is no longer available in this project to revert')
		}
		if (deletedTask.version !== expectedAfterVersion) {
			throw new ConflictError('Task was modified after this agent action')
		}
		if (deletedTask.parentId !== null) {
			const [activeParent] = await transaction
				.select({ id: tasks.id })
				.from(tasks)
				.where(
					and(eq(tasks.id, deletedTask.parentId), eq(tasks.projectId, projectId), isNull(tasks.deletedAt)),
				)
				.limit(1)
			if (!activeParent) {
				throw new ConflictError('Parent task is no longer active in this project')
			}
		}
		await transaction
			.update(tasks)
			.set({ deletedAt: null, updatedAt: now, version: sql`${tasks.version} + 1` })
			.where(and(eq(tasks.id, taskId), eq(tasks.projectId, projectId), isNotNull(tasks.deletedAt)))
	},
}
