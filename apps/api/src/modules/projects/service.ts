import { and, count, desc, eq, isNotNull, isNull, or, type SQL, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, tasks } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { CardColorSchema } from '../../utils/card-color'
import { ConflictError, versionConflictError } from '../../utils/errors'
import {
	buildPinnedUpdatedIdCursorCondition,
	decodeCursor,
	encodeCursor,
	formatNullablePgTimestampCursorSql,
	formatPgTimestampCursorSql,
	PinnedUpdatedIdCursorSchema,
	paginateRows,
	requireSql,
	resolveNullableTimestampCursor,
	resolvePageLimit,
	resolveTimestampCursor,
} from '../../utils/pagination'
import {
	assertProjectMember,
	buildAllowedProjectIdsCondition,
	ProjectArchivedError,
	ProjectNotFoundError,
} from './access'
import type {
	CreateProjectBody,
	DeletedProject,
	PaginatedProjects,
	Project,
	UpdateProjectBody,
} from './model'

type ProjectWireRow = Pick<
	typeof projects.$inferSelect,
	| 'id'
	| 'name'
	| 'icon'
	| 'color'
	| 'isInbox'
	| 'pinnedAt'
	| 'archivedAt'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

const ProjectCursorSchema = PinnedUpdatedIdCursorSchema.extend({
	is_inbox: z.boolean(),
})

const projectSelect = {
	id: projects.id,
	name: projects.name,
	icon: projects.icon,
	color: projects.color,
	isInbox: projects.isInbox,
	pinnedAt: projects.pinnedAt,
	archivedAt: projects.archivedAt,
	createdBy: projects.createdBy,
	createdByLabel: projects.createdByLabel,
	createdAt: projects.createdAt,
	updatedAt: projects.updatedAt,
	version: projects.version,
}

type MemberProjectState = {
	isInbox: boolean
	pinnedAt: Date | null
	archivedAt: Date | null
	version: number
}

async function lockMemberProjectForUpdate(
	transaction: Db,
	userId: string,
	projectId: string,
): Promise<MemberProjectState> {
	const [row] = await transaction
		.select({
			isInbox: projects.isInbox,
			pinnedAt: projects.pinnedAt,
			archivedAt: projects.archivedAt,
			version: projects.version,
		})
		.from(projects)
		.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
		.where(
			and(
				eq(projectMembers.userId, userId),
				eq(projectMembers.projectId, projectId),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			),
		)
		.limit(1)
		.for('update', { of: projects })
	if (!row) throw new ProjectNotFoundError()
	await assertProjectMember(transaction, userId, projectId, { lock: 'share' })
	return row
}

function buildProjectCursorCondition(rawCursor: string): SQL {
	const cursor = decodeCursor(rawCursor, ProjectCursorSchema)
	const afterPinnedUpdatedId = buildPinnedUpdatedIdCursorCondition(
		{ pinnedAt: projects.pinnedAt, updatedAt: projects.updatedAt, id: projects.id },
		cursor,
	)
	if (cursor.is_inbox) {
		return requireSql(or(eq(projects.isInbox, false), and(eq(projects.isInbox, true), afterPinnedUpdatedId)))
	}
	return requireSql(and(eq(projects.isInbox, false), afterPinnedUpdatedId))
}

export function toProject(row: ProjectWireRow): Project {
	return {
		id: row.id,
		name: row.name,
		icon: row.icon,
		color: row.color,
		is_inbox: row.isInbox,
		pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
		archived_at: row.archivedAt ? row.archivedAt.toISOString() : null,
		created_by: row.createdBy,
		created_by_label: row.createdByLabel,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

export const ProjectsService = {
	list: async (
		db: Db,
		userId: string,
		options: {
			includeArchived?: boolean
			cursor?: string
			limit?: number
			allowedProjectIds?: string[] | null
		} = {},
	): Promise<PaginatedProjects> => {
		const limit = resolvePageLimit(options.limit)
		const conditions: SQL[] = [
			eq(projectMembers.userId, userId),
			isNull(projectMembers.deletedAt),
			isNull(projects.deletedAt),
		]
		const scopeCondition = buildAllowedProjectIdsCondition(projects.id, options.allowedProjectIds)
		if (scopeCondition) {
			conditions.push(scopeCondition)
		}
		if (!options.includeArchived) {
			conditions.push(isNull(projects.archivedAt))
		}
		if (options.cursor !== undefined) {
			conditions.push(buildProjectCursorCondition(options.cursor))
		}
		const rows = await db
			.select({
				...projectSelect,
				pinnedAtCursor: formatNullablePgTimestampCursorSql(projects.pinnedAt),
				updatedAtCursor: formatPgTimestampCursorSql(projects.updatedAt),
			})
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(and(...conditions))
			.orderBy(
				desc(projects.isInbox),
				sql`${projects.pinnedAt} DESC NULLS LAST`,
				desc(projects.updatedAt),
				desc(projects.id),
			)
			.limit(limit + 1)
		return paginateRows(rows, limit, toProject, (lastProject) =>
			encodeCursor({
				is_inbox: lastProject.isInbox,
				pinned_at: resolveNullableTimestampCursor(lastProject.pinnedAtCursor, lastProject.pinnedAt),
				updated_at: resolveTimestampCursor(lastProject.updatedAtCursor, lastProject.updatedAt),
				id: lastProject.id,
			}),
		)
	},

	getById: async (db: Db, userId: string, projectId: string): Promise<Project> => {
		const [row] = await db
			.select(projectSelect)
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(
				and(
					eq(projectMembers.userId, userId),
					eq(projectMembers.projectId, projectId),
					isNull(projectMembers.deletedAt),
					isNull(projects.deletedAt),
				),
			)
			.limit(1)
		if (!row) throw new ProjectNotFoundError()
		return toProject(row)
	},

	create: async (db: Db, body: CreateProjectBody, actor: ActorContext): Promise<Project> => {
		return db.transaction(async (transaction) => {
			const [row] = await transaction
				.insert(projects)
				.values({
					name: body.name,
					icon: body.icon ?? null,
					color: body.color ?? null,
					createdBy: actor.kind,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning(projectSelect)

			if (!row) throw new Error('Failed to create project')

			await transaction.insert(projectMembers).values({
				projectId: row.id,
				userId: actor.userId,
				role: 'owner',
				createdBy: actor.kind,
				createdByUserId: actor.userId,
				createdByApiKeyId: actor.apiKeyId,
				createdByLabel: actor.label,
			})

			return toProject(row)
		})
	},

	update: async (db: Db, userId: string, projectId: string, body: UpdateProjectBody): Promise<Project> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			const existing = await lockMemberProjectForUpdate(transaction, userId, projectId)
			if (existing.archivedAt !== null && body.archived !== false) {
				throw new ProjectArchivedError()
			}
			if (existing.isInbox && body.archived === true) {
				throw new ConflictError('Cannot archive the General project')
			}

			const patch: Omit<Partial<typeof projects.$inferInsert>, 'version'> & {
				version: ReturnType<typeof sql>
			} = {
				updatedAt: now,
				version: sql`${projects.version} + 1`,
			}
			if (body.name !== undefined) patch.name = body.name
			if (body.icon !== undefined) patch.icon = body.icon
			if (body.color !== undefined) patch.color = body.color
			if (body.pinned !== undefined) patch.pinnedAt = body.pinned ? (existing.pinnedAt ?? now) : null
			if (body.archived !== undefined) patch.archivedAt = body.archived ? (existing.archivedAt ?? now) : null

			const whereConditions = [
				eq(projects.id, projectId),
				isNull(projects.deletedAt),
				eq(projects.version, body.expected_version),
			]
			if (body.archived === true) {
				whereConditions.push(eq(projects.isInbox, false))
			}

			const [updated] = await transaction
				.update(projects)
				.set(patch)
				.where(and(...whereConditions))
				.returning(projectSelect)

			if (!updated) throw versionConflictError(existing.version)
			return toProject(updated)
		})
	},

	countDeleteImpact: async (
		db: Db,
		userId: string,
		projectId: string,
		allowedProjectIds?: string[] | null,
	): Promise<{ affectedTaskCount: number; affectedNoteCount: number }> => {
		await assertProjectMember(db, userId, projectId, { allowedProjectIds })
		const [taskCountRow] = await db
			.select({ total: count() })
			.from(tasks)
			.where(and(eq(tasks.projectId, projectId), isNull(tasks.deletedAt)))
		const [noteCountRow] = await db
			.select({ total: count() })
			.from(notes)
			.where(and(eq(notes.projectId, projectId), isNull(notes.deletedAt)))
		return {
			affectedTaskCount: Number(taskCountRow?.total ?? 0),
			affectedNoteCount: Number(noteCountRow?.total ?? 0),
		}
	},

	remove: async (
		db: Db,
		userId: string,
		projectId: string,
		expectedVersion: number,
	): Promise<DeletedProject> => {
		const now = new Date()
		return db.transaction(async (transaction) => {
			const existing = await lockMemberProjectForUpdate(transaction, userId, projectId)
			if (existing.isInbox) {
				throw new ConflictError('Cannot delete the General project')
			}

			const [deleted] = await transaction
				.update(projects)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${projects.version} + 1`,
				})
				.where(
					and(
						eq(projects.id, projectId),
						isNull(projects.deletedAt),
						eq(projects.isInbox, false),
						eq(projects.version, expectedVersion),
					),
				)
				.returning({
					id: projects.id,
					deletedAt: projects.deletedAt,
					version: projects.version,
				})

			if (!deleted?.deletedAt) throw versionConflictError(existing.version)

			await transaction
				.update(projectMembers)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${projectMembers.version} + 1`,
				})
				.where(and(eq(projectMembers.projectId, projectId), isNull(projectMembers.deletedAt)))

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
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentProject] = await transaction
			.select({ id: projects.id, version: projects.version, isInbox: projects.isInbox })
			.from(projects)
			.where(and(eq(projects.id, projectId), isNull(projects.deletedAt)))
			.limit(1)
			.for('update')
		if (!currentProject || currentProject.isInbox) {
			throw new ConflictError('Project is no longer available to revert')
		}
		if (currentProject.version !== expectedAfterVersion) {
			throw new ConflictError('Project was modified after this agent action')
		}
		await transaction
			.update(projects)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${projects.version} + 1`,
			})
			.where(and(eq(projects.id, projectId), isNull(projects.deletedAt), eq(projects.isInbox, false)))
		await transaction
			.update(projectMembers)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${projectMembers.version} + 1`,
			})
			.where(and(eq(projectMembers.projectId, projectId), isNull(projectMembers.deletedAt)))
	},

	restoreSnapshotForRevert: async (
		transaction: Db,
		projectId: string,
		snapshot: Record<string, unknown>,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [currentProject] = await transaction
			.select({ id: projects.id, version: projects.version, isInbox: projects.isInbox })
			.from(projects)
			.where(and(eq(projects.id, projectId), isNull(projects.deletedAt)))
			.limit(1)
			.for('update')
		if (!currentProject) {
			throw new ConflictError('Project is no longer available to revert')
		}
		if (currentProject.version !== expectedAfterVersion) {
			throw new ConflictError('Project was modified after this agent action')
		}
		const patch: Omit<Partial<typeof projects.$inferInsert>, 'version'> & {
			version: ReturnType<typeof sql>
		} = {
			updatedAt: now,
			version: sql`${projects.version} + 1`,
		}
		if ('name' in snapshot) {
			if (typeof snapshot.name !== 'string' || snapshot.name.trim().length === 0) {
				throw new ConflictError('Invalid snapshot name for revert')
			}
			patch.name = snapshot.name.trim()
		}
		if ('icon' in snapshot) {
			if (snapshot.icon !== null && typeof snapshot.icon !== 'string') {
				throw new ConflictError('Invalid snapshot icon for revert')
			}
			patch.icon = snapshot.icon
		}
		if ('color' in snapshot) {
			const parsedColor = CardColorSchema.nullable().safeParse(snapshot.color)
			if (!parsedColor.success) {
				throw new ConflictError('Invalid snapshot color for revert')
			}
			patch.color = parsedColor.data
		}
		if ('pinned_at' in snapshot) {
			if (snapshot.pinned_at === null) {
				patch.pinnedAt = null
			} else {
				const parsedDate = z.iso.datetime().safeParse(snapshot.pinned_at)
				if (!parsedDate.success) {
					throw new ConflictError('Invalid snapshot pinned_at for revert')
				}
				patch.pinnedAt = new Date(parsedDate.data)
			}
		}
		if ('archived_at' in snapshot && !currentProject.isInbox) {
			if (snapshot.archived_at === null) {
				patch.archivedAt = null
			} else {
				const parsedDate = z.iso.datetime().safeParse(snapshot.archived_at)
				if (!parsedDate.success) {
					throw new ConflictError('Invalid snapshot archived_at for revert')
				}
				patch.archivedAt = new Date(parsedDate.data)
			}
		}
		await transaction
			.update(projects)
			.set(patch)
			.where(and(eq(projects.id, projectId), isNull(projects.deletedAt)))
	},

	restoreDeletedForRevert: async (
		transaction: Db,
		userId: string,
		projectId: string,
		expectedAfterVersion: number | undefined,
		now: Date,
	): Promise<void> => {
		if (expectedAfterVersion === undefined) {
			throw new ConflictError('Missing snapshot version for revert')
		}
		const [deletedProject] = await transaction
			.select({
				id: projects.id,
				version: projects.version,
				deletedAt: projects.deletedAt,
			})
			.from(projects)
			.where(and(eq(projects.id, projectId), isNotNull(projects.deletedAt)))
			.limit(1)
			.for('update')
		if (!deletedProject?.deletedAt) {
			throw new ConflictError('Project is no longer available to revert')
		}
		if (deletedProject.version !== expectedAfterVersion) {
			throw new ConflictError('Project was modified after this agent action')
		}
		const [membership] = await transaction
			.select({ id: projectMembers.id })
			.from(projectMembers)
			.where(
				and(
					eq(projectMembers.projectId, projectId),
					eq(projectMembers.userId, userId),
					eq(projectMembers.deletedAt, deletedProject.deletedAt),
				),
			)
			.limit(1)
		if (!membership) {
			throw new ConflictError('Project membership is no longer available to revert')
		}
		await transaction
			.update(projects)
			.set({
				deletedAt: null,
				updatedAt: now,
				version: sql`${projects.version} + 1`,
			})
			.where(and(eq(projects.id, projectId), isNotNull(projects.deletedAt)))
		await transaction
			.update(projectMembers)
			.set({
				deletedAt: null,
				updatedAt: now,
				version: sql`${projectMembers.version} + 1`,
			})
			.where(
				and(
					eq(projectMembers.projectId, projectId),
					eq(projectMembers.userId, userId),
					eq(projectMembers.deletedAt, deletedProject.deletedAt),
				),
			)
	},
}
