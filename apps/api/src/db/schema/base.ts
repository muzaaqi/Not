import { integer, pgEnum, text, timestamp, uuid } from 'drizzle-orm/pg-core'
import { users } from './auth'

export const actor = pgEnum('actor', ['human', 'agent'])

export const memberRole = pgEnum('member_role', ['owner', 'editor', 'viewer'])

export const taskStatus = pgEnum('task_status', ['todo', 'doing', 'done'])

export const cardColor = pgEnum('card_color', ['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'])

export const baseColumns = {
	id: uuid().primaryKey().defaultRandom(),
	createdBy: actor().notNull().default('human'),
	createdByUserId: text()
		.notNull()
		.references(() => users.id),
	createdByApiKeyId: text(),
	createdByLabel: text(),
	createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	updatedAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	deletedAt: timestamp({ withTimezone: true }),
	version: integer().notNull().default(1),
}
