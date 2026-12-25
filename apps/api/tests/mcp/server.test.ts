import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { TooManyRequestsError } from '../../src/utils/errors'
import { SECURITY_HEADERS } from '../../src/utils/security-headers'
import { baseRow } from '../helpers'

const readAllAgent: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-1',
	label: 'claude',
	permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
}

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

function makeProjectStateFakeDb(): {
	db: Db
	markReleased: () => void
	queryAfterRelease: () => boolean
} {
	const memberRow = { projectId: baseRow.id, userId: 'user-1', role: 'owner', archivedAt: null }
	let released = false
	let usedAfterRelease = false
	const ensureOpen = async () => {
		await new Promise((resolve) => setTimeout(resolve, 10))
		if (released) {
			usedAfterRelease = true
			throw new Error('DB handle released before query completed')
		}
	}
	const db = {
		select: (fields: Record<string, unknown>) => ({
			from: () => ({
				innerJoin: () => ({
					where: () => ({
						limit: async () => {
							await ensureOpen()
							return 'id' in fields ? [baseRow] : [memberRow]
						},
					}),
				}),
				where: () => {
					if ('status' in fields && 'total' in fields) {
						return {
							groupBy: async () => {
								await ensureOpen()
								return [
									{ status: 'todo', total: 2 },
									{ status: 'doing', total: 1 },
									{ status: 'done', total: 3 },
								]
							},
						}
					}
					if ('total' in fields) {
						return ensureOpen().then(() => [{ total: 1 }])
					}
					return {
						orderBy: () => ({
							limit: async () => {
								await ensureOpen()
								return []
							},
						}),
					}
				},
			}),
		}),
	} as unknown as Db
	return {
		db,
		markReleased: () => {
			released = true
		},
		queryAfterRelease: () => usedAfterRelease,
	}
}

async function parseMcpBody(response: Response): Promise<Record<string, unknown>> {
	const text = await response.text()
	const contentType = response.headers.get('content-type') ?? ''
	const jsonText = contentType.includes('text/event-stream')
		? (text
				.split('\n')
				.find((line) => line.startsWith('data: '))
				?.slice(6) ?? '{}')
		: text
	return JSON.parse(jsonText) as Record<string, unknown>
}

function expectSecurityHeaders(response: Response): void {
	for (const [headerName, headerValue] of Object.entries(SECURITY_HEADERS)) {
		expect(response.headers.get(headerName)).toBe(headerValue)
	}
}

describe('MCP HTTP endpoint (/mcp)', () => {
	it('returns 401 with security headers for unauthenticated POST /mcp and releases DB handle', async () => {
		const { acquireDb, releaseCount } = makeTrackingDbProvider({} as unknown as Db)
		const app = createApp(acquireDb, {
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
		expectSecurityHeaders(response)
		expect(releaseCount()).toBe(1)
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

	it('allows MCP-Protocol-Version in CORS preflight and rejects disallowed Origin on /mcp with 403', async () => {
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
					'access-control-request-headers': 'Content-Type, Authorization, MCP-Protocol-Version',
				},
			}),
		)
		expect(preflight.headers.get('access-control-allow-origin')).toBe('https://not.muzone.my.id')
		expect(preflight.headers.get('access-control-allow-headers')).toContain('MCP-Protocol-Version')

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
		expect(initBody.result).toBeDefined()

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
		expect(tools.sort()).toEqual(['get_note', 'get_project_state', 'get_task', 'list_projects', 'list_tasks'])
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
