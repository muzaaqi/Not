import { isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projects } from '../../db/schema'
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
	list: async (db: Db): Promise<Project[]> => {
		const rows = await db.select().from(projects).where(isNull(projects.deletedAt))
		return rows.map(toProject)
	},

	create: async (
		db: Db,
		body: CreateProjectBody,
		createdByUserId = 'system-placeholder',
	): Promise<Project> => {
		const [row] = await db
			.insert(projects)
			.values({ name: body.name, icon: body.icon ?? null, createdByUserId })
			.returning()
		return toProject(row)
	},
}
