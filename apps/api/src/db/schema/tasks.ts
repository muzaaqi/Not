import { sql } from 'drizzle-orm'
import { check, foreignKey, index, integer, snakeCase, text, unique, uuid } from 'drizzle-orm/pg-core'
import { baseColumns, cardColor, taskStatus } from './base'
import { projects } from './projects'

export const tasks = snakeCase.table(
	'tasks',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		parentId: uuid(),
		title: text().notNull(),
		status: taskStatus().notNull().default('todo'),
		description: text().notNull().default(''),
		color: cardColor(),
		position: integer().notNull().default(0),
	},
	(table) => [
		unique('tasks_id_project_unique').on(table.id, table.projectId),
		foreignKey({
			name: 'tasks_parent_same_project_fkey',
			columns: [table.parentId, table.projectId],
			foreignColumns: [table.id, table.projectId],
		}).onUpdate('cascade'),
		index('tasks_board_idx')
			.on(table.projectId, table.status, table.position)
			.where(sql`${table.deletedAt} IS NULL`),
		index('tasks_parent_idx').on(table.parentId).where(sql`${table.deletedAt} IS NULL`),
		index('tasks_active_idx')
			.on(table.projectId, table.updatedAt)
			.where(sql`${table.status} = 'doing' AND ${table.deletedAt} IS NULL`),
		index('tasks_title_trgm_idx')
			.using('gin', sql`${table.title} gin_trgm_ops`)
			.where(sql`${table.deletedAt} IS NULL`),
		index('tasks_description_trgm_idx')
			.using('gin', sql`${table.description} gin_trgm_ops`)
			.where(sql`${table.deletedAt} IS NULL`),
		check('tasks_no_self_parent', sql`${table.parentId} IS DISTINCT FROM ${table.id}`),
		check('tasks_title_non_empty', sql`length(trim(${table.title})) > 0`),
		check('tasks_position_non_negative', sql`${table.position} >= 0`),
		check('tasks_version_positive', sql`${table.version} >= 1`),
	],
)
