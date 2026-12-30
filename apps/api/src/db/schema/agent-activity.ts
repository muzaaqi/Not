import { index, jsonb, pgEnum, snakeCase, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core'
import { users } from './auth'
import { projects } from './projects'

export const agentActivityActionEnum = pgEnum('agent_activity_action', [
	'create_project',
	'update_project',
	'delete_project',
	'create_task',
	'update_task',
	'move_task',
	'duplicate_task',
	'reorder_tasks',
	'delete_task',
	'create_note',
	'update_note',
	'append_to_note',
	'move_note',
	'restore_note_revision',
	'delete_note',
	'link_task_note',
	'unlink_task_note',
])

export const agentActivityEntityEnum = pgEnum('agent_activity_entity', ['project', 'task', 'note', 'link'])

export const agentActivityLog = snakeCase.table(
	'agent_activity_log',
	{
		id: uuid().primaryKey().defaultRandom(),
		userId: text()
			.notNull()
			.references(() => users.id),
		apiKeyId: text(),
		apiKeyLabel: text(),
		projectId: uuid()
			.notNull()
			.references(() => projects.id),
		entityType: agentActivityEntityEnum().notNull(),
		entityId: uuid().notNull(),
		action: agentActivityActionEnum().notNull(),
		beforeSnapshot: jsonb().$type<Record<string, unknown> | null>(),
		afterSnapshot: jsonb().$type<Record<string, unknown> | null>(),
		revertedAt: timestamp({ withTimezone: true }),
		createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	},
	(table) => [
		index('agent_activity_user_created_idx').on(table.userId, table.createdAt, table.id),
		index('agent_activity_project_created_idx').on(table.projectId, table.createdAt, table.id),
	],
)

export const mcpIdempotencyKeys = snakeCase.table(
	'mcp_idempotency_keys',
	{
		id: uuid().primaryKey().defaultRandom(),
		userId: text()
			.notNull()
			.references(() => users.id),
		apiKeyId: text().notNull(),
		idempotencyKey: text().notNull(),
		toolName: text().notNull(),
		requestHash: text().notNull(),
		responseJson: jsonb().$type<Record<string, unknown>>().notNull(),
		createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
		expiresAt: timestamp({ withTimezone: true }).notNull(),
	},
	(table) => [
		uniqueIndex('mcp_idempotency_unique_idx').on(
			table.userId,
			table.apiKeyId,
			table.toolName,
			table.idempotencyKey,
		),
		index('mcp_idempotency_expires_idx').on(table.expiresAt),
	],
)
