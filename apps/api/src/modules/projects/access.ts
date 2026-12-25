import { and, eq, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import { HttpError } from '../../middleware/auth'

export type ProjectMemberRow = {
	projectId: string
	userId: string
	role: 'owner' | 'editor' | 'viewer'
}

export class ProjectNotFoundError extends HttpError {
	constructor(message = 'Project not found') {
		super(404, message, 'ProjectNotFoundError')
	}
}

export async function assertProjectMember(
	db: Db,
	userId: string,
	projectId: string,
): Promise<ProjectMemberRow> {
	const rows = await db
		.select({
			projectId: projectMembers.projectId,
			userId: projectMembers.userId,
			role: projectMembers.role,
		})
		.from(projectMembers)
		.innerJoin(projects, eq(projectMembers.projectId, projects.id))
		.where(
			and(
				eq(projectMembers.userId, userId),
				eq(projectMembers.projectId, projectId),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			),
		)
		.limit(1)

	const membership = rows[0]
	if (!membership) throw new ProjectNotFoundError()
	return membership
}
