import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import { NoteNotFoundError, NotesService, toNote } from '../../src/modules/notes/service'
import { ProjectArchivedError, ProjectNotFoundError } from '../../src/modules/projects/access'
import { ConflictError, UnprocessableError } from '../../src/utils/errors'
import { decodeCursor, PinnedUpdatedIdCursorSchema } from '../../src/utils/pagination'
import { baseActor, baseRow } from '../helpers'
import { baseLinkRow, baseNoteRow, createNotesLinksFakeProvider } from '../notes-links-helpers'

const OTHER_PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0002'
const ARCHIVED_PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0003'
const DELETED_PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0004'
const NOTE_ID_2 = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0302'
const NOTE_ID_3 = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0303'
const NOTE_ID_4 = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0304'

describe('toNote', () => {
	it('maps a note row to snake_case with ISO timestamps', () => {
		expect(toNote(baseNoteRow)).toEqual({
			id: baseNoteRow.id,
			project_id: baseRow.id,
			title: baseNoteRow.title,
			body_markdown: baseNoteRow.bodyMarkdown,
			color: null,
			pinned_at: null,
			is_context: false,
			created_by: 'human',
			created_by_label: null,
			created_at: '2026-12-20T10:00:00.000Z',
			updated_at: '2026-12-21T11:30:00.000Z',
			version: 1,
		})
	})
})

describe('NotesService', () => {
	it('lists global notes hiding archived and deleted projects by default and orders pinned then recent', async () => {
		const pinnedNote = {
			...baseNoteRow,
			id: NOTE_ID_2,
			pinnedAt: new Date('2026-12-22T00:00:00.000Z'),
			updatedAt: new Date('2026-12-19T00:00:00.000Z'),
		}
		const archivedProjectNote = {
			...baseNoteRow,
			id: NOTE_ID_3,
			projectId: ARCHIVED_PROJECT_ID,
			updatedAt: new Date('2026-12-23T00:00:00.000Z'),
		}
		const deletedProjectNote = { ...baseNoteRow, id: NOTE_ID_4, projectId: DELETED_PROJECT_ID }
		const fake = createNotesLinksFakeProvider({
			projects: [
				baseRow,
				{ ...baseRow, id: ARCHIVED_PROJECT_ID, archivedAt: new Date('2026-12-20T00:00:00.000Z') },
				{ ...baseRow, id: DELETED_PROJECT_ID, deletedAt: new Date('2026-12-20T00:00:00.000Z') },
			],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: ARCHIVED_PROJECT_ID, userId: 'user-1', role: 'owner' },
				{ projectId: DELETED_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			notes: [baseNoteRow, pinnedNote, archivedProjectNote, deletedProjectNote],
		})

		const defaultList = await NotesService.listGlobal(fake.db, 'user-1')
		expect(defaultList.items.map((note) => note.id)).toEqual([pinnedNote.id, baseNoteRow.id])
		expect(defaultList.next_cursor).toBeNull()

		const pageOne = await NotesService.listGlobal(fake.db, 'user-1', {
			includeArchivedProjects: true,
			limit: 1,
		})
		expect(pageOne.items.map((note) => note.id)).toEqual([pinnedNote.id])
		expect(pageOne.next_cursor).not.toBeNull()

		const pageTwo = await NotesService.listGlobal(fake.db, 'user-1', {
			includeArchivedProjects: true,
			limit: 2,
			cursor: pageOne.next_cursor ?? undefined,
		})
		expect(pageTwo.items.map((note) => note.id)).toEqual([archivedProjectNote.id, baseNoteRow.id])
		expect(pageTwo.next_cursor).toBeNull()

		await expect(NotesService.listGlobal(fake.db, 'user-1', { cursor: 'bad-cursor' })).rejects.toBeInstanceOf(
			UnprocessableError,
		)

		expect(await NotesService.listGlobal(fake.db, 'user-2')).toEqual({ items: [], next_cursor: null })
	})

	it('returns truncated body_preview without body_markdown in lists and full body_markdown on getById', async () => {
		const longBody = 'x'.repeat(400)
		const longNote = { ...baseNoteRow, bodyMarkdown: longBody }
		const fake = createNotesLinksFakeProvider({ notes: [longNote] })

		const globalPage = await NotesService.listGlobal(fake.db, 'user-1')
		expect(globalPage.items[0]?.body_preview).toBe('x'.repeat(240))
		expect('body_markdown' in (globalPage.items[0] ?? {})).toBe(false)

		const projectPage = await NotesService.listByProject(fake.db, 'user-1', baseRow.id)
		expect(projectPage.items[0]?.body_preview).toBe('x'.repeat(240))
		expect('body_markdown' in (projectPage.items[0] ?? {})).toBe(false)

		const detail = await NotesService.getById(fake.db, 'user-1', baseNoteRow.id)
		expect(detail.body_markdown).toBe(longBody)
	})

	it('preserves full microsecond timestamps in next_cursor without losing precision from Date.toISOString', async () => {
		const microUpdated = '2026-12-21T11:30:00.123456Z'
		const microPinned = '2026-12-22T08:00:00.654321Z'
		const fakeRows = [
			{
				...baseNoteRow,
				id: NOTE_ID_2,
				bodyPreview: 'first',
				pinnedAt: new Date(microPinned),
				updatedAt: new Date(microUpdated),
				pinnedAtCursor: microPinned,
				updatedAtCursor: microUpdated,
			},
			{
				...baseNoteRow,
				id: NOTE_ID_3,
				bodyPreview: 'second',
				pinnedAt: null,
				updatedAt: new Date('2026-12-20T00:00:00.000Z'),
				pinnedAtCursor: null,
				updatedAtCursor: '2026-12-20T00:00:00.000000Z',
			},
		]
		const fakeDb = {
			select: () => ({
				from: () => ({
					innerJoin: () => ({
						innerJoin: () => ({
							where: () => ({
								orderBy: () => ({
									limit: async () => fakeRows,
								}),
							}),
						}),
					}),
				}),
			}),
		} as unknown as Parameters<typeof NotesService.listGlobal>[0]

		const page = await NotesService.listGlobal(fakeDb, 'user-1', { limit: 1 })
		expect(page.next_cursor).not.toBeNull()
		const decoded = decodeCursor(page.next_cursor ?? '', PinnedUpdatedIdCursorSchema)
		expect(decoded.pinned_at).toBe(microPinned)
		expect(decoded.updated_at).toBe(microUpdated)
		expect(page.items[0]?.updated_at).toBe('2026-12-21T11:30:00.123Z')
	})

	it('enforces archived project read-only on note mutations and move while keeping foreign 404', async () => {
		const archivedProject = {
			...baseRow,
			id: ARCHIVED_PROJECT_ID,
			name: 'Archived',
			archivedAt: new Date('2026-12-22T00:00:00.000Z'),
		}
		const archivedNote = { ...baseNoteRow, id: NOTE_ID_2, projectId: ARCHIVED_PROJECT_ID }
		const fake = createNotesLinksFakeProvider({
			projects: [baseRow, archivedProject],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: ARCHIVED_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			notes: [baseNoteRow, archivedNote],
			links: [baseLinkRow],
		})

		expect((await NotesService.listByProject(fake.db, 'user-1', ARCHIVED_PROJECT_ID)).items).toHaveLength(1)
		expect((await NotesService.getById(fake.db, 'user-1', archivedNote.id)).id).toBe(archivedNote.id)

		await expect(
			NotesService.create(fake.db, ARCHIVED_PROJECT_ID, { title: 'Blocked' }, baseActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(
			NotesService.update(fake.db, 'user-1', archivedNote.id, { expected_version: 1, title: 'Blocked' }),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(NotesService.remove(fake.db, 'user-1', archivedNote.id, 1)).rejects.toBeInstanceOf(
			ProjectArchivedError,
		)
		await expect(
			NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
				expected_version: 1,
				target_project_id: ARCHIVED_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		expect(fake.links[0]?.deletedAt).toBeNull()
		await expect(
			NotesService.move(fake.db, 'user-1', archivedNote.id, {
				expected_version: 1,
				target_project_id: baseRow.id,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)

		await expect(
			NotesService.create(
				fake.db,
				ARCHIVED_PROJECT_ID,
				{ title: 'Foreign' },
				{ ...baseActor, userId: 'user-2' },
			),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		await expect(
			NotesService.update(fake.db, 'user-2', archivedNote.id, { expected_version: 99, title: 'Foreign' }),
		).rejects.toBeInstanceOf(NoteNotFoundError)
	})

	it('lists project notes ordered pinned then recent, checks membership, and hides soft-deleted projects', async () => {
		const newerUnpinned = {
			...baseNoteRow,
			id: NOTE_ID_2,
			updatedAt: new Date('2026-12-24T00:00:00.000Z'),
		}
		const pinnedOlder = {
			...baseNoteRow,
			id: NOTE_ID_3,
			pinnedAt: new Date('2026-12-20T00:00:00.000Z'),
			updatedAt: new Date('2026-12-18T00:00:00.000Z'),
		}
		const fake = createNotesLinksFakeProvider({ notes: [baseNoteRow, newerUnpinned, pinnedOlder] })
		const list = await NotesService.listByProject(fake.db, 'user-1', baseRow.id)
		expect(list.items.map((note) => note.id)).toEqual([pinnedOlder.id, newerUnpinned.id, baseNoteRow.id])
		expect(list.next_cursor).toBeNull()

		const projectPageOne = await NotesService.listByProject(fake.db, 'user-1', baseRow.id, { limit: 1 })
		expect(projectPageOne.items.map((note) => note.id)).toEqual([pinnedOlder.id])
		expect(projectPageOne.next_cursor).not.toBeNull()

		const projectPageTwo = await NotesService.listByProject(fake.db, 'user-1', baseRow.id, {
			limit: 2,
			cursor: projectPageOne.next_cursor ?? undefined,
		})
		expect(projectPageTwo.items.map((note) => note.id)).toEqual([newerUnpinned.id, baseNoteRow.id])
		expect(projectPageTwo.next_cursor).toBeNull()
		await expect(NotesService.listByProject(fake.db, 'user-2', baseRow.id)).rejects.toBeInstanceOf(
			ProjectNotFoundError,
		)
		await expect(NotesService.getById(fake.db, 'user-2', baseNoteRow.id)).rejects.toBeInstanceOf(
			NoteNotFoundError,
		)

		const deletedFake = createNotesLinksFakeProvider({
			projects: [{ ...baseRow, deletedAt: new Date('2026-12-22T00:00:00.000Z') }],
			notes: [baseNoteRow],
		})
		await expect(NotesService.listByProject(deletedFake.db, 'user-1', baseRow.id)).rejects.toBeInstanceOf(
			ProjectNotFoundError,
		)
		await expect(NotesService.getById(deletedFake.db, 'user-1', baseNoteRow.id)).rejects.toBeInstanceOf(
			NoteNotFoundError,
		)
	})

	it('creates and updates notes preserving body_markdown verbatim, pinned_at, and unpinning', async () => {
		const rawMarkdown = '  # Title\n\n  indented line\n'
		const fake = createNotesLinksFakeProvider({ notes: [] })
		const agentActor = { userId: 'user-1', kind: 'agent' as const, apiKeyId: 'key-1', label: 'claude' }

		const created = await NotesService.create(
			fake.db,
			baseRow.id,
			{ title: 'Raw Note', body_markdown: rawMarkdown, pinned: true },
			agentActor,
		)
		expect(created.body_markdown).toBe(rawMarkdown)
		expect(created.pinned_at).not.toBeNull()
		expect(created.created_by).toBe('agent')
		expect(created.created_by_label).toBe('claude')

		const updated = await NotesService.update(fake.db, 'user-1', created.id, {
			expected_version: 1,
			body_markdown: `${rawMarkdown}\n`,
			pinned: true,
		})
		expect(updated.body_markdown).toBe(`${rawMarkdown}\n`)
		expect(updated.pinned_at).toBe(created.pinned_at)
		expect(updated.version).toBe(2)

		const unpinned = await NotesService.update(fake.db, 'user-1', created.id, {
			expected_version: 2,
			pinned: false,
		})
		expect(unpinned.pinned_at).toBeNull()
		expect(unpinned.version).toBe(3)

		await expect(
			NotesService.update(fake.db, 'user-1', created.id, { expected_version: 1, title: 'Stale' }),
		).rejects.toBeInstanceOf(ConflictError)
		await expect(
			NotesService.update(fake.db, 'user-2', created.id, { expected_version: 99, title: 'Foreign' }),
		).rejects.toBeInstanceOf(NoteNotFoundError)
		await expect(
			NotesService.create(fake.db, baseRow.id, { title: 'Nope' }, { ...baseActor, userId: 'user-2' }),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
	})

	it('acquires FOR SHARE on project before FOR UPDATE on note during update and remove', async () => {
		const lockOrder: Array<{ strength: string; ofTables: number }> = []
		const fakeRows = [
			{
				...baseNoteRow,
				projectId: baseRow.id,
				userId: 'user-1',
				role: 'owner' as const,
				archivedAt: null,
			},
		]
		const selectStub = () => ({
			from: () => {
				const chain = {
					innerJoin: () => chain,
					where: () => ({
						limit: () =>
							Object.assign(Promise.resolve(fakeRows), {
								for: async (strength: string, config?: { of?: unknown }) => {
									const ofValue = config?.of
									lockOrder.push({
										strength,
										ofTables: Array.isArray(ofValue) ? ofValue.length : ofValue ? 1 : 0,
									})
									return fakeRows
								},
							}),
					}),
				}
				return chain
			},
		})
		const fakeDb = {
			select: selectStub,
			transaction: async <Result>(callback: (transaction: unknown) => Promise<Result>) =>
				callback({
					select: selectStub,
					update: () => ({
						set: () => ({
							where: () =>
								Object.assign(Promise.resolve([]), {
									returning: async () => [{ ...baseNoteRow, version: 2, deletedAt: new Date() }],
								}),
						}),
					}),
				}),
		} as unknown as Parameters<typeof NotesService.update>[0]

		await NotesService.update(fakeDb, 'user-1', baseNoteRow.id, { expected_version: 1, title: 'Ordered' })
		expect(lockOrder).toEqual([
			{ strength: 'share', ofTables: 2 },
			{ strength: 'update', ofTables: 1 },
		])

		lockOrder.length = 0
		await NotesService.remove(fakeDb, 'user-1', baseNoteRow.id, 1)
		expect(lockOrder).toEqual([
			{ strength: 'share', ofTables: 2 },
			{ strength: 'update', ofTables: 1 },
		])
	})

	it('moves a note after soft-deleting active links and rolls back on stale version or project deletion', async () => {
		const fake = createNotesLinksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})

		await expect(
			NotesService.move(fake.db, 'user-2', baseNoteRow.id, {
				expected_version: 99,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(NoteNotFoundError)

		const foreignTargetFake = createNotesLinksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Foreign Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-2', role: 'owner' },
			],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})
		await expect(
			NotesService.move(foreignTargetFake.db, 'user-1', baseNoteRow.id, {
				expected_version: 99,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)

		await expect(
			NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
				expected_version: 1,
				target_project_id: baseRow.id,
			}),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
				expected_version: 99,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ConflictError)
		expect(fake.links[0]?.deletedAt).toBeNull()

		const originalTransaction = fake.db.transaction
		const interceptTransaction = (mutateBeforeCommit: () => void) => {
			fake.db.transaction = (async (callback: Parameters<typeof originalTransaction>[0]) => {
				mutateBeforeCommit()
				return originalTransaction(callback)
			}) as typeof fake.db.transaction
		}

		interceptTransaction(() => {
			if (fake.notes[0]) fake.notes[0].version = 2
		})
		await expect(
			NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ConflictError)
		expect(fake.links[0]?.deletedAt).toBeNull()
		if (fake.notes[0]) fake.notes[0].version = 1

		interceptTransaction(() => {
			if (fake.projects[1]) fake.projects[1].deletedAt = new Date('2026-12-23T00:00:00.000Z')
		})
		await expect(
			NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		expect(fake.links[0]?.deletedAt).toBeNull()
		if (fake.projects[1]) fake.projects[1].deletedAt = null
		fake.db.transaction = originalTransaction

		const moved = await NotesService.move(fake.db, 'user-1', baseNoteRow.id, {
			expected_version: 1,
			target_project_id: OTHER_PROJECT_ID,
		})
		expect(moved.project_id).toBe(OTHER_PROJECT_ID)
		expect(moved.version).toBe(2)
		expect(fake.links[0]?.deletedAt).not.toBeNull()
	})

	it('soft-deletes a note and its active links atomically', async () => {
		const fake = createNotesLinksFakeProvider({
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})

		await expect(NotesService.remove(fake.db, 'user-2', baseNoteRow.id, 99)).rejects.toBeInstanceOf(
			NoteNotFoundError,
		)
		await expect(NotesService.remove(fake.db, 'user-1', baseNoteRow.id, 99)).rejects.toBeInstanceOf(
			ConflictError,
		)
		expect(fake.links[0]?.deletedAt).toBeNull()

		const deleted = await NotesService.remove(fake.db, 'user-1', baseNoteRow.id, 1)
		expect(deleted.id).toBe(baseNoteRow.id)
		expect(deleted.version).toBe(2)
		expect(fake.notes[0]?.deletedAt).not.toBeNull()
		expect(fake.links[0]?.deletedAt).not.toBeNull()
	})
})

describe('notes routes', () => {
	it('enforces 200/201, 401, 404, 409, 422, snake_case keys, and handle release across all 7 note routes', async () => {
		const archivedNote = {
			...baseNoteRow,
			id: NOTE_ID_2,
			projectId: ARCHIVED_PROJECT_ID,
		}
		const fake = createNotesLinksFakeProvider({
			projects: [
				baseRow,
				{ ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' },
				{
					...baseRow,
					id: ARCHIVED_PROJECT_ID,
					name: 'Archived',
					archivedAt: new Date('2026-12-20T00:00:00.000Z'),
				},
			],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
				{ projectId: ARCHIVED_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			notes: [baseNoteRow, archivedNote],
			links: [baseLinkRow],
		})
		const ownerApp = createApp(fake.provider, { resolveActorOverride: async () => baseActor })
		const foreignApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const anonymousApp = createApp(fake.provider, { resolveActorOverride: async () => null })

		const routeRequests = [
			() => new Request('http://localhost/notes'),
			() => new Request(`http://localhost/projects/${baseRow.id}/notes`),
			() =>
				new Request(`http://localhost/projects/${baseRow.id}/notes`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ title: 'Note' }),
				}),
			() => new Request(`http://localhost/notes/${baseNoteRow.id}`),
			() =>
				new Request(`http://localhost/notes/${baseNoteRow.id}`, {
					method: 'PATCH',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ expected_version: 99, title: 'Foreign' }),
				}),
			() => new Request(`http://localhost/notes/${baseNoteRow.id}?expected_version=99`, { method: 'DELETE' }),
			() =>
				new Request(`http://localhost/notes/${baseNoteRow.id}/move`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ expected_version: 99, target_project_id: OTHER_PROJECT_ID }),
				}),
		]

		for (const makeRequest of routeRequests) {
			expect((await anonymousApp.handle(makeRequest())).status).toBe(401)
		}
		for (const makeRequest of routeRequests.slice(1)) {
			expect((await foreignApp.handle(makeRequest())).status).toBe(404)
		}

		const defaultGlobalResponse = await ownerApp.handle(new Request('http://localhost/notes'))
		expect(defaultGlobalResponse.status).toBe(200)
		const defaultGlobalBody = await defaultGlobalResponse.json()
		expect(defaultGlobalBody.items.map((note: { id: string }) => note.id)).toEqual([baseNoteRow.id])
		expect(defaultGlobalBody.next_cursor).toBeNull()
		expect('body_markdown' in defaultGlobalBody.items[0]).toBe(false)
		expect(typeof defaultGlobalBody.items[0].body_preview).toBe('string')

		const falseArchivedResponse = await ownerApp.handle(
			new Request('http://localhost/notes?include_archived_projects=false'),
		)
		expect(falseArchivedResponse.status).toBe(200)
		expect((await falseArchivedResponse.json()).items.map((note: { id: string }) => note.id)).toEqual([
			baseNoteRow.id,
		])

		const trueArchivedResponse = await ownerApp.handle(
			new Request('http://localhost/notes?include_archived_projects=true'),
		)
		expect(trueArchivedResponse.status).toBe(200)
		expect((await trueArchivedResponse.json()).items.map((note: { id: string }) => note.id)).toEqual([
			archivedNote.id,
			baseNoteRow.id,
		])

		expect(
			(await ownerApp.handle(new Request('http://localhost/notes?include_archived_projects=yes'))).status,
		).toBe(422)
		expect((await ownerApp.handle(new Request('http://localhost/notes?cursor=invalid'))).status).toBe(422)

		expect((await ownerApp.handle(new Request(`http://localhost/projects/${baseRow.id}/notes`))).status).toBe(
			200,
		)
		const createResponse = await ownerApp.handle(
			new Request(`http://localhost/projects/${baseRow.id}/notes`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ title: 'Created', body_markdown: '  keep\n' }),
			}),
		)
		const created = await createResponse.json()
		expect(createResponse.status).toBe(201)
		expect(created.body_markdown).toBe('  keep\n')
		for (const forbiddenKey of [
			'projectId',
			'pinnedAt',
			'createdBy',
			'createdByLabel',
			'createdAt',
			'updatedAt',
		]) {
			expect(Object.keys(created)).not.toContain(forbiddenKey)
		}

		expect((await ownerApp.handle(new Request(`http://localhost/notes/${created.id}`))).status).toBe(200)
		expect((await ownerApp.handle(new Request('http://localhost/notes/not-a-uuid'))).status).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${created.id}`, {
						method: 'PATCH',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1 }),
					}),
				)
			).status,
		).toBe(422)

		const patchResponse = await ownerApp.handle(
			new Request(`http://localhost/notes/${created.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 1, title: 'Updated' }),
			}),
		)
		expect(patchResponse.status).toBe(200)
		expect((await patchResponse.json()).version).toBe(2)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${created.id}`, {
						method: 'PATCH',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1, title: 'Stale' }),
					}),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${created.id}?expected_version=0`, { method: 'DELETE' }),
				)
			).status,
		).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${created.id}?expected_version=99`, { method: 'DELETE' }),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${baseNoteRow.id}/move`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 99, target_project_id: OTHER_PROJECT_ID }),
					}),
				)
			).status,
		).toBe(409)
		expect(fake.links[0]?.deletedAt).toBeNull()
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${baseNoteRow.id}/move`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1, target_project_id: OTHER_PROJECT_ID }),
					}),
				)
			).status,
		).toBe(200)
		expect(fake.links[0]?.deletedAt).not.toBeNull()
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/notes/${created.id}?expected_version=2`, { method: 'DELETE' }),
				)
			).status,
		).toBe(200)
		expect(fake.counters.acquired).toBe(fake.counters.released)
	})

	it('enforces API key read/write scope on notes routes before resource lookups', async () => {
		const fake = createNotesLinksFakeProvider({ notes: [baseNoteRow] })
		const readOnlyAgentApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-ro',
				label: 'reader',
				permissions: { notes: ['read'] },
			}),
		})

		expect((await readOnlyAgentApp.handle(new Request('http://localhost/notes'))).status).toBe(200)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/notes`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ title: 'Blocked' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/notes/${baseNoteRow.id}`, {
						method: 'PATCH',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1, title: 'Foreign Write' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/notes/${baseNoteRow.id}?expected_version=1`, {
						method: 'DELETE',
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/notes/${baseNoteRow.id}/move`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1, target_project_id: OTHER_PROJECT_ID }),
					}),
				)
			).status,
		).toBe(403)

		const noReadAgentApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-none',
				label: 'empty',
				permissions: { tasks: ['read'] },
			}),
		})
		expect((await noReadAgentApp.handle(new Request('http://localhost/notes'))).status).toBe(403)
		expect(
			(await noReadAgentApp.handle(new Request(`http://localhost/projects/${baseRow.id}/notes`))).status,
		).toBe(403)
		expect(
			(await noReadAgentApp.handle(new Request(`http://localhost/notes/${baseNoteRow.id}`))).status,
		).toBe(403)
	})

	it('persists, preserves when omitted, and clears note color', async () => {
		const fake = createNotesLinksFakeProvider({
			projects: [baseRow],
			members: [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }],
			notes: [],
		})
		const created = await NotesService.create(
			fake.db,
			baseRow.id,
			{ title: 'Colored note', color: 'rose' },
			baseActor,
		)
		expect(created.color).toBe('rose')

		const renamed = await NotesService.update(fake.db, 'user-1', created.id, {
			expected_version: created.version,
			title: 'Renamed note',
		})
		expect(renamed.color).toBe('rose')

		const cleared = await NotesService.update(fake.db, 'user-1', created.id, {
			expected_version: renamed.version,
			color: null,
		})
		expect(cleared.color).toBeNull()
	})
})
