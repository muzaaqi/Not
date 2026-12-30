import { sql } from 'drizzle-orm'
import { check, index, snakeCase, text, timestamp, unique, uuid } from 'drizzle-orm/pg-core'
import { baseColumns, cardColor } from './base'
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
		color: cardColor(),
		pinnedAt: timestamp({ withTimezone: true }),
	},
	(table) => [
		unique('notes_id_project_unique').on(table.id, table.projectId),
		index('notes_project_recent_idx')
			.on(table.projectId, table.updatedAt)
			.where(sql`${table.deletedAt} IS NULL`),
		index('notes_global_recent_idx').on(table.updatedAt).where(sql`${table.deletedAt} IS NULL`),
		index('notes_title_trgm_idx')
			.using('gin', sql`${table.title} gin_trgm_ops`)
			.where(sql`${table.deletedAt} IS NULL`),
		index('notes_body_trgm_idx')
			.using('gin', sql`${table.bodyMarkdown} gin_trgm_ops`)
			.where(sql`${table.deletedAt} IS NULL`),
		check('notes_title_non_empty', sql`length(trim(${table.title})) > 0`),
		check('notes_version_positive', sql`${table.version} >= 1`),
	],
)
