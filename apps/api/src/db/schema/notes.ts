import { sql } from 'drizzle-orm'
import { index, snakeCase, text, uuid } from 'drizzle-orm/pg-core'
import { baseColumns } from './base'
import { projects } from './projects'

export const notes = snakeCase.table(
	'notes',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		title: text().notNull(),
		bodyMarkdown: text().notNull().default(''),
	},
	(table) => [
		index('notes_project_recent_idx')
			.on(table.projectId, table.updatedAt)
			.where(sql`${table.deletedAt} IS NULL`),
	],
)
