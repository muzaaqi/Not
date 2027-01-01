import { apiKey } from '@better-auth/api-key'
import { drizzleAdapter } from '@better-auth/drizzle-adapter/relations-v2'
import { mcp } from '@better-auth/mcp'
import { betterAuth } from 'better-auth'
import { APIError, createAuthMiddleware } from 'better-auth/api'
import { bearer, jwt } from 'better-auth/plugins'
import type { Db } from '../db/client'
import { accounts, apikeys, rateLimits, sessions, users, verifications } from '../db/schema/auth'
import {
	jwks,
	oauthAccessTokens,
	oauthClientAssertions,
	oauthClientResources,
	oauthClients,
	oauthConsents,
	oauthRefreshTokens,
	oauthResources,
} from '../db/schema/oauth'
import { ensureInboxProject } from '../modules/projects/inbox'
import type { AuthConfig } from './env'

const DEFAULT_API_KEY_EXPIRATION_SECONDS = 60 * 60 * 24 * 90
const API_KEY_PREFIX = 'not_'
const OAUTH_SCOPES = ['openid', 'profile', 'offline_access', 'not:read', 'not:write']

const authSchema = {
	users,
	sessions,
	accounts,
	verifications,
	apikeys,
	rateLimits,
	jwks,
	jwkss: jwks,
	oauthClients,
	oauthResources,
	oauthClientResources,
	oauthRefreshTokens,
	oauthAccessTokens,
	oauthConsents,
	oauthClientAssertions,
}

export function createAuth(db: Db, config: AuthConfig, trustedOrigins: string[] = []) {
	const resourceUrl = `${config.baseUrl.replace(/\/+$/, '')}/mcp`
	return betterAuth({
		secret: config.secret,
		baseURL: config.baseUrl,
		trustedOrigins,
		disabledPaths: ['/token'],
		database: drizzleAdapter(db, {
			provider: 'pg',
			usePlural: true,
			schema: authSchema,
		}),
		advanced: {
			ipAddress: {
				ipAddressHeaders: ['cf-connecting-ip'],
			},
		},
		rateLimit: {
			storage: 'database',
			modelName: 'rateLimit',
			customRules: {
				'/api-key/create': {
					window: 60,
					max: 5,
				},
			},
		},
		socialProviders: {
			google: {
				clientId: config.googleClientId,
				clientSecret: config.googleClientSecret,
			},
		},
		plugins: [
			bearer(),
			jwt({
				disableSettingJwtHeader: true,
			}),
			mcp({
				loginPage: '/oauth/sign-in',
				consentPage: '/oauth/consent',
				resource: resourceUrl,
				scopes: OAUTH_SCOPES,
				allowDynamicClientRegistration: true,
				allowUnauthenticatedClientRegistration: true,
			}),
			apiKey({
				defaultPrefix: API_KEY_PREFIX,
				requireName: true,
				maximumNameLength: 120,
				enableMetadata: true,
				rateLimit: {
					enabled: true,
					timeWindow: 60_000,
					maxRequests: 120,
				},
				keyExpiration: {
					defaultExpiresIn: DEFAULT_API_KEY_EXPIRATION_SECONDS,
					maxExpiresIn: 365,
				},
				permissions: {
					defaultPermissions: {
						projects: ['read'],
						tasks: ['read'],
						notes: ['read'],
					},
				},
			}),
		],
		hooks: {
			before: createAuthMiddleware(async (context) => {
				if (context.path === '/api-key/update' && context.body?.expiresIn === null) {
					throw new APIError('BAD_REQUEST', {
						message: 'API key expiration cannot be removed',
					})
				}
				const isClientHttpRequest = Boolean(context.request || context.headers)
				if (
					isClientHttpRequest &&
					(context.path === '/api-key/create' || context.path === '/api-key/update') &&
					context.body?.metadata !== undefined
				) {
					throw new APIError('BAD_REQUEST', {
						message: 'API key metadata cannot be modified directly',
					})
				}
				if (
					context.path === '/api-key/create' &&
					context.body?.prefix !== undefined &&
					context.body.prefix !== API_KEY_PREFIX
				) {
					throw new APIError('BAD_REQUEST', {
						message: 'API key prefix must be not_',
					})
				}
			}),
		},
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
