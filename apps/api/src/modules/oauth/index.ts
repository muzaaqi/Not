import { verifyOAuthQueryParams } from '@better-auth/oauth-provider'
import { eq } from 'drizzle-orm'
import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { oauthClients } from '../../db/schema/oauth'
import { withDb } from '../../db/with-db'
import { type AuthProviderOptions, resolveActor, withAuthenticatedDb } from '../../middleware/auth'
import { createAuth } from '../../utils/auth'
import { withSecurityHeaders } from '../../utils/security-headers'
import { buildOauthCsp, generateCspNonce } from './csp'
import {
	OAuthConnectionListResponseSchema,
	OAuthConnectionParamsSchema,
	OAuthErrorResponseSchema,
	RevokeOAuthConnectionResponseSchema,
} from './model'
import { renderConsentPage, renderErrorPage, renderSignInPage } from './pages'
import { OAuthConnectionsService } from './service'

const DISCOVERY_SCOPES = ['not:read', 'not:write']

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

function extractRedirectHost(redirectUri: string | null): string {
	if (!redirectUri) return 'unknown host'
	try {
		return new URL(redirectUri).host || 'unknown host'
	} catch {
		return 'unknown host'
	}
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
		scopes_supported: DISCOVERY_SCOPES,
		bearer_methods_supported: ['header'],
	}
}

export function oauthModule(acquireDb: DbProvider, options: AuthProviderOptions = {}) {
	const getAllowedOrigins = (): string[] => options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	const resolveAuthConfig = async () => options.authConfig ?? (await options.getAuthConfig?.())

	const handleProtectedResource = async (): Promise<Response> => {
		const authConfig = await resolveAuthConfig()
		if (!authConfig) {
			return withSecurityHeaders(
				new Response(JSON.stringify({ error: 'OAuth is not configured' }), {
					status: 503,
					headers: { 'content-type': 'application/json' },
				}),
			)
		}
		return discoveryJsonResponse(buildProtectedResourceMetadata(authConfig.baseUrl))
	}

	const handleAuthorizationServerMetadata = async (): Promise<Response> => {
		const authConfig = await resolveAuthConfig()
		if (!authConfig) {
			return withSecurityHeaders(
				new Response(JSON.stringify({ error: 'OAuth is not configured' }), {
					status: 503,
					headers: { 'content-type': 'application/json' },
				}),
			)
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
			const oauthQuery = url.searchParams.get('oauth_query') ?? ''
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
			const oauthQuery = url.searchParams.get('oauth_query') ?? ''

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

			const clientId = url.searchParams.get('client_id') ?? ''
			const scopeParam = url.searchParams.get('scope') ?? ''
			const scopes = scopeParam
				.split(/\s+/)
				.map((value) => value.trim())
				.filter((value) => value.length > 0)

			const clientRow = clientId
				? await withDb(acquireDb, async (db) => {
						const [row] = await db
							.select({ name: oauthClients.name, redirectUris: oauthClients.redirectUris })
							.from(oauthClients)
							.where(eq(oauthClients.clientId, clientId))
							.limit(1)
						return row ?? null
					})
				: null

			const clientName = clientRow?.name ?? (clientId || 'Unknown application')
			const redirectHost = extractRedirectHost(
				url.searchParams.get('redirect_uri') ?? clientRow?.redirectUris?.[0] ?? null,
			)
			return htmlResponse(
				renderConsentPage({
					nonce,
					clientName,
					redirectHost,
					scopes,
					oauthQuery,
				}),
				nonce,
			)
		})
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
