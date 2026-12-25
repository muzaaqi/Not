import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import { toProject } from '../../src/modules/projects/service'
import { baseActor, baseRow, fakeProvider } from '../helpers'

describe('toProject', () => {
	it('maps a row to the snake_case wire format with ISO timestamps', () => {
		expect(toProject(baseRow)).toEqual({
			id: baseRow.id,
			name: 'Basis Data',
			icon: null,
			is_inbox: false,
			pinned_at: null,
			archived_at: null,
			created_by: 'human',
			created_by_label: null,
			created_at: '2026-12-20T10:00:00.000Z',
			updated_at: '2026-12-21T11:30:00.000Z',
			version: 3,
		})
	})
})

describe('projects routes', () => {
	it('returns 401 when listing projects without authentication', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => null,
		}).handle(new Request('http://localhost/projects'))

		expect(response.status).toBe(401)
		expect(await response.json()).toEqual({ error: 'Unauthorized' })
	})

	it('lists member projects in snake_case and releases the database handle', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => baseActor,
		}).handle(new Request('http://localhost/projects'))
		const body = await response.json()

		expect(response.status).toBe(200)
		expect(body).toHaveLength(1)
		expect(Object.keys(body[0]).sort()).toEqual(
			[
				'archived_at',
				'created_at',
				'created_by',
				'created_by_label',
				'icon',
				'id',
				'is_inbox',
				'name',
				'pinned_at',
				'updated_at',
				'version',
			].sort(),
		)
		expect(counters).toEqual({ acquired: 1, released: 1 })
	})

	it('returns 401 without acquiring a database handle when auth is unconfigured', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/projects'))

		expect(response.status).toBe(401)
		expect(await response.json()).toEqual({ error: 'Unauthorized' })
		expect(counters).toEqual({ acquired: 0, released: 0 })
	})

	it('returns 404 (not 403) when requesting a project owned by another user', async () => {
		const { provider } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])
		const response = await createApp(provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		}).handle(new Request(`http://localhost/projects/${baseRow.id}`))

		expect(response.status).toBe(404)
		expect(await response.json()).toEqual({ error: 'Not found' })
	})

	it('returns a project when the authenticated user is a member', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => baseActor,
		}).handle(new Request(`http://localhost/projects/${baseRow.id}`))
		const body = await response.json()

		expect(response.status).toBe(200)
		expect(body.id).toBe(baseRow.id)
	})

	it('creates a project and owner membership with actor attribution', async () => {
		const { provider, insertedProjects, insertedMembers } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => ({
				userId: 'user-1',
				kind: 'agent',
				apiKeyId: 'key-1',
				label: 'claude-code',
			}),
		}).handle(
			new Request('http://localhost/projects', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Tugas Akhir' }),
			}),
		)
		const body = await response.json()

		expect(response.status).toBe(201)
		expect(body.name).toBe('Tugas Akhir')
		expect(body.created_by).toBe('agent')
		expect(body.created_by_label).toBe('claude-code')
		expect(insertedProjects).toHaveLength(1)
		expect(insertedMembers).toHaveLength(1)
		expect(insertedMembers[0]).toMatchObject({
			userId: 'user-1',
			role: 'owner',
			createdBy: 'agent',
			createdByApiKeyId: 'key-1',
			createdByLabel: 'claude-code',
		})
	})

	it('rejects an empty or whitespace-only name with 422', async () => {
		const { provider } = fakeProvider()
		const app = createApp(provider, {
			resolveActorOverride: async () => baseActor,
		})
		for (const name of ['', '   ']) {
			const response = await app.handle(
				new Request('http://localhost/projects', {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ name }),
				}),
			)
			expect(response.status).toBe(422)
		}
	})
})
