import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import { ProjectNotFoundError } from '../../src/modules/projects/access'
import { ProjectsService, toProject } from '../../src/modules/projects/service'
import { ConflictError } from '../../src/utils/errors'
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

describe('ProjectsService', () => {
	const inboxRow = {
		...baseRow,
		id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0010',
		name: 'General',
		isInbox: true,
		updatedAt: new Date('2026-12-19T10:00:00.000Z'),
	}
	const pinnedRow = {
		...baseRow,
		id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0011',
		name: 'Pinned',
		pinnedAt: new Date('2026-12-22T10:00:00.000Z'),
		updatedAt: new Date('2026-12-20T10:00:00.000Z'),
	}
	const archivedRow = {
		...baseRow,
		id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0012',
		name: 'Archived',
		archivedAt: new Date('2026-12-23T10:00:00.000Z'),
		updatedAt: new Date('2026-12-23T10:00:00.000Z'),
	}

	it('filters archived projects by default, includes them when requested, and orders General then pinned then recent', async () => {
		const rows = [baseRow, archivedRow, pinnedRow, inboxRow]
		const members = rows.map((row) => ({ projectId: row.id, userId: 'user-1', role: 'owner' as const }))
		const { db } = fakeProvider(rows, members)

		const activeList = await ProjectsService.list(db, 'user-1')
		expect(activeList.map((project) => project.id)).toEqual([inboxRow.id, pinnedRow.id, baseRow.id])

		const allList = await ProjectsService.list(db, 'user-1', { includeArchived: true })
		expect(allList.map((project) => project.id)).toEqual([
			inboxRow.id,
			pinnedRow.id,
			archivedRow.id,
			baseRow.id,
		])

		const directArchived = await ProjectsService.getById(db, 'user-1', archivedRow.id)
		expect(directArchived.id).toBe(archivedRow.id)
		expect(directArchived.archived_at).toBe('2026-12-23T10:00:00.000Z')
	})

	it('updates rename, icon, pinned, and archived fields while incrementing version', async () => {
		const { db } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])

		const renamed = await ProjectsService.update(db, 'user-1', baseRow.id, {
			expected_version: 3,
			name: 'Sistem Operasi',
			icon: 'folder',
			pinned: true,
			archived: true,
		})
		expect(renamed.name).toBe('Sistem Operasi')
		expect(renamed.icon).toBe('folder')
		expect(renamed.pinned_at).not.toBeNull()
		expect(renamed.archived_at).not.toBeNull()
		expect(renamed.version).toBe(4)

		const cleared = await ProjectsService.update(db, 'user-1', baseRow.id, {
			expected_version: 4,
			icon: null,
			pinned: false,
			archived: false,
		})
		expect(cleared.icon).toBeNull()
		expect(cleared.pinned_at).toBeNull()
		expect(cleared.archived_at).toBeNull()
		expect(cleared.version).toBe(5)
	})

	it('returns 404 on foreign update or delete even with stale expected_version', async () => {
		const { db } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])

		await expect(
			ProjectsService.update(db, 'user-2', baseRow.id, { expected_version: 99, name: 'Hijack' }),
		).rejects.toBeInstanceOf(ProjectNotFoundError)

		await expect(ProjectsService.remove(db, 'user-2', baseRow.id, 99)).rejects.toBeInstanceOf(
			ProjectNotFoundError,
		)
	})

	it('rejects stale expected_version with ConflictError on update and delete', async () => {
		const { db } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])

		await expect(
			ProjectsService.update(db, 'user-1', baseRow.id, { expected_version: 2, name: 'Stale' }),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(ProjectsService.remove(db, 'user-1', baseRow.id, 2)).rejects.toBeInstanceOf(ConflictError)
	})

	it('protects General project from archiving and deletion with ConflictError', async () => {
		const { db } = fakeProvider([inboxRow], [{ projectId: inboxRow.id, userId: 'user-1', role: 'owner' }])

		await expect(
			ProjectsService.update(db, 'user-1', inboxRow.id, {
				expected_version: inboxRow.version,
				archived: true,
			}),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(ProjectsService.remove(db, 'user-1', inboxRow.id, inboxRow.version)).rejects.toBeInstanceOf(
			ConflictError,
		)
	})

	it('soft-deletes project and active memberships inside a transaction', async () => {
		const { db, rows, members } = fakeProvider(
			[baseRow],
			[{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }],
		)

		const deleted = await ProjectsService.remove(db, 'user-1', baseRow.id, baseRow.version)
		expect(deleted.id).toBe(baseRow.id)
		expect(deleted.version).toBe(baseRow.version + 1)
		expect(Number.isNaN(Date.parse(deleted.deleted_at))).toBe(false)
		expect(rows[0]?.deletedAt).not.toBeNull()
		expect(members[0]?.deletedAt).not.toBeNull()
		expect(members[0]?.version).toBe(2)
	})
})
