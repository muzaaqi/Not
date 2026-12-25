import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import { toProject } from '../../src/modules/projects/service'
import { baseRow, fakeProvider } from '../helpers'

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
	it('lists projects in snake_case and releases the database handle', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider).handle(new Request('http://localhost/projects'))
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

	it('creates a project', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider).handle(
			new Request('http://localhost/projects', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Tugas Akhir' }),
			}),
		)
		const body = await response.json()

		expect(response.status).toBe(200)
		expect(body.name).toBe('Tugas Akhir')
		expect(body.version).toBe(1)
	})

	it('rejects an empty name with 422', async () => {
		const { provider } = fakeProvider()
		const response = await createApp(provider).handle(
			new Request('http://localhost/projects', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: '' }),
			}),
		)
		expect(response.status).toBe(422)
	})
})
