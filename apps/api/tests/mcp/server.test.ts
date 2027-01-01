import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import { TooManyRequestsError } from '../../src/utils/errors'
import { baseRow } from '../helpers'
import { expectSecurityHeaders, makeProjectStateFakeDb, parseMcpBody, readAllAgent } from './helpers'

function makeTrackingDbProvider(db: Db): { acquireDb: DbProvider; releaseCount: () => number } {
	let released = 0
	const acquireDb: DbProvider = async () => ({
		db,
		release: async () => {
			released += 1
		},
	})
	return {
		acquireDb,
		releaseCount: () => released,
	}
}

describe('MCP HTTP endpoint (/mcp)', () => {
	it('returns 401 with security headers for unauthenticated POST /mcp and releases DB handle', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			authConfig: {
				secret: 'test-secret-value-at-least-32-chars',
				baseUrl: 'https://api.not.muzone.my.id',
				googleClientId: 'google-client-id',
				googleClientSecret: 'google-client-secret',
			},
			resolveActorOverride: async () => null,
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)

		expect(response.status).toBe(401)
		expect(response.headers.get('www-authenticate')).toContain(
			'resource_metadata="https://api.not.muzone.my.id/.well-known/oauth-protected-resource/mcp"',
		)
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
	})

	it('returns 401 with invalid_token challenge when bearer token is rejected on /mcp', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			authConfig: {
				secret: 'test-secret-value-at-least-32-chars',
				baseUrl: 'https://api.not.muzone.my.id',
				googleClientId: 'google-client-id',
				googleClientSecret: 'google-client-secret',
			},
			resolveActorOverride: async () => null,
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer wrong.aud.token',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)

		expect(response.status).toBe(401)
		expect(response.headers.get('www-authenticate')).toContain('error="invalid_token"')
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
	})

	it('allows a read-only OAuth actor to list tools and rejects create_task', async () => {
		const { acquireDb } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => ({
				userId: 'user-1',
				kind: 'agent',
				apiKeyId: null,
				label: 'Claude',
				permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
				allowedProjectIds: null,
			}),
		})

		const listResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer header.payload.signature',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)
		expect(listResponse.status).toBe(200)
		const listPayload = await parseMcpBody(listResponse)
		expect(Array.isArray((listPayload.result as { tools?: unknown[] })?.tools)).toBe(true)

		const writeResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer header.payload.signature',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({
					jsonrpc: '2.0',
					id: 2,
					method: 'tools/call',
					params: {
						name: 'create_task',
						arguments: { project_id: '00000000-0000-0000-0000-000000000001', title: 'Blocked task' },
					},
				}),
			}),
		)
		expect(writeResponse.status).toBe(200)
		const writePayload = await parseMcpBody(writeResponse)
		expect((writePayload.result as { isError?: boolean })?.isError).toBe(true)
	})

	it('returns 429 with security headers and Retry-After when API key is rate limited', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => {
				throw new TooManyRequestsError('Rate limit exceeded', 42)
			},
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_ratelimited',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)

		expect(response.status).toBe(429)
		expect(response.headers.get('retry-after')).toBe('42')
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
	})

	it('allows MCP-Protocol-Version, Mcp-Method, and Mcp-Name in CORS preflight and exposes Retry-After', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			corsOrigins: ['https://not.muzone.my.id'],
			resolveActorOverride: async () => readAllAgent,
		})

		const preflight = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'OPTIONS',
				headers: {
					origin: 'https://not.muzone.my.id',
					'access-control-request-method': 'POST',
					'access-control-request-headers':
						'Content-Type, Authorization, MCP-Protocol-Version, Mcp-Method, Mcp-Name',
				},
			}),
		)
		expect(preflight.headers.get('access-control-allow-origin')).toBe('https://not.muzone.my.id')
		expect(preflight.headers.get('access-control-allow-headers')).toContain('MCP-Protocol-Version')
		expect(preflight.headers.get('access-control-allow-headers')).toContain('Mcp-Method')
		expect(preflight.headers.get('access-control-allow-headers')).toContain('Mcp-Name')
		expect(preflight.headers.get('access-control-expose-headers')).toContain('Retry-After')

		const unauthenticatedBadOrigin = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					origin: 'https://evil.example',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)
		expect(unauthenticatedBadOrigin.status).toBe(401)
		expectSecurityHeaders(unauthenticatedBadOrigin)

		const blocked = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					origin: 'https://evil.example',
					authorization: 'Bearer not_valid',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)
		expect(blocked.status).toBe(403)
		expectSecurityHeaders(blocked)
		expect(releaseCount()).toBe(0)
	})

	it('rejects zero-scope agent keys on /mcp with 403 and releases DB handle', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => ({
				...readAllAgent,
				permissions: {},
			}),
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_zero_scope',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)
		expect(response.status).toBe(403)
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
	})

	it('rejects modern 2026-07-28 subscriptions/listen without holding an SSE stream or DB handle', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => readAllAgent,
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_valid',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
					'mcp-protocol-version': '2026-07-28',
					'mcp-method': 'subscriptions/listen',
				},
				body: JSON.stringify({
					jsonrpc: '2.0',
					id: 1,
					method: 'subscriptions/listen',
					params: {
						_meta: {
							'io.modelcontextprotocol/protocolVersion': '2026-07-28',
							'io.modelcontextprotocol/clientCapabilities': {},
							'io.modelcontextprotocol/clientInfo': { name: 'test-client', version: '1.0.0' },
						},
						notifications: { toolsListChanged: true },
					},
				}),
			}),
		)
		expect(response.status).toBe(200)
		const contentType = response.headers.get('content-type') ?? ''
		expect(contentType.includes('text/event-stream')).toBe(false)
		const body = await parseMcpBody(response)
		expect(body.error).toMatchObject({
			code: -32603,
			message: 'Subscription limit reached',
		})
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
	})

	it('handles initialize and tools/list with all 5 read tools and security headers', async () => {
		const fake = makeProjectStateFakeDb()
		const { acquireDb, releaseCount } = makeTrackingDbProvider(fake.db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => readAllAgent,
		})

		const initResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_valid',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({
					jsonrpc: '2.0',
					id: 1,
					method: 'initialize',
					params: {
						protocolVersion: '2025-11-25',
						capabilities: {},
						clientInfo: { name: 'test-client', version: '1.0.0' },
					},
				}),
			}),
		)
		expect(initResponse.status).toBe(200)
		expectSecurityHeaders(initResponse)
		const initBody = await parseMcpBody(initResponse)
		expect(initBody.result).toMatchObject({
			capabilities: {
				tools: { listChanged: false },
			},
		})

		const listResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_valid',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' }),
			}),
		)
		expect(listResponse.status).toBe(200)
		expectSecurityHeaders(listResponse)
		const listBody = await parseMcpBody(listResponse)
		const tools = ((listBody.result as { tools?: Array<{ name: string }> })?.tools ?? []).map(
			(tool) => tool.name,
		)
		expect(tools.sort()).toEqual([
			'append_to_note',
			'create_note',
			'create_project',
			'create_task',
			'delete_note',
			'delete_project',
			'delete_task',
			'duplicate_task',
			'get_note',
			'get_note_revision',
			'get_project_state',
			'get_task',
			'link_task_note',
			'list_active_tasks',
			'list_note_revisions',
			'list_notes',
			'list_projects',
			'list_tasks',
			'move_note',
			'move_task',
			'reorder_tasks',
			'restore_note_revision',
			'search',
			'unlink_task_note',
			'update_note',
			'update_project',
			'update_task',
		])
		expect(releaseCount()).toBe(2)
	})

	it('executes get_project_state via tools/call and keeps DB handle open until SSE stream finishes', async () => {
		const fake = makeProjectStateFakeDb()
		let released = 0
		const acquireDb: DbProvider = async () => ({
			db: fake.db,
			release: async () => {
				released += 1
				fake.markReleased()
			},
		})
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => readAllAgent,
		})

		const response = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					authorization: 'Bearer not_valid',
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({
					jsonrpc: '2.0',
					id: 3,
					method: 'tools/call',
					params: {
						name: 'get_project_state',
						arguments: { project_id: baseRow.id },
					},
				}),
			}),
		)

		expect(response.status).toBe(200)
		expectSecurityHeaders(response)
		const body = await parseMcpBody(response)
		const result = body.result as { isError?: boolean; content: Array<{ text: string }> }
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(payload.project.id).toBe(baseRow.id)
		expect(payload.counts).toEqual({ todo: 2, doing: 1, done: 3, open_subtasks: 1 })
		expect(fake.queryAfterRelease()).toBe(false)
		expect(released).toBe(1)
	})

	it('returns 405 for authenticated legacy GET and DELETE /mcp and releases DB handle', async () => {
		const fake = makeProjectStateFakeDb()
		const { acquireDb, releaseCount } = makeTrackingDbProvider(fake.db)
		const app = createApp(acquireDb, {
			resolveActorOverride: async () => readAllAgent,
		})

		const getResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'GET',
				headers: { authorization: 'Bearer not_valid' },
			}),
		)
		expect(getResponse.status).toBe(405)
		expectSecurityHeaders(getResponse)

		const deleteResponse = await app.handle(
			new Request('http://localhost/mcp', {
				method: 'DELETE',
				headers: { authorization: 'Bearer not_valid' },
			}),
		)
		expect(deleteResponse.status).toBe(405)
		expectSecurityHeaders(deleteResponse)
		expect(releaseCount()).toBe(2)
	})

	it('excludes /mcp from OpenAPI JSON output', async () => {
		const { acquireDb } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb)

		const response = await app.handle(new Request('http://localhost/openapi/json'))
		expect(response.status).toBe(200)
		const spec = (await response.json()) as { paths?: Record<string, unknown> }
		const paths = Object.keys(spec.paths ?? {})
		expect(paths.some((path) => path.startsWith('/mcp'))).toBe(false)
	})
})
