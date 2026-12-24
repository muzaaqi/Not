import type { Db, DbProvider } from './client'

/**
 * Opens a database handle, runs the work, and always releases the handle.
 * Explicit instead of a framework hook: a scoped Elysia after-response hook leaked onto routes
 * registered by other plugins (the OpenAPI route) and crashed them.
 *
 * Used in: src/modules/*\/index.ts, future MCP tools
 * Imports from: src/db/client.ts
 */
export async function withDb<Result>(
	acquireDb: DbProvider,
	work: (db: Db) => Promise<Result>,
): Promise<Result> {
	const handle = await acquireDb()
	try {
		return await work(handle.db)
	} finally {
		await handle.release()
	}
}
