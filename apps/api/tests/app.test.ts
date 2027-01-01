import { describe, expect, it } from 'bun:test'
import { createApp } from '../src/app'
import type { Db, DbProvider } from '../src/db/client'
import { ConflictError } from '../src/utils/errors'
import { baseActor, fakeProvider } from './helpers'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

function throwingDbProvider(errorMessage = 'Database exploded') {
	const counters = { acquired: 0, released: 0 }
	const throwingDb = {
		select: () => {
			throw new Error(errorMessage)
		},
		insert: () => {
			throw new Error(errorMessage)
		},
		update: () => {
			throw new Error(errorMessage)
		},
		delete: () => {
			throw new Error(errorMessage)
		},
	} as unknown as Db

	const provider: DbProvider = async () => {
		counters.acquired += 1
		return {
			db: throwingDb,
			release: async () => {
				counters.released += 1
			},
		}
	}

	return { provider, counters }
}

function expectSecurityHeaders(headers: Headers): void {
	expect(headers.get('x-frame-options')).toBe('DENY')
	expect(headers.get('x-content-type-options')).toBe('nosniff')
	expect(headers.get('referrer-policy')).toBe('strict-origin-when-cross-origin')
}

describe('app', () => {
	it('answers health without opening a database handle and sets security headers', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/health'))

		expect(await response.json()).toEqual({ ok: true })
		expect(counters.acquired).toBe(0)
		expectSecurityHeaders(response.headers)
	})

	it('returns 503 with security headers for /api/auth/* when authConfig is not provided', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/api/auth/get-session'))
		expect(response.status).toBe(503)
		expect(counters.acquired).toBe(0)
		expectSecurityHeaders(response.headers)
	})

	it('releases the database handle when /api/auth/* throws inside Better Auth', async () => {
		const { provider, counters } = throwingDbProvider('Secret database failure')
		const response = await createApp(provider, { authConfig: dummyAuthConfig }).handle(
			new Request('http://localhost/api/auth/sign-in/social', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					origin: 'http://localhost:3001',
				},
				body: JSON.stringify({ provider: 'google' }),
			}),
		)
		const text = await response.text()
		expect(counters).toEqual({ acquired: 1, released: 1 })
		expect(response.status).toBe(500)
		expect(text).not.toContain('Secret database failure')
		expectSecurityHeaders(response.headers)
	})

	it('sets security headers on 422, 404, and 500 error responses', async () => {
		const { provider } = fakeProvider([], [])
		const app = createApp(provider, {
			resolveActorOverride: async () => baseActor,
		})

		const invalidResponse = await app.handle(new Request('http://localhost/projects/not-a-uuid'))
		expect(invalidResponse.status).toBe(422)
		expectSecurityHeaders(invalidResponse.headers)

		const missingResponse = await app.handle(
			new Request('http://localhost/projects/3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001'),
		)
		expect(missingResponse.status).toBe(404)
		expectSecurityHeaders(missingResponse.headers)

		const { provider: failingProvider, counters } = throwingDbProvider('Internal boom')
		const failingApp = createApp(failingProvider, {
			resolveActorOverride: async () => baseActor,
		})
		const serverErrorResponse = await failingApp.handle(new Request('http://localhost/projects'))
		expect(serverErrorResponse.status).toBe(500)
		expect(await serverErrorResponse.json()).toEqual({ error: 'Internal server error' })
		expect(counters).toEqual({ acquired: 1, released: 1 })
		expectSecurityHeaders(serverErrorResponse.headers)
	})

	it('returns 409 with ConflictError message and security headers', async () => {
		const { provider, counters } = fakeProvider()
		const app = createApp(provider, {
			resolveActorOverride: async () => {
				throw new ConflictError('Version conflict')
			},
		})
		const response = await app.handle(new Request('http://localhost/projects'))
		expect(response.status).toBe(409)
		expect(await response.json()).toEqual({ error: 'Version conflict' })
		expect(counters).toEqual({ acquired: 1, released: 1 })
		expectSecurityHeaders(response.headers)
	})

	it('sets security headers and enforces exact CORS origins on OPTIONS preflight', async () => {
		const { provider } = fakeProvider()
		const app = createApp(provider, { corsOrigins: ['https://not.muzone.my.id'] })

		const allowed = await app.handle(
			new Request('http://localhost/projects', {
				method: 'OPTIONS',
				headers: {
					origin: 'https://not.muzone.my.id',
					'access-control-request-method': 'GET',
				},
			}),
		)
		expect(allowed.headers.get('access-control-allow-origin')).toBe('https://not.muzone.my.id')
		expect(allowed.headers.get('access-control-expose-headers')).toBe(
			'set-auth-token, Retry-After, WWW-Authenticate',
		)
		expect(allowed.headers.get('x-frame-options')).toBe('DENY')
		expect(allowed.headers.get('x-content-type-options')).toBe('nosniff')

		const denied = await app.handle(
			new Request('http://localhost/projects', {
				method: 'OPTIONS',
				headers: {
					origin: 'http://localhost:3000',
					'access-control-request-method': 'GET',
				},
			}),
		)
		expect(denied.headers.get('access-control-allow-origin')).toBeNull()
	})

	it('exposes a clean OpenAPI spec without /api/auth/* wildcard and with snake_case project fields', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => baseActor,
		}).handle(new Request('http://localhost/openapi/json'))
		const spec = await response.json()
		const paths = Object.keys(spec.paths)
		const serialized = JSON.stringify(spec)

		expect(paths).toContain('/projects')
		expect(paths).toContain('/projects/{projectId}')
		expect(paths).toContain('/projects/{projectId}/tasks')
		expect(paths).toContain('/projects/{projectId}/tasks/reorder')
		expect(paths).toContain('/tasks/active')
		expect(paths).toContain('/tasks/{taskId}')
		expect(paths).toContain('/tasks/{taskId}/move')
		expect(paths).toContain('/tasks/{taskId}/duplicate')
		expect(paths).toContain('/notes')
		expect(paths).toContain('/projects/{projectId}/notes')
		expect(paths).toContain('/notes/{noteId}')
		expect(paths).toContain('/notes/{noteId}/move')
		expect(paths).toContain('/tasks/{taskId}/notes')
		expect(paths).toContain('/notes/{noteId}/tasks')
		expect(paths).toContain('/links')
		expect(paths).toContain('/links/{linkId}')
		const paginatedListPaths = [
			'/projects',
			'/projects/{projectId}/tasks',
			'/tasks/active',
			'/notes',
			'/projects/{projectId}/notes',
			'/tasks/{taskId}/notes',
			'/notes/{noteId}/tasks',
		]
		for (const listPath of paginatedListPaths) {
			const operation = spec.paths[listPath].get
			expect(operation.parameters).toEqual(
				expect.arrayContaining([
					expect.objectContaining({ name: 'limit', in: 'query' }),
					expect.objectContaining({ name: 'cursor', in: 'query' }),
				]),
			)
			const okSchema = operation.responses['200'].content['application/json'].schema
			expect(okSchema.properties).toHaveProperty('items')
			expect(okSchema.properties).toHaveProperty('next_cursor')
		}
		for (const noteListPath of ['/notes', '/projects/{projectId}/notes', '/tasks/{taskId}/notes']) {
			const itemProperties =
				spec.paths[noteListPath].get.responses['200'].content['application/json'].schema.properties.items
					.items.properties
			expect(itemProperties).toHaveProperty('body_preview')
			expect(itemProperties).not.toHaveProperty('body_markdown')
		}
		const noteDetailProperties =
			spec.paths['/notes/{noteId}'].get.responses['200'].content['application/json'].schema.properties
		expect(noteDetailProperties).toHaveProperty('body_markdown')
		const activeTaskItemProperties =
			spec.paths['/tasks/active'].get.responses['200'].content['application/json'].schema.properties.items
				.items.properties
		expect(activeTaskItemProperties).toHaveProperty('project_name')
		expect(activeTaskItemProperties).toHaveProperty('project_icon')
		expect(spec.paths['/projects/{projectId}/tasks'].post.responses).toHaveProperty('409')
		expect(spec.paths['/tasks/{taskId}/duplicate'].post.responses).toHaveProperty('409')
		expect(spec.paths['/projects/{projectId}/notes'].post.responses).toHaveProperty('409')
		expect(spec.paths['/tasks/{taskId}/notes'].post.responses).toHaveProperty('409')
		expect(spec.paths['/notes/{noteId}'].patch.responses).toHaveProperty('409')
		expect(spec.paths['/notes/{noteId}'].delete.responses).toHaveProperty('409')
		expect(spec.paths['/notes/{noteId}/move'].post.responses).toHaveProperty('409')
		expect(spec.paths['/links'].post.responses).toHaveProperty('409')
		expect(spec.paths['/links/{linkId}'].delete.responses).toHaveProperty('409')
		expect(paths.some((path) => path.startsWith('/api/auth'))).toBe(false)
		expect(paths.some((path) => path.startsWith('/mcp'))).toBe(false)
		const restOperations = [
			spec.paths['/projects'].get,
			spec.paths['/projects'].post,
			spec.paths['/projects/{projectId}'].get,
			spec.paths['/projects/{projectId}'].patch,
			spec.paths['/projects/{projectId}'].delete,
			spec.paths['/projects/{projectId}/tasks'].get,
			spec.paths['/projects/{projectId}/tasks'].post,
			spec.paths['/projects/{projectId}/tasks/reorder'].post,
			spec.paths['/tasks/active'].get,
			spec.paths['/tasks/{taskId}'].get,
			spec.paths['/tasks/{taskId}'].patch,
			spec.paths['/tasks/{taskId}'].delete,
			spec.paths['/tasks/{taskId}/move'].post,
			spec.paths['/tasks/{taskId}/duplicate'].post,
			spec.paths['/notes'].get,
			spec.paths['/projects/{projectId}/notes'].get,
			spec.paths['/projects/{projectId}/notes'].post,
			spec.paths['/notes/{noteId}'].get,
			spec.paths['/notes/{noteId}'].patch,
			spec.paths['/notes/{noteId}'].delete,
			spec.paths['/notes/{noteId}/move'].post,
			spec.paths['/tasks/{taskId}/notes'].get,
			spec.paths['/tasks/{taskId}/notes'].post,
			spec.paths['/notes/{noteId}/tasks'].get,
			spec.paths['/links'].post,
			spec.paths['/links/{linkId}'].delete,
		]
		for (const operation of restOperations) {
			expect(operation.responses).toHaveProperty('403')
			expect(operation.responses).toHaveProperty('429')
		}
		expect(spec.paths['/projects'].get.parameters).toEqual(
			expect.arrayContaining([expect.objectContaining({ name: 'include_archived', in: 'query' })]),
		)
		expect(spec.paths['/projects/{projectId}'].patch.responses).toHaveProperty('409')
		expect(spec.paths['/projects/{projectId}'].delete.responses).toHaveProperty('409')
		expect(spec.paths['/projects/{projectId}'].delete.parameters).toEqual(
			expect.arrayContaining([expect.objectContaining({ name: 'expected_version', in: 'query' })]),
		)
		expect(serialized).toContain('created_at')
		expect(serialized).not.toContain('createdAt')
		expect(serialized).not.toContain('*ApiAuth*')
	})
})

describe('openapi spec cleanliness', () => {
	it('has no embedded $schema keyword and no safe-integer bounds', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/openapi/json'))
		const serialized = JSON.stringify(await response.json())

		expect(serialized).not.toContain('$schema')
		expect(serialized).not.toContain('9007199254740991')
	})
})
