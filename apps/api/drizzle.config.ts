import { defineConfig } from 'drizzle-kit'

const migrationDatabaseUrl = process.env.API_DATABASE_URL_UNPOOLED
if (!migrationDatabaseUrl) {
	throw new Error('Missing required environment variable: API_DATABASE_URL_UNPOOLED')
}

export default defineConfig({
	dialect: 'postgresql',
	schema: './src/db/schema/index.ts',
	out: './drizzle',
	dbCredentials: { url: migrationDatabaseUrl },
})
