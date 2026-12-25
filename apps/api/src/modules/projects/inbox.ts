import { and, eq, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'

const UNIQUE_VIOLATION_CODE = '23505'

function isUniqueViolation(error: unknown): boolean {
	if (typeof error !== 'object' || error === null) return false
	if ('code' in error && error.code === UNIQUE_VIOLATION_CODE) return true
	if ('cause' in error) return isUniqueViolation(error.cause)
	return false
}

export async function ensureInboxProject(db: Db, userId: string): Promise<void> {
	try {
		await db.transaction(async (transaction) => {
			const existing = await transaction
				.select({ id: projects.id })
				.from(projects)
				.where(
					and(eq(projects.createdByUserId, userId), eq(projects.isInbox, true), isNull(projects.deletedAt)),
				)
				.limit(1)

			if (existing.length > 0) return

			const [inbox] = await transaction
				.insert(projects)
				.values({
					name: 'General',
					isInbox: true,
					createdBy: 'human',
					createdByUserId: userId,
				})
				.returning({ id: projects.id })

			if (!inbox) throw new Error('Failed to create General project')

			await transaction.insert(projectMembers).values({
				projectId: inbox.id,
				userId,
				role: 'owner',
				createdBy: 'human',
				createdByUserId: userId,
			})
		})
	} catch (error) {
		if (isUniqueViolation(error)) return
		throw error
	}
}
