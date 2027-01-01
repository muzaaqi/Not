import { sql } from 'drizzle-orm'
import {
	boolean,
	check,
	index,
	snakeCase,
	text,
	timestamp,
	unique,
	uniqueIndex,
	uuid,
} from 'drizzle-orm/pg-core'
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
		isContext: boolean().notNull().default(false),
	},
	(table) => [
		unique('notes_id_project_unique').on(table.id, table.projectId),
		uniqueIndex('notes_one_context_per_project')
			.on(table.projectId)
			.where(sql`${table.isContext} AND ${table.deletedAt} IS NULL`),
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
