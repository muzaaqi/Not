import { and, desc, eq, isNull, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ConflictError } from '../../utils/errors'
import { ProjectNotFoundError } from './access'
import type { CreateProjectBody, DeletedProject, Project, UpdateProjectBody } from './model'

type ProjectWireRow = Pick<
	typeof projects.$inferSelect,
	| 'id'
	| 'name'
	| 'icon'
	| 'isInbox'
	| 'pinnedAt'
	| 'archivedAt'
	| 'createdBy'
	| 'createdByLabel'
	| 'createdAt'
	| 'updatedAt'
	| 'version'
>

const DEFAULT_LIST_LIMIT = 100

const projectSelect = {
	id: projects.id,
	name: projects.name,
	icon: projects.icon,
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
}

async function requireMemberProject(db: Db, userId: string, projectId: string): Promise<MemberProjectState> {
	const [row] = await db
		.select({
			isInbox: projects.isInbox,
			pinnedAt: projects.pinnedAt,
			archivedAt: projects.archivedAt,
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
	if (!row) throw new ProjectNotFoundError()
	return row
}

export function toProject(row: ProjectWireRow): Project {
	return {
		id: row.id,
		name: row.name,
		icon: row.icon,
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
	list: async (db: Db, userId: string, options: { includeArchived?: boolean } = {}): Promise<Project[]> => {
		const conditions = [
			eq(projectMembers.userId, userId),
			isNull(projectMembers.deletedAt),
			isNull(projects.deletedAt),
		]
		if (!options.includeArchived) {
			conditions.push(isNull(projects.archivedAt))
		}
		const rows = await db
			.select(projectSelect)
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(and(...conditions))
			.orderBy(desc(projects.isInbox), sql`${projects.pinnedAt} DESC NULLS LAST`, desc(projects.updatedAt))
			.limit(DEFAULT_LIST_LIMIT)
		return rows.map(toProject)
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
		const existing = await requireMemberProject(db, userId, projectId)
		if (existing.isInbox && body.archived === true) {
			throw new ConflictError('Cannot archive the General project')
		}

		const now = new Date()
		const patch: Omit<Partial<typeof projects.$inferInsert>, 'version'> & {
			version: ReturnType<typeof sql>
		} = {
			updatedAt: now,
			version: sql`${projects.version} + 1`,
		}
		if (body.name !== undefined) patch.name = body.name
		if (body.icon !== undefined) patch.icon = body.icon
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

		const [updated] = await db
			.update(projects)
			.set(patch)
			.where(and(...whereConditions))
			.returning(projectSelect)

		if (!updated) throw new ConflictError('Version conflict')
		return toProject(updated)
	},

	remove: async (
		db: Db,
		userId: string,
		projectId: string,
		expectedVersion: number,
	): Promise<DeletedProject> => {
		const existing = await requireMemberProject(db, userId, projectId)
		if (existing.isInbox) {
			throw new ConflictError('Cannot delete the General project')
		}

		const now = new Date()
		return db.transaction(async (transaction) => {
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

			if (!deleted?.deletedAt) throw new ConflictError('Version conflict')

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
}
