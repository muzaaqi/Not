import { isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projects } from '../../db/schema'
import type { CreateProjectBody, Project } from './model'

type ProjectRow = typeof projects.$inferSelect

/**
 * Maps a Drizzle row to the snake_case wire format. Raw rows never leave the API.
 * Used in: this file
 */
export function toProject(row: ProjectRow): Project {
	return {
		id: row.id,
		name: row.name,
		icon: row.icon,
		is_inbox: row.isInbox,
		archived_at: row.archivedAt ? row.archivedAt.toISOString() : null,
		created_by: row.createdBy,
		created_at: row.createdAt.toISOString(),
		updated_at: row.updatedAt.toISOString(),
		version: row.version,
	}
}

/**
 * Project business logic. No HTTP concepts, so routes and MCP tools can share it.
 *
 * Known gap: results are not scoped by project membership yet, because authentication
 * does not exist (TASK.md, Phase 1: authorization through membership, rule 3).
 *
 * Used in: src/modules/projects/index.ts
 * Imports from: src/db/schema
 */
export const ProjectsService = {
	list: async (db: Db): Promise<Project[]> => {
		const rows = await db.select().from(projects).where(isNull(projects.deletedAt))
		return rows.map(toProject)
	},

	create: async (db: Db, body: CreateProjectBody): Promise<Project> => {
		const [row] = await db
			.insert(projects)
			.values({ name: body.name, icon: body.icon ?? null })
			.returning()
		return toProject(row)
	},
}
