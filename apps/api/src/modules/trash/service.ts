import { and, desc, eq, isNotNull, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, tasks } from '../../db/schema'
import { ConflictError, HttpError } from '../../utils/errors'
import type {
	ListTrashQuery,
	ListTrashResponse,
	RestoreTrashResponse,
	TrashEntityType,
	TrashItem,
} from './model'

export class TrashItemNotFoundError extends HttpError {
	constructor(message = 'Trash item not found') {
		super(404, message, 'NotFoundError')
	}
}

export function sortTrashItems(items: TrashItem[], limit: number): TrashItem[] {
	return [...items]
		.sort((left, right) => {
			const timeDiff = right.deleted_at.localeCompare(left.deleted_at)
			if (timeDiff !== 0) return timeDiff
			return right.id.localeCompare(left.id)
		})
		.slice(0, limit)
}

function assertRestorableParentProject(
	entityLabel: 'task' | 'note',
	projectDeletedAt: Date | null,
	projectArchivedAt: Date | null,
): void {
	if (projectDeletedAt !== null) {
		throw new ConflictError(`Restore the parent project before restoring this ${entityLabel}`)
	}
	if (projectArchivedAt !== null) {
		throw new ConflictError(`Unarchive the project before restoring this ${entityLabel}`)
	}
}

export const TrashService = {
	list: async (db: Db, userId: string, query: ListTrashQuery): Promise<ListTrashResponse> => {
		const items: TrashItem[] = []

		if (query.type === 'all' || query.type === 'project') {
			const projectRows = await db
				.select({
					id: projects.id,
					name: projects.name,
					deletedAt: projects.deletedAt,
					version: projects.version,
				})
				.from(projects)
				.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
				.where(and(eq(projectMembers.userId, userId), isNotNull(projects.deletedAt)))
				.orderBy(desc(projects.deletedAt), desc(projects.id))
				.limit(query.limit)

			for (const row of projectRows) {
				if (!row.deletedAt) continue
				items.push({
					entity_type: 'project',
					id: row.id,
					project_id: row.id,
					project_name: row.name,
					title: row.name,
					deleted_at: row.deletedAt.toISOString(),
					version: row.version,
				})
			}
		}

		if (query.type === 'all' || query.type === 'task') {
			const taskRows = await db
				.select({
					id: tasks.id,
					projectId: tasks.projectId,
					projectName: projects.name,
					title: tasks.title,
					deletedAt: tasks.deletedAt,
					version: tasks.version,
				})
				.from(tasks)
				.innerJoin(projectMembers, eq(projectMembers.projectId, tasks.projectId))
				.innerJoin(projects, eq(projects.id, tasks.projectId))
				.where(
					and(
						eq(projectMembers.userId, userId),
						isNotNull(tasks.deletedAt),
						isNull(projectMembers.deletedAt),
						isNull(projects.deletedAt),
					),
				)
				.orderBy(desc(tasks.deletedAt), desc(tasks.id))
				.limit(query.limit)

			for (const row of taskRows) {
				if (!row.deletedAt) continue
				items.push({
					entity_type: 'task',
					id: row.id,
					project_id: row.projectId,
					project_name: row.projectName,
					title: row.title,
					deleted_at: row.deletedAt.toISOString(),
					version: row.version,
				})
			}
		}

		if (query.type === 'all' || query.type === 'note') {
			const noteRows = await db
				.select({
					id: notes.id,
					projectId: notes.projectId,
					projectName: projects.name,
					title: notes.title,
					deletedAt: notes.deletedAt,
					version: notes.version,
				})
				.from(notes)
				.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
				.innerJoin(projects, eq(projects.id, notes.projectId))
				.where(
					and(
						eq(projectMembers.userId, userId),
						isNotNull(notes.deletedAt),
						isNull(projectMembers.deletedAt),
						isNull(projects.deletedAt),
					),
				)
				.orderBy(desc(notes.deletedAt), desc(notes.id))
				.limit(query.limit)

			for (const row of noteRows) {
				if (!row.deletedAt) continue
				items.push({
					entity_type: 'note',
					id: row.id,
					project_id: row.projectId,
					project_name: row.projectName,
					title: row.title,
					deleted_at: row.deletedAt.toISOString(),
					version: row.version,
				})
			}
		}

		return { items: sortTrashItems(items, query.limit) }
	},

	restoreWithProject: async (
		db: Db,
		userId: string,
		entityType: TrashEntityType,
		entityId: string,
	): Promise<{ response: RestoreTrashResponse; projectId: string }> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			if (entityType === 'project') {
				const [existing] = await transaction
					.select({
						id: projects.id,
						isInbox: projects.isInbox,
						deletedAt: projects.deletedAt,
					})
					.from(projects)
					.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
					.where(
						and(eq(projects.id, entityId), eq(projectMembers.userId, userId), isNotNull(projects.deletedAt)),
					)
					.limit(1)
					.for('update', { of: projects })

				if (!existing) throw new TrashItemNotFoundError()
				if (existing.isInbox) {
					const [activeInbox] = await transaction
						.select({ id: projects.id })
						.from(projects)
						.where(
							and(
								eq(projects.createdByUserId, userId),
								eq(projects.isInbox, true),
								isNull(projects.deletedAt),
							),
						)
						.limit(1)
					if (activeInbox) {
						throw new ConflictError('An active General project already exists')
					}
				}

				const [restored] = await transaction
					.update(projects)
					.set({ deletedAt: null, updatedAt: now, version: sql`${projects.version} + 1` })
					.where(eq(projects.id, entityId))
					.returning({ id: projects.id, version: projects.version })
				if (!restored) throw new TrashItemNotFoundError()

				await transaction
					.update(projectMembers)
					.set({
						deletedAt: null,
						updatedAt: now,
						version: sql`${projectMembers.version} + 1`,
					})
					.where(and(eq(projectMembers.projectId, entityId), eq(projectMembers.userId, userId)))

				return {
					response: { restored: true, entity_type: 'project', id: restored.id, version: restored.version },
					projectId: restored.id,
				}
			}

			if (entityType === 'task') {
				const [existing] = await transaction
					.select({
						id: tasks.id,
						projectId: tasks.projectId,
						parentId: tasks.parentId,
						projectDeletedAt: projects.deletedAt,
						projectArchivedAt: projects.archivedAt,
					})
					.from(tasks)
					.innerJoin(projectMembers, eq(projectMembers.projectId, tasks.projectId))
					.innerJoin(projects, eq(projects.id, tasks.projectId))
					.where(
						and(
							eq(tasks.id, entityId),
							eq(projectMembers.userId, userId),
							isNull(projectMembers.deletedAt),
							isNotNull(tasks.deletedAt),
						),
					)
					.limit(1)
					.for('update', { of: [tasks, projects, projectMembers] })

				if (!existing) throw new TrashItemNotFoundError()
				assertRestorableParentProject('task', existing.projectDeletedAt, existing.projectArchivedAt)
				if (existing.parentId !== null) {
					const [parentTask] = await transaction
						.select({ id: tasks.id, deletedAt: tasks.deletedAt })
						.from(tasks)
						.where(and(eq(tasks.id, existing.parentId), eq(tasks.projectId, existing.projectId)))
						.limit(1)
					if (!parentTask || parentTask.deletedAt !== null) {
						throw new ConflictError('Restore the parent task before restoring this subtask')
					}
				}

				const [restored] = await transaction
					.update(tasks)
					.set({ deletedAt: null, updatedAt: now, version: sql`${tasks.version} + 1` })
					.where(eq(tasks.id, entityId))
					.returning({ id: tasks.id, version: tasks.version })
				if (!restored) throw new TrashItemNotFoundError()

				return {
					response: { restored: true, entity_type: 'task', id: restored.id, version: restored.version },
					projectId: existing.projectId,
				}
			}

			const [existing] = await transaction
				.select({
					id: notes.id,
					projectId: notes.projectId,
					projectDeletedAt: projects.deletedAt,
					projectArchivedAt: projects.archivedAt,
				})
				.from(notes)
				.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
				.innerJoin(projects, eq(projects.id, notes.projectId))
				.where(
					and(
						eq(notes.id, entityId),
						eq(projectMembers.userId, userId),
						isNull(projectMembers.deletedAt),
						isNotNull(notes.deletedAt),
					),
				)
				.limit(1)
				.for('update', { of: [notes, projects, projectMembers] })

			if (!existing) throw new TrashItemNotFoundError()
			assertRestorableParentProject('note', existing.projectDeletedAt, existing.projectArchivedAt)

			const [restored] = await transaction
				.update(notes)
				.set({ deletedAt: null, updatedAt: now, version: sql`${notes.version} + 1` })
				.where(eq(notes.id, entityId))
				.returning({ id: notes.id, version: notes.version })
			if (!restored) throw new TrashItemNotFoundError()

			return {
				response: { restored: true, entity_type: 'note', id: restored.id, version: restored.version },
				projectId: existing.projectId,
			}
		})
	},

	restore: async (
		db: Db,
		userId: string,
		entityType: TrashEntityType,
		entityId: string,
	): Promise<RestoreTrashResponse> => {
		const outcome = await TrashService.restoreWithProject(db, userId, entityType, entityId)
		return outcome.response
	},
}
