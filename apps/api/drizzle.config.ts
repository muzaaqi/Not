import { defineConfig } from 'drizzle-kit'
import { validateApiConfig } from './src/utils/env'

export default defineConfig({
	dialect: 'postgresql',
	schema: './src/db/schema/index.ts',
	out: './drizzle',
	dbCredentials: { url: validateApiConfig(process.env).databaseUrl },
})
