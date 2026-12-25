import { sql } from 'drizzle-orm'
import { check, foreignKey, index, snakeCase, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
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
		taskId: uuid().notNull(),
		noteId: uuid().notNull(),
	},
	(table) => [
		foreignKey({
			name: 'task_note_links_task_same_project_fkey',
			columns: [table.taskId, table.projectId],
			foreignColumns: [tasks.id, tasks.projectId],
		}),
		foreignKey({
			name: 'task_note_links_note_same_project_fkey',
			columns: [table.noteId, table.projectId],
			foreignColumns: [notes.id, notes.projectId],
		}),
		uniqueIndex('task_note_links_active_unique')
			.on(table.taskId, table.noteId)
			.where(sql`${table.deletedAt} IS NULL`),
		index('task_note_links_note_idx').on(table.noteId).where(sql`${table.deletedAt} IS NULL`),
		index('task_note_links_project_idx').on(table.projectId).where(sql`${table.deletedAt} IS NULL`),
		check('task_note_links_version_positive', sql`${table.version} >= 1`),
	],
)
