import { describe, expect, it } from 'bun:test'
import { createHmac } from 'node:crypto'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import { buildOauthCsp, escapeHtml } from '../../src/modules/oauth/csp'
import { renderConsentPage, renderErrorPage, renderSignInPage } from '../../src/modules/oauth/pages'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'https://api.not.muzone.my.id',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

function signOAuthQuery(params: Record<string, string>, secret: string): string {
	const searchParams = new URLSearchParams({
		...params,
		exp: String(Math.floor(Date.now() / 1000) + 300),
	})
	searchParams.sort()
	const unsigned = searchParams.toString()
	const signature = createHmac('sha256', secret).update(unsigned).digest('base64url')
	return `${unsigned}&sig=${encodeURIComponent(signature)}`
}

function makeDummyDbProvider(): DbProvider {
	const db = {
		select: () => ({
			from: () => ({
				where: () => ({
					limit: async () => [],
				}),
				innerJoin: () => ({
					where: () => ({
						orderBy: async () => [],
					}),
				}),
			}),
		}),
	} as unknown as Db
	return async () => ({
		db,
		release: async () => {},
	})
}

describe('OAuth discovery endpoints', () => {
	it('serves /.well-known/oauth-authorization-server with S256 and required endpoints', async () => {
		const app = createApp(makeDummyDbProvider(), { authConfig: dummyAuthConfig })
		const response = await app.handle(
			new Request('https://api.not.muzone.my.id/.well-known/oauth-authorization-server'),
		)

		expect(response.status).toBe(200)
		expect(response.headers.get('access-control-allow-origin')).toBe('*')
		expect(response.headers.get('x-content-type-options')).toBe('nosniff')
		const body = (await response.json()) as Record<string, unknown>
		expect(body.issuer).toBe('https://api.not.muzone.my.id/api/auth')
		expect(typeof body.authorization_endpoint).toBe('string')
		expect(typeof body.token_endpoint).toBe('string')
		expect(typeof body.registration_endpoint).toBe('string')
		expect(body.code_challenge_methods_supported).toContain('S256')
	})

	it('serves /.well-known/oauth-protected-resource and /mcp path variant', async () => {
		const app = createApp(makeDummyDbProvider(), { authConfig: dummyAuthConfig })
		for (const path of [
			'/.well-known/oauth-protected-resource',
			'/.well-known/oauth-protected-resource/mcp',
		]) {
			const response = await app.handle(new Request(`https://api.not.muzone.my.id${path}`))
			expect(response.status).toBe(200)
			expect(response.headers.get('access-control-allow-origin')).toBe('*')
			const body = (await response.json()) as Record<string, unknown>
			expect(body.resource).toBe('https://api.not.muzone.my.id/mcp')
			expect(body.authorization_servers).toEqual(['https://api.not.muzone.my.id/api/auth'])
		}
	})
})

describe('OAuth CSP and HTML pages', () => {
	it('builds strict nonce-based CSP and escapes HTML special characters', () => {
		expect(buildOauthCsp('abc123')).toBe(
			"default-src 'none'; script-src 'nonce-abc123'; style-src 'nonce-abc123'; connect-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
		)
		expect(escapeHtml('<img src=x onerror="alert(1)"> & \'test\'')).toBe(
			'&lt;img src=x onerror=&quot;alert(1)&quot;&gt; &amp; &#39;test&#39;',
		)
	})

	it('escapes hostile client names and omits inline event handlers in rendered pages', () => {
		const html = renderConsentPage({
			nonce: 'nonce-1',
			clientName: '<img src=x onerror=alert(1)>',
			redirectHost: 'claude.ai',
			scopes: ['not:read', 'not:write'],
			oauthQuery: 'signed-query',
		})
		expect(html).not.toContain('<img src=x onerror=alert(1)>')
		expect(html).toContain('&lt;img src=x onerror=alert(1)&gt;')
		expect(html).toContain('claude.ai')
		expect(html).toContain('Read your projects, tasks, and notes')
		expect(html).toContain('Create and edit projects, tasks, and notes')
		expect(html).toContain('nonce="nonce-1"')

		const cleanConsentHtml = renderConsentPage({
			nonce: 'nonce-1',
			clientName: 'Claude',
			redirectHost: 'claude.ai',
			scopes: ['not:read'],
			oauthQuery: 'signed-query',
		})
		expect(cleanConsentHtml).not.toMatch(/\son[a-z]+=/i)
		expect(cleanConsentHtml).toContain("denyButton.addEventListener('click',()=>submit(false))")
		expect(cleanConsentHtml).toContain("allowButton.addEventListener('click',()=>submit(true))")
		expect(cleanConsentHtml).toContain('Permission level')
		expect(cleanConsentHtml).not.toContain('type="radio" name="permission"')

		const writeConsentHtml = renderConsentPage({
			nonce: 'nonce-1',
			clientName: 'Claude',
			redirectHost: 'claude.ai',
			scopes: ['not:read', 'not:write'],
			oauthQuery: 'signed-query',
			projects: [{ id: '00000000-0000-0000-0000-000000000001', name: '<script>Project</script>' }],
		})
		expect(writeConsentHtml).toContain('name="permission" value="read_only" checked')
		expect(writeConsentHtml).toContain('name="permission" value="read_write"')
		expect(writeConsentHtml).toContain('All projects')
		expect(writeConsentHtml).toContain('Selected projects')
		expect(writeConsentHtml).not.toContain('<script>Project</script>')
		expect(writeConsentHtml).toContain('&lt;script&gt;Project&lt;/script&gt;')

		const signInHtml = renderSignInPage({ nonce: 'nonce-2', oauthQuery: 'signed-query' })
		expect(signInHtml).toContain('Continue with Google')
		expect(signInHtml).toContain('nonce="nonce-2"')
		expect(signInHtml).not.toMatch(/\son[a-z]+=/i)

		const errorHtml = renderErrorPage({ nonce: 'nonce-3', message: 'Invalid authorization request' })
		expect(errorHtml).toContain('Invalid authorization request')
	})

	it('serves /oauth/sign-in with fresh nonce CSP and X-Frame-Options DENY', async () => {
		const app = createApp(makeDummyDbProvider(), { authConfig: dummyAuthConfig })
		const first = await app.handle(new Request('https://api.not.muzone.my.id/oauth/sign-in?oauth_query=abc'))
		const second = await app.handle(new Request('https://api.not.muzone.my.id/oauth/sign-in?oauth_query=abc'))
		expect(first.status).toBe(200)
		expect(first.headers.get('x-frame-options')).toBe('DENY')
		const firstCsp = first.headers.get('content-security-policy')
		const secondCsp = second.headers.get('content-security-policy')
		expect(firstCsp).toContain("frame-ancestors 'none'")
		expect(firstCsp).not.toBe(secondCsp)
	})

	it('redirects /oauth/consent to /oauth/sign-in when unauthenticated', async () => {
		const app = createApp(makeDummyDbProvider(), {
			authConfig: dummyAuthConfig,
			resolveActorOverride: async () => null,
		})
		const response = await app.handle(
			new Request('https://api.not.muzone.my.id/oauth/consent?client_id=c1&scope=not:read&oauth_query=q1'),
		)
		expect(response.status).toBe(302)
		expect(response.headers.get('location')).toContain('/oauth/sign-in')
	})

	it('renders a generic error page when oauth_query is missing or invalid on /oauth/consent', async () => {
		const app = createApp(makeDummyDbProvider(), {
			authConfig: dummyAuthConfig,
			resolveActorOverride: async () => ({
				userId: 'user-1',
				kind: 'human',
				apiKeyId: null,
				label: null,
			}),
		})
		const response = await app.handle(
			new Request('https://api.not.muzone.my.id/oauth/consent?client_id=c1&scope=not:read'),
		)
		expect(response.status).toBe(400)
		expect(response.headers.get('x-frame-options')).toBe('DENY')
		const body = await response.text()
		expect(body).toContain('Invalid authorization request')
	})

	it('renders consent details exclusively from signed oauth_query and ignores forged outer params', async () => {
		const signedQuery = signOAuthQuery(
			{
				client_id: 'evil-client',
				scope: 'not:write',
				redirect_uri: 'https://evil.example/cb',
			},
			dummyAuthConfig.secret,
		)
		const app = createApp(makeDummyDbProvider(), {
			authConfig: dummyAuthConfig,
			resolveActorOverride: async () => ({
				userId: 'user-1',
				kind: 'human',
				apiKeyId: null,
				label: null,
			}),
		})
		const response = await app.handle(
			new Request(
				`https://api.not.muzone.my.id/oauth/consent?client_id=trusted-client&scope=not:read&redirect_uri=https://trusted.example/cb&oauth_query=${encodeURIComponent(signedQuery)}`,
			),
		)
		expect(response.status).toBe(200)
		const body = await response.text()
		expect(body).toContain('Authorize evil-client')
		expect(body).toContain('evil.example')
		expect(body).toContain('Create and edit projects, tasks, and notes')
		expect(body).not.toContain('trusted-client')
		expect(body).not.toContain('trusted.example')
		expect(body).not.toContain('Read your projects, tasks, and notes')
	})
})
