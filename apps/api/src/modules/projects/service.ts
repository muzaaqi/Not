import { and, eq, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import { assertProjectMember } from './access'
import type { CreateProjectBody, Project } from './model'

type ProjectRow = typeof projects.$inferSelect

export function toProject(row: ProjectRow): Project {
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
			.select({
				id: projects.id,
				name: projects.name,
				icon: projects.icon,
				isInbox: projects.isInbox,
				pinnedAt: projects.pinnedAt,
				archivedAt: projects.archivedAt,
				createdBy: projects.createdBy,
				createdByUserId: projects.createdByUserId,
				createdByApiKeyId: projects.createdByApiKeyId,
				createdByLabel: projects.createdByLabel,
				createdAt: projects.createdAt,
				updatedAt: projects.updatedAt,
				deletedAt: projects.deletedAt,
				version: projects.version,
			})
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(
				and(
					eq(projectMembers.userId, userId),
					isNull(projectMembers.deletedAt),
					isNull(projects.deletedAt),
				),
			)
		return rows.map(toProject)
	},

	getById: async (db: Db, userId: string, projectId: string): Promise<Project> => {
		await assertProjectMember(db, userId, projectId)
		const [row] = await db
			.select()
			.from(projects)
			.where(and(eq(projects.id, projectId), isNull(projects.deletedAt)))
			.limit(1)
		return toProject(row)
	},

	create: async (db: Db, body: CreateProjectBody, actor: ActorContext): Promise<Project> => {
		return db.transaction(async (transaction) => {
			const [row] = await transaction
				.insert(projects)
				.values({
					name: body.name,
					icon: body.icon ?? null,
					createdBy: actor.actor,
					createdByUserId: actor.userId,
					createdByApiKeyId: actor.apiKeyId,
					createdByLabel: actor.label,
				})
				.returning()

			await transaction.insert(projectMembers).values({
				projectId: row.id,
				userId: actor.userId,
				role: 'owner',
				createdBy: actor.actor,
				createdByUserId: actor.userId,
				createdByApiKeyId: actor.apiKeyId,
				createdByLabel: actor.label,
			})

			return toProject(row)
		})
	},
}
