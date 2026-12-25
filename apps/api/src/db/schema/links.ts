import { sql } from 'drizzle-orm'
import { check, index, snakeCase, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { baseColumns } from './base'
import { notes } from './notes'
import { projects } from './projects'
import { tasks } from './tasks'

export const taskNoteLinks = snakeCase.table(
	'task_note_links',
	{
		...baseColumns,
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		taskId: uuid()
			.notNull()
			.references(() => tasks.id),
		noteId: uuid()
			.notNull()
			.references(() => notes.id),
	},
	(table) => [
		uniqueIndex('task_note_links_active_unique')
			.on(table.taskId, table.noteId)
			.where(sql`${table.deletedAt} IS NULL`),
		index('task_note_links_note_idx').on(table.noteId).where(sql`${table.deletedAt} IS NULL`),
		index('task_note_links_project_idx').on(table.projectId).where(sql`${table.deletedAt} IS NULL`),
		check('task_note_links_version_positive', sql`${table.version} >= 1`),
	],
)
