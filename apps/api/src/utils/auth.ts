import { apiKey } from '@better-auth/api-key'
import { drizzleAdapter } from '@better-auth/drizzle-adapter/relations-v2'
import { betterAuth } from 'better-auth'
import { bearer } from 'better-auth/plugins'
import { drizzle } from 'drizzle-orm/postgres-js'
import postgres from 'postgres'

const cliDatabase = drizzle({ client: postgres('postgres://placeholder:placeholder@localhost:5432/not_dev') })

export const auth = betterAuth({
	database: drizzleAdapter(cliDatabase, {
		provider: 'pg',
		usePlural: true,
	}),
	plugins: [bearer(), apiKey()],
	advanced: {
		database: {
			joins: true,
		},
	},
})
