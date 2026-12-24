import { integer, pgEnum, text, timestamp, uuid } from 'drizzle-orm/pg-core'

/** Who created a record. Lets us audit what AI agents did through MCP. */
export const actor = pgEnum('actor', ['human', 'agent'])

/** Role of a user inside a project. In v1 every project has exactly one member: its owner. */
export const memberRole = pgEnum('member_role', ['owner', 'editor', 'viewer'])

/** Workflow state of a task on a project board. */
export const taskStatus = pgEnum('task_status', ['todo', 'doing', 'done'])

/** Shared fields on every record (AGENTS.md rule 9). */
export const baseColumns = {
	id: uuid().primaryKey().defaultRandom(),
	createdBy: actor().notNull().default('human'),
	// Nullable only until Better Auth is wired in (TASK.md, Phase 1).
	createdByUserId: text(),
	createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	updatedAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
	// Soft delete keeps the schema sync-friendly for a future sync engine.
	deletedAt: timestamp({ withTimezone: true }),
	// Increases on every change; updates send expected_version and a mismatch answers 409.
	version: integer().notNull().default(1),
}
