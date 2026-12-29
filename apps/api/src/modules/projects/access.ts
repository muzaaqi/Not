import { and, eq, inArray, isNull, type SQL, sql } from 'drizzle-orm'
import type { PgColumn } from 'drizzle-orm/pg-core'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import { ConflictError, ForbiddenError, HttpError } from '../../utils/errors'

export function buildAllowedProjectIdsCondition(
	projectIdColumn: PgColumn,
	allowedProjectIds?: string[] | null,
): SQL | undefined {
	if (allowedProjectIds === null || allowedProjectIds === undefined) {
		return undefined
	}
	return allowedProjectIds.length > 0 ? inArray(projectIdColumn, allowedProjectIds) : sql`false`
}

export type ProjectMemberRow = {
	projectId: string
	userId: string
	role: 'owner' | 'editor' | 'viewer'
	archivedAt: Date | null
}

export class ProjectNotFoundError extends HttpError {
	constructor(message = 'Project not found') {
		super(404, message, 'ProjectNotFoundError')
	}
}

export class ProjectArchivedError extends ConflictError {
	constructor(message = 'Archived project is read-only; unarchive it first') {
		super(message)
		this.name = 'ProjectArchivedError'
	}
}

export async function assertProjectMember(
	db: Db,
	userId: string,
	projectId: string,
	options: {
		lock?: 'share' | 'update'
		requireUnarchived?: boolean
		allowedProjectIds?: string[] | null
	} = {},
): Promise<ProjectMemberRow> {
	const baseQuery = db
		.select({
			projectId: projectMembers.projectId,
			userId: projectMembers.userId,
			role: projectMembers.role,
			archivedAt: projects.archivedAt,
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

	const rows = await (options.lock
		? baseQuery.for(options.lock, { of: [projects, projectMembers] })
		: baseQuery)

	const membership = rows[0]
	if (!membership) throw new ProjectNotFoundError()
	if (
		options.allowedProjectIds !== null &&
		options.allowedProjectIds !== undefined &&
		!options.allowedProjectIds.includes(projectId.toLowerCase())
	) {
		throw new ForbiddenError('API key is not scoped to this project')
	}
	if (options.requireUnarchived && membership.archivedAt !== null) {
		throw new ProjectArchivedError()
	}
	return membership
}
