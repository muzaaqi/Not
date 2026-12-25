import { and, eq, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { ProjectNotFoundError } from './access'
import type { CreateProjectBody, Project } from './model'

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
	list: async (db: Db, userId: string): Promise<Project[]> => {
		const rows = await db
			.select(projectSelect)
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(
				and(eq(projectMembers.userId, userId), isNull(projectMembers.deletedAt), isNull(projects.deletedAt)),
			)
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
}
