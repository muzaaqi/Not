import { sql } from 'drizzle-orm'
import { boolean, index, snakeCase, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { baseColumns, memberRole } from './base'

export const projects = snakeCase.table(
	'projects',
	{
		...baseColumns,
		name: text().notNull(),
		icon: text(),
		isInbox: boolean().notNull().default(false),
		archivedAt: timestamp({ withTimezone: true }),
	},
	(table) => [
		uniqueIndex('projects_one_inbox_per_user')
			.on(table.createdByUserId)
			.where(sql`${table.isInbox} AND ${table.deletedAt} IS NULL`),
	],
)

/**
 * Connects a user to a project with a role (AGENTS.md rule 3).
 * Soft-deletable so removing and re-adding a member does not violate uniqueness.
 */
export const projectMembers = snakeCase.table(
	'project_members',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		userId: text().notNull(),
		role: memberRole().notNull().default('owner'),
	},
	(table) => [
		uniqueIndex('project_members_active_unique')
			.on(table.projectId, table.userId)
			.where(sql`${table.deletedAt} IS NULL`),
		index('project_members_user_idx').on(table.userId).where(sql`${table.deletedAt} IS NULL`),
	],
)
