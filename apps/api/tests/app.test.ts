import { describe, expect, it } from 'bun:test'
import { createApp } from '../src/app'
import { baseActor, fakeProvider } from './helpers'

describe('app', () => {
	it('answers health without opening a database handle and sets security headers', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/health'))

		expect(await response.json()).toEqual({ ok: true })
		expect(counters.acquired).toBe(0)
		expect(response.headers.get('x-frame-options')).toBe('DENY')
		expect(response.headers.get('x-content-type-options')).toBe('nosniff')
		expect(response.headers.get('referrer-policy')).toBe('strict-origin-when-cross-origin')
	})

	it('returns 503 for /api/auth/* when authConfig is not provided', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/api/auth/get-session'))
		expect(response.status).toBe(503)
	})

	it('exposes the OpenAPI spec with snake_case project fields and single-project route', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => baseActor,
		}).handle(new Request('http://localhost/openapi/json'))
		const spec = await response.json()
		const serialized = JSON.stringify(spec)

		expect(Object.keys(spec.paths)).toContain('/projects')
		expect(Object.keys(spec.paths)).toContain('/projects/{projectId}')
		expect(serialized).toContain('created_at')
		expect(serialized).not.toContain('createdAt')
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
