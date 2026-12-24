import { sql } from 'drizzle-orm'
import { type AnyPgColumn, index, integer, snakeCase, text, uuid } from 'drizzle-orm/pg-core'
import { baseColumns, taskStatus } from './base'
import { projects } from './projects'

export const tasks = snakeCase.table(
	'tasks',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		parentId: uuid().references((): AnyPgColumn => tasks.id),
		title: text().notNull(),
		status: taskStatus().notNull().default('todo'),
		description: text().notNull().default(''),
		position: integer().notNull().default(0),
	},
	(table) => [
		index('tasks_board_idx')
			.on(table.projectId, table.status, table.position)
			.where(sql`${table.deletedAt} IS NULL`),
		index('tasks_parent_idx').on(table.parentId).where(sql`${table.deletedAt} IS NULL`),
	],
)
