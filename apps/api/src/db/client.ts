import { drizzle, type PostgresJsDatabase } from 'drizzle-orm/postgres-js'
import postgres from 'postgres'

export type Db = PostgresJsDatabase
export type DbHandle = { db: Db; release: () => Promise<void> }
export type DbProvider = () => Promise<DbHandle>

/** Long-lived connection pool. Use on Bun and Docker. */
export function pooledProvider(connectionString: string): DbProvider {
	const sql = postgres(connectionString, { max: 10 })
	const db = drizzle({ client: sql })
	return async () => ({ db, release: async () => {} })
}

/** One client per request. Use on Cloudflare Workers (via Hyperdrive). */
export function perRequestProvider(getConnectionString: () => Promise<string>): DbProvider {
	return async () => {
		// Hyperdrive does the real pooling, so keep this small (Workers limit concurrent connections).
		const sql = postgres(await getConnectionString(), { max: 5 })
		return { db: drizzle({ client: sql }), release: () => sql.end() }
	}
}
