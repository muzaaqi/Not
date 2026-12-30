import { sql } from 'drizzle-orm'
import { boolean, check, index, snakeCase, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { users } from './auth'
import { baseColumns, cardColor, memberRole } from './base'

export const projects = snakeCase.table(
	'projects',
	{
		...baseColumns,
		name: text().notNull(),
		icon: text(),
		color: cardColor(),
		isInbox: boolean().notNull().default(false),
		pinnedAt: timestamp({ withTimezone: true }),
		archivedAt: timestamp({ withTimezone: true }),
	},
	(table) => [
		uniqueIndex('projects_one_inbox_per_user')
			.on(table.createdByUserId)
			.where(sql`${table.isInbox} AND ${table.deletedAt} IS NULL`),
		check('projects_name_non_empty', sql`length(trim(${table.name})) > 0`),
		check('projects_version_positive', sql`${table.version} >= 1`),
	],
)

export const projectMembers = snakeCase.table(
	'project_members',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		userId: text()
			.notNull()
			.references(() => users.id),
		role: memberRole().notNull().default('owner'),
	},
	(table) => [
		uniqueIndex('project_members_active_unique')
			.on(table.projectId, table.userId)
			.where(sql`${table.deletedAt} IS NULL`),
		index('project_members_user_idx').on(table.userId).where(sql`${table.deletedAt} IS NULL`),
		check('project_members_version_positive', sql`${table.version} >= 1`),
	],
)
