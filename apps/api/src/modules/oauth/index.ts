import { verifyOAuthQueryParams } from '@better-auth/oauth-provider'
import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { withDb } from '../../db/with-db'
import { type AuthProviderOptions, resolveActor, withAuthenticatedDb } from '../../middleware/auth'
import { createAuth } from '../../utils/auth'
import { RESOURCE_OAUTH_SCOPES } from '../../utils/oauth-scopes'
import { withSecurityHeaders } from '../../utils/security-headers'
import { buildOauthCsp, generateCspNonce } from './csp'
import {
	OAuthConnectionListResponseSchema,
	OAuthConnectionParamsSchema,
	OAuthConsentPreferencesBodySchema,
	OAuthConsentPreferencesResponseSchema,
	OAuthErrorResponseSchema,
	RevokeOAuthConnectionResponseSchema,
} from './model'
import { renderConsentPage, renderErrorPage, renderSignInPage } from './pages'
import { extractRedirectHost, OAuthConnectionsService } from './service'

function htmlResponse(html: string, nonce: string, status = 200): Response {
	const response = new Response(html, {
		status,
		headers: {
			'content-type': 'text/html; charset=utf-8',
			'content-security-policy': buildOauthCsp(nonce),
			'cache-control': 'no-store',
		},
	})
	return withSecurityHeaders(response)
}

function oauthNotConfiguredResponse(): Response {
	return withSecurityHeaders(
		new Response(JSON.stringify({ error: 'OAuth is not configured' }), {
			status: 503,
			headers: { 'content-type': 'application/json' },
		}),
	)
}

function discoveryJsonResponse(payload: unknown): Response {
	const response = new Response(JSON.stringify(payload), {
		status: 200,
		headers: {
			'content-type': 'application/json',
			'access-control-allow-origin': '*',
			'access-control-allow-methods': 'GET, OPTIONS',
			'cache-control': 'public, max-age=300',
		},
	})
	return withSecurityHeaders(response)
}

function discoveryPreflightResponse(): Response {
	const response = new Response(null, {
		status: 204,
		headers: {
			'access-control-allow-origin': '*',
			'access-control-allow-methods': 'GET, OPTIONS',
			'access-control-allow-headers': 'Content-Type, Authorization, MCP-Protocol-Version',
		},
	})
	return withSecurityHeaders(response)
}

function buildProtectedResourceMetadata(baseUrl: string) {
	const normalizedBaseUrl = baseUrl.replace(/\/+$/, '')
	return {
		resource: `${normalizedBaseUrl}/mcp`,
		authorization_servers: [`${normalizedBaseUrl}/api/auth`],
		scopes_supported: [...RESOURCE_OAUTH_SCOPES],
		bearer_methods_supported: ['header'],
	}
}

export function oauthModule(acquireDb: DbProvider, options: AuthProviderOptions = {}) {
	const getAllowedOrigins = (): string[] => options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	const resolveAuthConfig = async () => options.authConfig ?? (await options.getAuthConfig?.())

	const handleProtectedResource = async (): Promise<Response> => {
		const authConfig = await resolveAuthConfig()
		if (!authConfig) {
			return oauthNotConfiguredResponse()
		}
		return discoveryJsonResponse(buildProtectedResourceMetadata(authConfig.baseUrl))
	}

	const handleAuthorizationServerMetadata = async (): Promise<Response> => {
		const authConfig = await resolveAuthConfig()
		if (!authConfig) {
			return oauthNotConfiguredResponse()
		}
		const metadata = await withDb(acquireDb, (db) =>
			createAuth(db, authConfig, getAllowedOrigins()).api.getOAuthServerConfig(),
		)
		return discoveryJsonResponse(metadata)
	}

	return new Elysia()
		.options('/.well-known/oauth-authorization-server', () => discoveryPreflightResponse())
		.get('/.well-known/oauth-authorization-server', handleAuthorizationServerMetadata)
		.options('/.well-known/oauth-authorization-server/api/auth', () => discoveryPreflightResponse())
		.get('/.well-known/oauth-authorization-server/api/auth', handleAuthorizationServerMetadata)
		.options('/.well-known/oauth-protected-resource', () => discoveryPreflightResponse())
		.get('/.well-known/oauth-protected-resource', handleProtectedResource)
		.options('/.well-known/oauth-protected-resource/mcp', () => discoveryPreflightResponse())
		.get('/.well-known/oauth-protected-resource/mcp', handleProtectedResource)
		.get('/oauth/sign-in', async ({ request }) => {
			const nonce = generateCspNonce()
			const url = new URL(request.url)
			const oauthQuery = url.searchParams.get('oauth_query') ?? (url.search ? url.search.slice(1) : '')
			return htmlResponse(renderSignInPage({ nonce, oauthQuery }), nonce)
		})
		.get('/oauth/consent', async ({ request }) => {
			const nonce = generateCspNonce()
			const authConfig = await resolveAuthConfig()
			if (!authConfig) {
				return htmlResponse(
					renderErrorPage({ nonce, message: 'OAuth is not configured on this server.' }),
					nonce,
					503,
				)
			}
			const url = new URL(request.url)
			const oauthQuery = url.searchParams.get('oauth_query') ?? (url.search ? url.search.slice(1) : '')

			const actor = await withDb(acquireDb, (db) =>
				options.resolveActorOverride
					? options.resolveActorOverride(db, request.headers)
					: resolveActor(db, request.headers, authConfig, getAllowedOrigins(), {
							allowBearerSession: false,
						}),
			)
			if (actor?.kind !== 'human') {
				const signInUrl = oauthQuery
					? `/oauth/sign-in?oauth_query=${encodeURIComponent(oauthQuery)}`
					: '/oauth/sign-in'
				return withSecurityHeaders(
					new Response(null, {
						status: 302,
						headers: { location: signInUrl },
					}),
				)
			}

			if (!oauthQuery || !(await verifyOAuthQueryParams(oauthQuery, authConfig.secret))) {
				return htmlResponse(renderErrorPage({ nonce, message: 'Invalid authorization request.' }), nonce, 400)
			}

			const signedParams = new URLSearchParams(oauthQuery)
			const clientId = signedParams.get('client_id') ?? ''
			const scopeParam = signedParams.get('scope') ?? ''
			const scopes = scopeParam
				.split(/\s+/)
				.map((value) => value.trim())
				.filter((value) => value.length > 0)

			const [clientRow, projects] = await withDb(acquireDb, async (db) => {
				const client = clientId ? await OAuthConnectionsService.getClientForConsent(db, clientId) : null
				const userProjects = await OAuthConnectionsService.listUserProjects(db, actor.userId)
				return [client, userProjects] as const
			})

			const clientName = clientRow?.name ?? (clientId || 'Unknown application')
			const redirectHost = extractRedirectHost(
				signedParams.get('redirect_uri') ?? clientRow?.redirectUris?.[0],
				'unknown host',
			)
			return htmlResponse(
				renderConsentPage({
					nonce,
					clientName,
					redirectHost,
					scopes,
					oauthQuery,
					projects,
				}),
				nonce,
			)
		})
		.post(
			'/oauth/consent/preferences',
			{
				body: OAuthConsentPreferencesBodySchema,
				response: {
					200: OAuthConsentPreferencesResponseSchema,
					400: OAuthErrorResponseSchema,
					401: OAuthErrorResponseSchema,
					403: OAuthErrorResponseSchema,
				},
			},
			async ({ body, request, set }) => {
				const authConfig = await resolveAuthConfig()
				if (!authConfig) {
					set.status = 503
					return { error: 'OAuth is not configured' }
				}
				if (!(await verifyOAuthQueryParams(body.oauth_query, authConfig.secret))) {
					set.status = 400
					return { error: 'Invalid authorization request' }
				}
				const signedParams = new URLSearchParams(body.oauth_query)
				const clientId = signedParams.get('client_id') ?? ''
				const requestedScopes = (signedParams.get('scope') ?? '')
					.split(/\s+/)
					.map((value) => value.trim())
					.filter((value) => value.length > 0)
				if (!clientId) {
					set.status = 400
					return { error: 'Invalid authorization request' }
				}
				return withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) =>
						OAuthConnectionsService.saveConsentPreferences(db, {
							userId: actor.userId,
							clientId,
							requestedScopes,
							permission: body.permission,
							projectIds: body.project_ids,
						}),
					{ requireHuman: true },
				)
			},
		)
		.get(
			'/oauth/connections',
			{
				response: {
					200: OAuthConnectionListResponseSchema,
					401: OAuthErrorResponseSchema,
					403: OAuthErrorResponseSchema,
				},
			},
			({ request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => ({
						data: await OAuthConnectionsService.list(db, actor.userId),
					}),
					{ requireHuman: true },
				),
		)
		.delete(
			'/oauth/connections/:clientId',
			{
				params: OAuthConnectionParamsSchema,
				response: {
					200: RevokeOAuthConnectionResponseSchema,
					401: OAuthErrorResponseSchema,
					403: OAuthErrorResponseSchema,
					404: OAuthErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => OAuthConnectionsService.revoke(db, actor.userId, params.clientId),
					{ requireHuman: true },
				),
		)
}
