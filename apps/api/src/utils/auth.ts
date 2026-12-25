import { apiKey } from '@better-auth/api-key'
import { drizzleAdapter } from '@better-auth/drizzle-adapter/relations-v2'
import { betterAuth } from 'better-auth'
import { bearer } from 'better-auth/plugins'
import type { Db } from '../db/client'
import { accounts, apikeys, sessions, users, verifications } from '../db/schema/auth'
import { ensureInboxProject } from '../modules/projects/inbox'
import type { AuthConfig } from './env'

const authSchema = {
	users,
	sessions,
	accounts,
	verifications,
	apikeys,
}

export function createAuth(db: Db, config: AuthConfig, trustedOrigins: string[] = []) {
	return betterAuth({
		secret: config.secret,
		baseURL: config.baseUrl,
		trustedOrigins,
		database: drizzleAdapter(db, {
			provider: 'pg',
			usePlural: true,
			schema: authSchema,
		}),
		socialProviders: {
			google: {
				clientId: config.googleClientId,
				clientSecret: config.googleClientSecret,
			},
		},
		plugins: [bearer(), apiKey()],
		databaseHooks: {
			user: {
				create: {
					after: async (user) => {
						await ensureInboxProject(db, user.id)
					},
				},
			},
		},
	})
}
