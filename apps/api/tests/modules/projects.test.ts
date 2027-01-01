import { describe, expect, it } from 'bun:test'
import { eq } from 'drizzle-orm'
import { createApp } from '../../src/app'
import { projectMembers } from '../../src/db/schema'
import { ProjectArchivedError, ProjectNotFoundError } from '../../src/modules/projects/access'
import { ProjectsService, toProject } from '../../src/modules/projects/service'
import { ConflictError, UnprocessableError } from '../../src/utils/errors'
import { baseActor, baseRow, fakeProvider } from '../helpers'

describe('toProject', () => {
	it('maps a row to the snake_case wire format with ISO timestamps', () => {
		expect(toProject(baseRow)).toEqual({
			id: baseRow.id,
			name: 'Basis Data',
			icon: null,
			color: null,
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

	it('lists member projects in snake_case envelope and releases the database handle', async () => {
		const { provider, counters } = fakeProvider()
		const response = await createApp(provider, {
			resolveActorOverride: async () => baseActor,
		}).handle(new Request('http://localhost/projects'))
		const body = await response.json()

		expect(response.status).toBe(200)
		expect(body.next_cursor).toBeNull()
		expect(body.items).toHaveLength(1)
		expect(Object.keys(body.items[0]).sort()).toEqual(
			[
				'archived_at',
				'color',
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
				permissions: { projects: ['read', 'write'] },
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

	it('filters archived projects and supports cursor pagination on GET /projects', async () => {
		const archivedRow = {
			...baseRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099',
			name: 'Archived',
			archivedAt: new Date('2026-12-22T10:00:00.000Z'),
			updatedAt: new Date('2026-12-22T10:00:00.000Z'),
		}
		const { provider } = fakeProvider(
			[baseRow, archivedRow],
			[
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: archivedRow.id, userId: 'user-1', role: 'owner' },
			],
		)
		const app = createApp(provider, { resolveActorOverride: async () => baseActor })

		const defaultResponse = await app.handle(new Request('http://localhost/projects'))
		expect(defaultResponse.status).toBe(200)
		expect((await defaultResponse.json()).items.map((project: { id: string }) => project.id)).toEqual([
			baseRow.id,
		])

		const explicitFalseResponse = await app.handle(
			new Request('http://localhost/projects?include_archived=false'),
		)
		expect(explicitFalseResponse.status).toBe(200)
		expect((await explicitFalseResponse.json()).items.map((project: { id: string }) => project.id)).toEqual([
			baseRow.id,
		])

		const pageOneResponse = await app.handle(
			new Request('http://localhost/projects?include_archived=true&limit=1'),
		)
		expect(pageOneResponse.status).toBe(200)
		const pageOne = await pageOneResponse.json()
		expect(pageOne.items.map((project: { id: string }) => project.id)).toEqual([archivedRow.id])
		expect(pageOne.next_cursor).toEqual(expect.any(String))

		const pageTwoResponse = await app.handle(
			new Request(
				`http://localhost/projects?include_archived=true&limit=1&cursor=${encodeURIComponent(pageOne.next_cursor)}`,
			),
		)
		expect(pageTwoResponse.status).toBe(200)
		const pageTwo = await pageTwoResponse.json()
		expect(pageTwo.items.map((project: { id: string }) => project.id)).toEqual([baseRow.id])
		expect(pageTwo.next_cursor).toBeNull()

		expect((await app.handle(new Request('http://localhost/projects?include_archived=maybe'))).status).toBe(
			422,
		)
		expect((await app.handle(new Request('http://localhost/projects?limit=0'))).status).toBe(422)
		expect((await app.handle(new Request('http://localhost/projects?limit=101'))).status).toBe(422)
		expect((await app.handle(new Request('http://localhost/projects?cursor=invalid'))).status).toBe(422)
	})

	it('updates a project on PATCH /projects/:projectId and enforces 422, 404, and 409 including archived read-only', async () => {
		const inboxRow = {
			...baseRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0088',
			name: 'General',
			isInbox: true,
		}
		const { provider, counters, rows } = fakeProvider(
			[baseRow, inboxRow],
			[
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: inboxRow.id, userId: 'user-1', role: 'owner' },
			],
		)
		const app = createApp(provider, { resolveActorOverride: async () => baseActor })

		const updatedResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 3, name: 'Jaringan Komputer', pinned: true }),
			}),
		)
		const updatedBody = await updatedResponse.json()
		expect(updatedResponse.status).toBe(200)
		expect(updatedBody.name).toBe('Jaringan Komputer')
		expect(updatedBody.pinned_at).not.toBeNull()
		expect(updatedBody.version).toBe(4)

		const emptyPatchResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 4 }),
			}),
		)
		expect(emptyPatchResponse.status).toBe(422)

		const whitespaceNameResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 4, name: '   ' }),
			}),
		)
		expect(whitespaceNameResponse.status).toBe(422)
		expect(rows[0]?.version).toBe(4)

		const staleResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 3, name: 'Stale' }),
			}),
		)
		expect(staleResponse.status).toBe(409)
		expect(await staleResponse.json()).toEqual({ error: 'Version conflict (current_version: 4)' })

		const archiveGeneralResponse = await app.handle(
			new Request(`http://localhost/projects/${inboxRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 3, archived: true }),
			}),
		)
		expect(archiveGeneralResponse.status).toBe(409)
		expect(await archiveGeneralResponse.json()).toEqual({ error: 'Cannot archive the General project' })
		expect(rows[1]?.archivedAt).toBeNull()
		expect(rows[1]?.version).toBe(3)

		const archiveProjectResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 4, archived: true }),
			}),
		)
		expect(archiveProjectResponse.status).toBe(200)

		const mutateArchivedResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 5, name: 'Blocked' }),
			}),
		)
		expect(mutateArchivedResponse.status).toBe(409)
		expect(await mutateArchivedResponse.json()).toEqual({
			error: 'Archived project is read-only; unarchive it first',
		})

		const unarchiveResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 5, archived: false }),
			}),
		)
		expect(unarchiveResponse.status).toBe(200)
		expect((await unarchiveResponse.json()).archived_at).toBeNull()

		const foreignApp = createApp(provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const foreignResponse = await foreignApp.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 99, name: 'Foreign' }),
			}),
		)
		expect(foreignResponse.status).toBe(404)
		expect(counters.acquired).toBe(counters.released)
	})

	it('soft-deletes a project on DELETE /projects/:projectId and enforces 422, 404, and 409', async () => {
		const inboxRow = {
			...baseRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0077',
			name: 'General',
			isInbox: true,
		}
		const { provider, counters, rows, members } = fakeProvider(
			[baseRow, inboxRow],
			[
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: inboxRow.id, userId: 'user-1', role: 'owner' },
			],
		)
		const app = createApp(provider, { resolveActorOverride: async () => baseActor })

		const missingVersion = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, { method: 'DELETE' }),
		)
		expect(missingVersion.status).toBe(422)

		const invalidVersion = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}?expected_version=0`, { method: 'DELETE' }),
		)
		expect(invalidVersion.status).toBe(422)

		const deleteGeneral = await app.handle(
			new Request(`http://localhost/projects/${inboxRow.id}?expected_version=3`, { method: 'DELETE' }),
		)
		expect(deleteGeneral.status).toBe(409)
		expect(await deleteGeneral.json()).toEqual({ error: 'Cannot delete the General project' })
		expect(rows[1]?.deletedAt).toBeNull()
		expect(rows[1]?.version).toBe(3)
		expect(members[1]?.deletedAt).toBeNull()

		const staleDelete = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}?expected_version=2`, { method: 'DELETE' }),
		)
		expect(staleDelete.status).toBe(409)
		expect(await staleDelete.json()).toEqual({ error: 'Version conflict (current_version: 3)' })
		expect(members[0]?.deletedAt).toBeNull()

		const foreignApp = createApp(provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const foreignDelete = await foreignApp.handle(
			new Request(`http://localhost/projects/${baseRow.id}?expected_version=99`, { method: 'DELETE' }),
		)
		expect(foreignDelete.status).toBe(404)

		const deletedResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}?expected_version=3`, { method: 'DELETE' }),
		)
		const deletedBody = await deletedResponse.json()
		expect(deletedResponse.status).toBe(200)
		expect(deletedBody.id).toBe(baseRow.id)
		expect(deletedBody.version).toBe(4)
		expect(Number.isNaN(Date.parse(deletedBody.deleted_at))).toBe(false)
		expect(counters.acquired).toBe(counters.released)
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

	it('filters archived projects by default, orders General then pinned then recent, and paginates across NULLS LAST', async () => {
		const rows = [baseRow, archivedRow, pinnedRow, inboxRow]
		const members = rows.map((row) => ({ projectId: row.id, userId: 'user-1', role: 'owner' as const }))
		const { db } = fakeProvider(rows, members)

		const activeList = await ProjectsService.list(db, 'user-1')
		expect(activeList.items.map((project) => project.id)).toEqual([inboxRow.id, pinnedRow.id, baseRow.id])
		expect(activeList.next_cursor).toBeNull()

		const pageOne = await ProjectsService.list(db, 'user-1', { includeArchived: true, limit: 2 })
		expect(pageOne.items.map((project) => project.id)).toEqual([inboxRow.id, pinnedRow.id])
		expect(pageOne.next_cursor).not.toBeNull()

		const pageTwo = await ProjectsService.list(db, 'user-1', {
			includeArchived: true,
			limit: 2,
			cursor: pageOne.next_cursor ?? undefined,
		})
		expect(pageTwo.items.map((project) => project.id)).toEqual([archivedRow.id, baseRow.id])
		expect(pageTwo.next_cursor).toBeNull()

		await expect(ProjectsService.list(db, 'user-1', { cursor: 'not-a-valid-cursor' })).rejects.toBeInstanceOf(
			UnprocessableError,
		)

		const directArchived = await ProjectsService.getById(db, 'user-1', archivedRow.id)
		expect(directArchived.id).toBe(archivedRow.id)
		expect(directArchived.archived_at).toBe('2026-12-23T10:00:00.000Z')
	})

	it('updates rename, icon, pinned, and archived fields and enforces read-only when archived', async () => {
		const { db } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])

		const renamed = await ProjectsService.update(db, 'user-1', baseRow.id, {
			expected_version: 3,
			name: 'Sistem Operasi',
			icon: 'folder',
			pinned: true,
		})
		expect(renamed.name).toBe('Sistem Operasi')
		expect(renamed.icon).toBe('folder')
		expect(renamed.pinned_at).not.toBeNull()
		expect(renamed.version).toBe(4)

		const archived = await ProjectsService.update(db, 'user-1', baseRow.id, {
			expected_version: 4,
			archived: true,
		})
		expect(archived.archived_at).not.toBeNull()
		expect(archived.version).toBe(5)

		await expect(
			ProjectsService.update(db, 'user-1', baseRow.id, {
				expected_version: 5,
				name: 'Nope',
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)

		await expect(
			ProjectsService.update(db, 'user-1', baseRow.id, {
				expected_version: 5,
				pinned: false,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)

		await expect(
			ProjectsService.update(db, 'user-2', baseRow.id, {
				expected_version: 99,
				name: 'Foreign',
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)

		const unarchived = await ProjectsService.update(db, 'user-1', baseRow.id, {
			expected_version: 5,
			archived: false,
			icon: null,
			pinned: false,
		})
		expect(unarchived.icon).toBeNull()
		expect(unarchived.pinned_at).toBeNull()
		expect(unarchived.archived_at).toBeNull()
		expect(unarchived.version).toBe(6)
	})

	it('preserves existing pinned_at when repeated true is sent on an active project', async () => {
		const originalPinnedAt = new Date('2026-12-01T08:00:00.000Z')
		const existingRow = { ...baseRow, pinnedAt: originalPinnedAt }
		const { db } = fakeProvider(
			[existingRow],
			[{ projectId: existingRow.id, userId: 'user-1', role: 'owner' }],
		)

		const updated = await ProjectsService.update(db, 'user-1', existingRow.id, {
			expected_version: 3,
			pinned: true,
		})
		expect(updated.pinned_at).toBe(originalPinnedAt.toISOString())
		expect(updated.version).toBe(4)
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

	it('allows deleting an archived non-General project and checks membership inside transaction', async () => {
		const { db, rows, members } = fakeProvider(
			[archivedRow],
			[{ projectId: archivedRow.id, userId: 'user-1', role: 'owner' }],
		)

		const deleted = await ProjectsService.remove(db, 'user-1', archivedRow.id, archivedRow.version)
		expect(deleted.id).toBe(archivedRow.id)
		expect(deleted.version).toBe(archivedRow.version + 1)
		expect(Number.isNaN(Date.parse(deleted.deleted_at))).toBe(false)
		expect(rows[0]?.deletedAt).not.toBeNull()
		expect(members[0]?.deletedAt).not.toBeNull()
		expect(members[0]?.version).toBe(2)

		const raceFake = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])
		const originalTransaction = raceFake.db.transaction
		raceFake.db.transaction = (async (callback: Parameters<typeof originalTransaction>[0]) => {
			if (raceFake.rows[0]) raceFake.rows[0].deletedAt = new Date('2026-12-23T00:00:00.000Z')
			return originalTransaction(callback)
		}) as typeof raceFake.db.transaction
		await expect(
			ProjectsService.remove(raceFake.db, 'user-1', baseRow.id, baseRow.version),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
	})

	it('executes fakeProvider update with returning exactly once', async () => {
		const { db, members } = fakeProvider(
			[baseRow],
			[{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }],
		)
		await db
			.update(projectMembers)
			.set({ updatedAt: new Date() })
			.where(eq(projectMembers.projectId, baseRow.id))
			.returning()
		await Promise.resolve()
		expect(members[0]?.version).toBe(2)
	})

	it('acquires FOR UPDATE on projects before FOR SHARE on project_members to prevent lock-upgrade deadlocks', async () => {
		const lockOrder: Array<{ strength: string; ofTables: number }> = []
		const recordLock = (strength: string, config?: { of?: unknown }) => {
			const ofValue = config?.of
			lockOrder.push({ strength, ofTables: Array.isArray(ofValue) ? ofValue.length : ofValue ? 1 : 0 })
		}
		const baseRows = [
			{
				...baseRow,
				projectId: baseRow.id,
				userId: 'user-1',
				role: 'owner' as const,
			},
		]
		const fakeTx = {
			select: () => ({
				from: () => ({
					innerJoin: () => ({
						where: () => ({
							limit: () => ({
								for: async (strength: string, config?: { of?: unknown }) => {
									recordLock(strength, config)
									return baseRows
								},
							}),
						}),
					}),
				}),
			}),
			update: () => ({
				set: () => ({
					where: () => ({
						returning: async () => [{ ...baseRow, version: 4, deletedAt: new Date() }],
					}),
				}),
			}),
		}
		const fakeDb = {
			transaction: async <Result>(callback: (transaction: unknown) => Promise<Result>) => callback(fakeTx),
		} as unknown as Parameters<typeof ProjectsService.update>[0]

		await ProjectsService.update(fakeDb, 'user-1', baseRow.id, { expected_version: 3, name: 'No deadlock' })
		expect(lockOrder).toEqual([
			{ strength: 'update', ofTables: 1 },
			{ strength: 'share', ofTables: 2 },
		])

		lockOrder.length = 0
		await ProjectsService.remove(fakeDb, 'user-1', baseRow.id, 3)
		expect(lockOrder).toEqual([
			{ strength: 'update', ofTables: 1 },
			{ strength: 'share', ofTables: 2 },
		])
	})

	it('returns 404 over HTTP for foreign PATCH and DELETE on an archived project', async () => {
		const archivedProject = { ...baseRow, archivedAt: new Date('2026-12-22T00:00:00.000Z') }
		const { provider } = fakeProvider(
			[archivedProject],
			[{ projectId: archivedProject.id, userId: 'user-1', role: 'owner' }],
		)
		const foreignApp = createApp(provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const patchResponse = await foreignApp.handle(
			new Request(`http://localhost/projects/${archivedProject.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 3, name: 'Foreign' }),
			}),
		)
		expect(patchResponse.status).toBe(404)

		const deleteResponse = await foreignApp.handle(
			new Request(`http://localhost/projects/${archivedProject.id}?expected_version=3`, {
				method: 'DELETE',
			}),
		)
		expect(deleteResponse.status).toBe(404)
	})

	it('enforces API key read/write scope on projects routes before resource lookups', async () => {
		const { provider } = fakeProvider([baseRow], [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }])
		const readOnlyAgentApp = createApp(provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-ro',
				label: 'reader',
				permissions: { projects: ['read'] },
			}),
		})

		expect((await readOnlyAgentApp.handle(new Request('http://localhost/projects'))).status).toBe(200)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request('http://localhost/projects', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ name: 'Blocked' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}`, {
						method: 'PATCH',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 3, name: 'Foreign Write' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}?expected_version=3`, {
						method: 'DELETE',
					}),
				)
			).status,
		).toBe(403)

		const noReadAgentApp = createApp(provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-none',
				label: 'empty',
				permissions: {},
			}),
		})
		expect((await noReadAgentApp.handle(new Request('http://localhost/projects'))).status).toBe(403)
		expect((await noReadAgentApp.handle(new Request(`http://localhost/projects/${baseRow.id}`))).status).toBe(
			403,
		)
	})

	it('persists, preserves when omitted, clears to null, rejects teal with 422, and rejects archived color updates with 409', async () => {
		const { provider } = fakeProvider([{ ...baseRow, color: 'lavender', version: 1 }])
		const app = createApp(provider, { resolveActorOverride: async () => baseActor })

		const createdResponse = await app.handle(
			new Request('http://localhost/projects', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Colored', color: 'lavender' }),
			}),
		)
		expect(createdResponse.status).toBe(201)
		const created = await createdResponse.json()
		expect(created.color).toBe('lavender')

		const renamedResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 1, name: 'Renamed' }),
			}),
		)
		expect(renamedResponse.status).toBe(200)
		const renamed = await renamedResponse.json()
		expect(renamed.color).toBe('lavender')

		const clearedResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: renamed.version, color: null }),
			}),
		)
		expect(clearedResponse.status).toBe(200)
		expect((await clearedResponse.json()).color).toBeNull()

		const invalidColorResponse = await app.handle(
			new Request('http://localhost/projects', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ name: 'Teal', color: 'teal' }),
			}),
		)
		expect(invalidColorResponse.status).toBe(422)

		const archivedFake = fakeProvider([
			{ ...baseRow, color: 'lavender', archivedAt: new Date('2026-12-22T00:00:00.000Z'), version: 2 },
		])
		const archivedApp = createApp(archivedFake.provider, { resolveActorOverride: async () => baseActor })
		const archivedResponse = await archivedApp.handle(
			new Request(`http://localhost/projects/${baseRow.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 2, color: 'rose' }),
			}),
		)
		expect(archivedResponse.status).toBe(409)
	})
})
