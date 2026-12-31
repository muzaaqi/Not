import { sql } from 'drizzle-orm'
import { check, index, pgEnum, snakeCase, text, timestamp, uniqueIndex } from 'drizzle-orm/pg-core'
import { users } from './auth'
import { baseColumns } from './base'

export const devicePlatform = pgEnum('device_platform', ['android'])

export const devicePushTokens = snakeCase.table(
	'device_push_tokens',
	{
		...baseColumns,
		userId: text()
			.notNull()
			.references(() => users.id),
		token: text().notNull(),
		platform: devicePlatform().notNull().default('android'),
		lastSeenAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	},
	(table) => [
		uniqueIndex('device_push_tokens_active_token_uidx')
			.on(table.token)
			.where(sql`${table.deletedAt} IS NULL`),
		index('device_push_tokens_user_active_idx')
			.on(table.userId, table.deletedAt)
			.where(sql`${table.deletedAt} IS NULL`),
		check('device_push_tokens_token_non_empty', sql`length(trim(${table.token})) > 0`),
		check('device_push_tokens_version_positive', sql`${table.version} >= 1`),
	],
)
