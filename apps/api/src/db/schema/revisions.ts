import { sql } from 'drizzle-orm'
import { check, index, integer, snakeCase, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { users } from './auth'
import { actor } from './base'
import { notes } from './notes'

export const noteRevisions = snakeCase.table(
	'note_revisions',
	{
		id: uuid().primaryKey().defaultRandom(),
		noteId: uuid()
			.notNull()
			.references(() => notes.id),
		revisionNumber: integer().notNull(),
		title: text().notNull(),
		bodyMarkdown: text().notNull(),
		createdBy: actor().notNull().default('human'),
		createdByUserId: text()
			.notNull()
			.references(() => users.id),
		createdByApiKeyId: text(),
		createdByLabel: text(),
		createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	},
	(table) => [
		uniqueIndex('note_revisions_note_rev_unique').on(table.noteId, table.revisionNumber),
		index('note_revisions_note_created_idx').on(table.noteId, table.createdAt),
		check('note_revisions_number_positive', sql`${table.revisionNumber} >= 1`),
	],
)
