import { defineConfig } from 'drizzle-kit'
import { validateApiConfig } from './src/utils/env'

const migrationDatabaseUrl =
	process.env.API_DATABASE_URL_UNPOOLED ?? validateApiConfig(process.env).databaseUrl

export default defineConfig({
	dialect: 'postgresql',
	schema: './src/db/schema/index.ts',
	out: './drizzle',
	dbCredentials: { url: migrationDatabaseUrl },
})
