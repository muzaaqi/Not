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
import { ALL_OAUTH_SCOPES } from './oauth-scopes'

const DEFAULT_API_KEY_EXPIRATION_SECONDS = 60 * 60 * 24 * 90
const API_KEY_PREFIX = 'not_'
const LOOPBACK_HOSTS = new Set(['localhost', '127.0.0.1', '[::1]'])
const MAX_OAUTH_CLIENT_NAME_LENGTH = 120

const ALLOWED_TOKEN_ENDPOINT_AUTH_METHODS = new Set([
	'none',
	'client_secret_basic',
	'client_secret_post',
])

export function isAllowedRedirectUri(uri: string): boolean {
	if (typeof uri !== 'string' || uri.trim().length === 0) {
		return false
	}
	let parsed: URL
	try {
		parsed = new URL(uri)
	} catch {
		return false
	}
	if (parsed.hash.length > 0 || parsed.username.length > 0 || parsed.password.length > 0) {
		return false
	}
	if (parsed.protocol === 'https:') {
		return parsed.hostname.length > 0
	}
	if (parsed.protocol === 'http:') {
		return LOOPBACK_HOSTS.has(parsed.hostname.toLowerCase())
	}
	return false
}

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
				'/oauth2/register': {
					window: 60,
					max: 5,
				},
				'/oauth2/token': {
					window: 60,
					max: 30,
				},
				'/oauth2/authorize': {
					window: 60,
					max: 30,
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
				scopes: ALL_OAUTH_SCOPES,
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
				if (context.path === '/oauth2/register') {
					const redirectUris = context.body?.redirect_uris
					if (
						!Array.isArray(redirectUris) ||
						redirectUris.length === 0 ||
						redirectUris.some((uri) => typeof uri !== 'string' || !isAllowedRedirectUri(uri))
					) {
						throw new APIError('BAD_REQUEST', {
							message: 'Invalid redirect_uris',
						})
					}
					const authMethod = context.body?.token_endpoint_auth_method
					if (
						authMethod !== undefined &&
						(typeof authMethod !== 'string' || !ALLOWED_TOKEN_ENDPOINT_AUTH_METHODS.has(authMethod))
					) {
						throw new APIError('BAD_REQUEST', {
							message: 'Unsupported token_endpoint_auth_method',
						})
					}
					const clientName = context.body?.client_name
					if (typeof clientName === 'string') {
						const trimmed = clientName.trim()
						if (trimmed.length > MAX_OAUTH_CLIENT_NAME_LENGTH) {
							throw new APIError('BAD_REQUEST', {
								message: 'client_name must be 120 characters or fewer',
							})
						}
						context.body.client_name = trimmed
					}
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
