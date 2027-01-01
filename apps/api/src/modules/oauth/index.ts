import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { withDb } from '../../db/with-db'
import type { AuthProviderOptions } from '../../middleware/auth'
import { createAuth } from '../../utils/auth'
import { withSecurityHeaders } from '../../utils/security-headers'

const DISCOVERY_SCOPES = ['not:read', 'not:write']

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
}
