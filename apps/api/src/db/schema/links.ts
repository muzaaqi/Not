import { sql } from 'drizzle-orm'
import { index, snakeCase, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { baseColumns } from './base'
import { notes } from './notes'
import { tasks } from './tasks'

/**
 * Many-to-many link between tasks and notes (backlinks come from this table).
 * Soft-deletable so unlinking and re-linking the same pair works cleanly.
 */
export const taskNoteLinks = snakeCase.table(
	'task_note_links',
	{
		...baseColumns,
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
	],
)
