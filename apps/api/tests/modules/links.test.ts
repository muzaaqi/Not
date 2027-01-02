import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import {
	LinkNotFoundError,
	LinksService,
	LinkTargetNotFoundError,
	toTaskNoteLink,
} from '../../src/modules/links/service'
import { NoteNotFoundError } from '../../src/modules/notes/service'
import { ProjectArchivedError } from '../../src/modules/projects/access'
import { TaskNotFoundError } from '../../src/modules/tasks/service'
import { ConflictError, UnprocessableError } from '../../src/utils/errors'
import { baseActor, baseRow, baseTaskRow } from '../helpers'
import { baseLinkRow, baseNoteRow, createNotesLinksFakeProvider } from '../notes-links-helpers'

const OTHER_PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0002'
const OTHER_NOTE_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0302'
const DELETED_NOTE_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0303'
const OTHER_TASK_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0102'
const DELETED_TASK_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0103'
const CROSS_PROJECT_NOTE_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0304'

describe('toTaskNoteLink', () => {
	it('maps a link row to snake_case with ISO timestamps', () => {
		expect(toTaskNoteLink(baseLinkRow)).toEqual({
			id: baseLinkRow.id,
			project_id: baseRow.id,
			task_id: baseTaskRow.id,
			note_id: baseNoteRow.id,
			created_by: 'human',
			created_by_label: null,
			created_at: '2026-12-20T10:00:00.000Z',
			updated_at: '2026-12-21T11:30:00.000Z',
			version: 1,
		})
	})
})

describe('LinksService', () => {
	it('lists active linked entities only and isolates by project_id', async () => {
		const activeUnlinkedNote = { ...baseNoteRow, id: OTHER_NOTE_ID }
		const deletedNote = {
			...baseNoteRow,
			id: DELETED_NOTE_ID,
			deletedAt: new Date('2026-12-22T00:00:00.000Z'),
		}
		const deletedTask = {
			...baseTaskRow,
			id: DELETED_TASK_ID,
			deletedAt: new Date('2026-12-22T00:00:00.000Z'),
		}
		const crossProjectNote = {
			...baseNoteRow,
			id: CROSS_PROJECT_NOTE_ID,
			projectId: OTHER_PROJECT_ID,
		}
		const deletedLink = {
			...baseLinkRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0402',
			noteId: OTHER_NOTE_ID,
			deletedAt: new Date('2026-12-22T00:00:00.000Z'),
		}
		const linkToDeletedNote = {
			...baseLinkRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0403',
			noteId: DELETED_NOTE_ID,
		}
		const linkToDeletedTask = {
			...baseLinkRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0404',
			taskId: DELETED_TASK_ID,
		}
		const staleCrossProjectLink = {
			...baseLinkRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0405',
			noteId: CROSS_PROJECT_NOTE_ID,
			projectId: OTHER_PROJECT_ID,
		}
		const fake = createNotesLinksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Second' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, deletedTask],
			notes: [baseNoteRow, activeUnlinkedNote, deletedNote, crossProjectNote],
			links: [baseLinkRow, deletedLink, linkToDeletedNote, linkToDeletedTask, staleCrossProjectLink],
		})

		const notesForTask = await LinksService.listNotesForTask(fake.db, 'user-1', baseTaskRow.id)
		expect(notesForTask.items.map((note) => note.id)).toEqual([baseNoteRow.id])
		expect(notesForTask.items[0]?.link_id).toBe(baseLinkRow.id)
		expect(notesForTask.items[0]?.link_version).toBe(baseLinkRow.version)
		expect(notesForTask.next_cursor).toBeNull()
		expect('body_markdown' in (notesForTask.items[0] ?? {})).toBe(false)
		expect(typeof notesForTask.items[0]?.body_preview).toBe('string')

		const tasksForNote = await LinksService.listTasksForNote(fake.db, 'user-1', baseNoteRow.id)
		expect(tasksForNote.items.map((task) => task.id)).toEqual([baseTaskRow.id])
		expect(tasksForNote.items[0]?.link_id).toBe(baseLinkRow.id)
		expect(tasksForNote.items[0]?.link_version).toBe(baseLinkRow.version)
		expect(tasksForNote.next_cursor).toBeNull()

		const firstNote = notesForTask.items[0]
		expect(firstNote).toBeDefined()
		if (firstNote) {
			const deleted = await LinksService.remove(fake.db, 'user-1', firstNote.link_id, firstNote.link_version)
			expect(deleted.id).toBe(baseLinkRow.id)
		}

		await expect(LinksService.listNotesForTask(fake.db, 'user-2', baseTaskRow.id)).rejects.toBeInstanceOf(
			TaskNotFoundError,
		)
		await expect(LinksService.listTasksForNote(fake.db, 'user-2', baseNoteRow.id)).rejects.toBeInstanceOf(
			NoteNotFoundError,
		)

		const deletedProjectFake = createNotesLinksFakeProvider({
			projects: [{ ...baseRow, deletedAt: new Date('2026-12-22T00:00:00.000Z') }],
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})
		await expect(
			LinksService.listNotesForTask(deletedProjectFake.db, 'user-1', baseTaskRow.id),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		await expect(
			LinksService.listTasksForNote(deletedProjectFake.db, 'user-1', baseNoteRow.id),
		).rejects.toBeInstanceOf(NoteNotFoundError)
	})

	it('creates a link in the same project and rejects foreign, cross-project, and duplicate links', async () => {
		const otherProjectNote = { ...baseNoteRow, id: OTHER_NOTE_ID, projectId: OTHER_PROJECT_ID }
		const otherUserTask = {
			...baseTaskRow,
			id: OTHER_TASK_ID,
			projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099',
		}
		const fake = createNotesLinksFakeProvider({
			projects: [
				baseRow,
				{ ...baseRow, id: OTHER_PROJECT_ID, name: 'Second' },
				{ ...baseRow, id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099', name: 'Foreign' },
			],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
				{ projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099', userId: 'user-2', role: 'owner' },
			],
			tasks: [baseTaskRow, otherUserTask],
			notes: [baseNoteRow, otherProjectNote],
			links: [],
		})
		const agentActor = { userId: 'user-1', kind: 'agent' as const, apiKeyId: 'key-1', label: 'codex' }

		const created = await LinksService.create(
			fake.db,
			{ task_id: baseTaskRow.id, note_id: baseNoteRow.id },
			agentActor,
		)
		expect(created.project_id).toBe(baseRow.id)
		expect(created.created_by).toBe('agent')
		expect(created.created_by_label).toBe('codex')

		await expect(
			LinksService.create(fake.db, { task_id: baseTaskRow.id, note_id: baseNoteRow.id }, baseActor),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			LinksService.create(fake.db, { task_id: baseTaskRow.id, note_id: otherProjectNote.id }, baseActor),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			LinksService.create(fake.db, { task_id: otherUserTask.id, note_id: baseNoteRow.id }, baseActor),
		).rejects.toBeInstanceOf(TaskNotFoundError)

		const foreignNote = {
			...baseNoteRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0399',
			projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099',
		}
		const foreignNoteFake = createNotesLinksFakeProvider({
			projects: [baseRow, { ...baseRow, id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099', name: 'Foreign' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0099', userId: 'user-2', role: 'owner' },
			],
			tasks: [baseTaskRow],
			notes: [foreignNote],
			links: [],
		})
		await expect(
			LinksService.create(
				foreignNoteFake.db,
				{ task_id: baseTaskRow.id, note_id: foreignNote.id },
				baseActor,
			),
		).rejects.toBeInstanceOf(NoteNotFoundError)

		await expect(
			LinksService.create(
				fake.db,
				{ task_id: baseTaskRow.id, note_id: baseNoteRow.id },
				{ ...baseActor, userId: 'user-2' },
			),
		).rejects.toBeInstanceOf(TaskNotFoundError)
	})

	it('maps concurrent P0001 trigger errors in create and createNoteFromTask to 409 or 404', async () => {
		const triggerErrorFake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [],
		})
		triggerErrorFake.db.transaction = (async () => {
			throw {
				cause: {
					code: 'P0001',
					message: 'task and note must belong to the same project as the link',
				},
			}
		}) as typeof triggerErrorFake.db.transaction
		await expect(
			LinksService.create(
				triggerErrorFake.db,
				{ task_id: baseTaskRow.id, note_id: baseNoteRow.id },
				baseActor,
			),
		).rejects.toBeInstanceOf(ConflictError)

		triggerErrorFake.db.transaction = (async () => {
			throw {
				cause: {
					code: 'P0001',
					message: 'task_note_links references missing or deleted task or note',
				},
			}
		}) as typeof triggerErrorFake.db.transaction
		await expect(
			LinksService.createNoteFromTask(triggerErrorFake.db, baseTaskRow.id, { title: 'Race' }, baseActor),
		).rejects.toBeInstanceOf(LinkTargetNotFoundError)

		const projectDeletedFake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [],
			links: [],
		})
		const originalTransaction = projectDeletedFake.db.transaction
		projectDeletedFake.db.transaction = (async (callback: Parameters<typeof originalTransaction>[0]) => {
			if (projectDeletedFake.projects[0]) {
				projectDeletedFake.projects[0].deletedAt = new Date('2026-12-22T00:00:00.000Z')
			}
			return originalTransaction(callback)
		}) as typeof projectDeletedFake.db.transaction
		await expect(
			LinksService.createNoteFromTask(projectDeletedFake.db, baseTaskRow.id, { title: 'Race' }, baseActor),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		expect(projectDeletedFake.notes).toHaveLength(0)
	})

	it('creates a note in the task project and links it atomically (R5)', async () => {
		const fake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [],
			links: [],
		})
		const rawMarkdown = '  Draft\n- [ ] Check\n'

		const result = await LinksService.createNoteFromTask(
			fake.db,
			baseTaskRow.id,
			{ title: 'Linked note', body_markdown: rawMarkdown },
			baseActor,
		)
		expect(result.note.project_id).toBe(baseRow.id)
		expect(result.note.body_markdown).toBe(rawMarkdown)
		expect(result.link.project_id).toBe(baseRow.id)
		expect(result.link.task_id).toBe(baseTaskRow.id)
		expect(result.link.note_id).toBe(result.note.id)

		const foreignFake = createNotesLinksFakeProvider({ tasks: [baseTaskRow], notes: [], links: [] })
		await expect(
			LinksService.createNoteFromTask(
				foreignFake.db,
				baseTaskRow.id,
				{ title: 'Unauthorized' },
				{ ...baseActor, userId: 'user-2' },
			),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		expect(foreignFake.notes).toHaveLength(0)

		const racingFake = createNotesLinksFakeProvider({ tasks: [baseTaskRow], notes: [], links: [] })
		const originalTransaction = racingFake.db.transaction
		racingFake.db.transaction = (async (callback: Parameters<typeof originalTransaction>[0]) => {
			if (racingFake.tasks[0]) racingFake.tasks[0].deletedAt = new Date('2026-12-22T00:00:00.000Z')
			return originalTransaction(callback)
		}) as typeof racingFake.db.transaction
		await expect(
			LinksService.createNoteFromTask(racingFake.db, baseTaskRow.id, { title: 'Race' }, baseActor),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		expect(racingFake.notes).toHaveLength(0)
	})

	it('soft-deletes a link with membership check and expected_version', async () => {
		const fake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})

		await expect(LinksService.remove(fake.db, 'user-2', baseLinkRow.id, 99)).rejects.toBeInstanceOf(
			LinkNotFoundError,
		)
		await expect(LinksService.remove(fake.db, 'user-1', baseLinkRow.id, 99)).rejects.toBeInstanceOf(
			ConflictError,
		)

		const deleted = await LinksService.remove(fake.db, 'user-1', baseLinkRow.id, 1)
		expect(deleted.id).toBe(baseLinkRow.id)
		expect(deleted.version).toBe(2)
		expect(fake.links[0]?.deletedAt).not.toBeNull()
	})

	it('enforces archived project read-only on link create, createNoteFromTask, and remove', async () => {
		const archivedFake = createNotesLinksFakeProvider({
			projects: [{ ...baseRow, archivedAt: new Date('2026-12-22T00:00:00.000Z') }],
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})

		expect(
			(await LinksService.listNotesForTask(archivedFake.db, 'user-1', baseTaskRow.id)).items,
		).toHaveLength(1)
		expect(
			(await LinksService.listTasksForNote(archivedFake.db, 'user-1', baseNoteRow.id)).items,
		).toHaveLength(1)

		await expect(
			LinksService.create(archivedFake.db, { task_id: baseTaskRow.id, note_id: baseNoteRow.id }, baseActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(
			LinksService.createNoteFromTask(archivedFake.db, baseTaskRow.id, { title: 'Blocked' }, baseActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(LinksService.remove(archivedFake.db, 'user-1', baseLinkRow.id, 1)).rejects.toBeInstanceOf(
			ProjectArchivedError,
		)
		expect(archivedFake.links[0]?.deletedAt).toBeNull()
		expect(archivedFake.notes).toHaveLength(1)

		await expect(
			LinksService.create(
				archivedFake.db,
				{ task_id: baseTaskRow.id, note_id: baseNoteRow.id },
				{ ...baseActor, userId: 'user-2' },
			),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		await expect(
			LinksService.createNoteFromTask(
				archivedFake.db,
				baseTaskRow.id,
				{ title: 'Foreign' },
				{ ...baseActor, userId: 'user-2' },
			),
		).rejects.toBeInstanceOf(TaskNotFoundError)
		await expect(LinksService.remove(archivedFake.db, 'user-2', baseLinkRow.id, 1)).rejects.toBeInstanceOf(
			LinkNotFoundError,
		)
	})

	it('paginates linked notes across NULLS LAST, linked tasks by position, and rejects invalid cursor on empty lists', async () => {
		const pinnedLinkedNote = {
			...baseNoteRow,
			id: OTHER_NOTE_ID,
			pinnedAt: new Date('2026-12-22T00:00:00.000Z'),
			updatedAt: new Date('2026-12-18T00:00:00.000Z'),
		}
		const secondLinkedTask = {
			...baseTaskRow,
			id: OTHER_TASK_ID,
			position: 2048,
		}
		const fake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow, secondLinkedTask],
			notes: [baseNoteRow, pinnedLinkedNote],
			links: [
				baseLinkRow,
				{ ...baseLinkRow, id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0402', noteId: OTHER_NOTE_ID },
				{ ...baseLinkRow, id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0403', taskId: OTHER_TASK_ID },
			],
		})

		const notePageOne = await LinksService.listNotesForTask(fake.db, 'user-1', baseTaskRow.id, { limit: 1 })
		expect(notePageOne.items.map((note) => note.id)).toEqual([pinnedLinkedNote.id])
		expect(notePageOne.next_cursor).not.toBeNull()
		const notePageTwo = await LinksService.listNotesForTask(fake.db, 'user-1', baseTaskRow.id, {
			limit: 1,
			cursor: notePageOne.next_cursor ?? undefined,
		})
		expect(notePageTwo.items.map((note) => note.id)).toEqual([baseNoteRow.id])
		expect(notePageTwo.next_cursor).toBeNull()

		const taskPageOne = await LinksService.listTasksForNote(fake.db, 'user-1', baseNoteRow.id, { limit: 1 })
		expect(taskPageOne.items.map((task) => task.id)).toEqual([baseTaskRow.id])
		expect(taskPageOne.next_cursor).not.toBeNull()
		const taskPageTwo = await LinksService.listTasksForNote(fake.db, 'user-1', baseNoteRow.id, {
			limit: 1,
			cursor: taskPageOne.next_cursor ?? undefined,
		})
		expect(taskPageTwo.items.map((task) => task.id)).toEqual([secondLinkedTask.id])
		expect(taskPageTwo.next_cursor).toBeNull()

		const emptyLinksFake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [],
		})
		await expect(
			LinksService.listNotesForTask(emptyLinksFake.db, 'user-1', baseTaskRow.id, { cursor: 'bad-cursor' }),
		).rejects.toBeInstanceOf(UnprocessableError)
		await expect(
			LinksService.listTasksForNote(emptyLinksFake.db, 'user-1', baseNoteRow.id, { cursor: 'bad-cursor' }),
		).rejects.toBeInstanceOf(UnprocessableError)
	})
})

describe('links routes', () => {
	it('enforces 200/201, 401, 404, 409, 422, snake_case keys, and handle release across all 5 link routes', async () => {
		const otherProjectNote = { ...baseNoteRow, id: OTHER_NOTE_ID, projectId: OTHER_PROJECT_ID }
		const fake = createNotesLinksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Second' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow],
			notes: [baseNoteRow, otherProjectNote],
			links: [baseLinkRow],
		})
		const ownerApp = createApp(fake.provider, { resolveActorOverride: async () => baseActor })
		const foreignApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const anonymousApp = createApp(fake.provider, { resolveActorOverride: async () => null })

		const routeRequests = [
			() => new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`),
			() =>
				new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ title: 'From task' }),
				}),
			() => new Request(`http://localhost/notes/${baseNoteRow.id}/tasks`),
			() =>
				new Request('http://localhost/links', {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ task_id: baseTaskRow.id, note_id: baseNoteRow.id }),
				}),
			() => new Request(`http://localhost/links/${baseLinkRow.id}?expected_version=1`, { method: 'DELETE' }),
		]

		for (const makeRequest of routeRequests) {
			expect((await anonymousApp.handle(makeRequest())).status).toBe(401)
			expect((await foreignApp.handle(makeRequest())).status).toBe(404)
		}

		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/links/${baseLinkRow.id}?expected_version=1`, { method: 'DELETE' }),
				)
			).status,
		).toBe(200)

		expect((await ownerApp.handle(new Request('http://localhost/tasks/not-a-uuid/notes'))).status).toBe(422)
		const createLinkResponse = await ownerApp.handle(
			new Request('http://localhost/links', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ task_id: baseTaskRow.id, note_id: baseNoteRow.id }),
			}),
		)
		const createdLink = await createLinkResponse.json()
		expect(createLinkResponse.status).toBe(201)
		for (const forbiddenKey of ['projectId', 'taskId', 'noteId', 'createdBy', 'createdAt', 'updatedAt']) {
			expect(Object.keys(createdLink)).not.toContain(forbiddenKey)
		}
		expect(
			(
				await ownerApp.handle(
					new Request('http://localhost/links', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ task_id: baseTaskRow.id, note_id: baseNoteRow.id }),
					}),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request('http://localhost/links', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ task_id: baseTaskRow.id, note_id: otherProjectNote.id }),
					}),
				)
			).status,
		).toBe(409)

		const taskNotesResponse = await ownerApp.handle(
			new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`),
		)
		expect(taskNotesResponse.status).toBe(200)
		const taskNotesBody = await taskNotesResponse.json()
		expect(taskNotesBody.items.map((note: { id: string }) => note.id)).toEqual([baseNoteRow.id])
		expect(taskNotesBody.next_cursor).toBeNull()
		expect('body_markdown' in taskNotesBody.items[0]).toBe(false)

		const noteTasksResponse = await ownerApp.handle(
			new Request(`http://localhost/notes/${baseNoteRow.id}/tasks`),
		)
		expect(noteTasksResponse.status).toBe(200)
		const noteTasksBody = await noteTasksResponse.json()
		expect(noteTasksBody.items.map((task: { id: string }) => task.id)).toEqual([baseTaskRow.id])
		expect(noteTasksBody.next_cursor).toBeNull()

		expect(
			(await ownerApp.handle(new Request(`http://localhost/tasks/${baseTaskRow.id}/notes?cursor=invalid`)))
				.status,
		).toBe(422)
		expect(
			(await ownerApp.handle(new Request(`http://localhost/notes/${baseNoteRow.id}/tasks?limit=101`))).status,
		).toBe(422)

		const noteFromTaskResponse = await ownerApp.handle(
			new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ title: 'Attached note', body_markdown: '  keep\n' }),
			}),
		)
		expect(noteFromTaskResponse.status).toBe(201)
		const noteFromTask = await noteFromTaskResponse.json()
		expect(noteFromTask.note.body_markdown).toBe('  keep\n')
		expect(noteFromTask.link.note_id).toBe(noteFromTask.note.id)

		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/links/${createdLink.id}?expected_version=0`, { method: 'DELETE' }),
				)
			).status,
		).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/links/${createdLink.id}?expected_version=99`, { method: 'DELETE' }),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/links/${createdLink.id}?expected_version=1`, { method: 'DELETE' }),
				)
			).status,
		).toBe(200)
		expect(fake.counters.acquired).toBe(fake.counters.released)
	})

	it('enforces dual tasks and notes API key scopes on links routes before resource lookups', async () => {
		const fake = createNotesLinksFakeProvider({
			tasks: [baseTaskRow],
			notes: [baseNoteRow],
			links: [baseLinkRow],
		})
		const tasksOnlyApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({
				userId: 'user-1',
				kind: 'agent',
				apiKeyId: 'key-tasks',
				label: 'tasks-only',
				permissions: { tasks: ['read'] },
			}),
		})
		expect(
			(await tasksOnlyApp.handle(new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`))).status,
		).toBe(403)
		expect(
			(await tasksOnlyApp.handle(new Request(`http://localhost/notes/${baseNoteRow.id}/tasks`))).status,
		).toBe(403)

		const readBothApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-ro',
				label: 'reader',
				permissions: { tasks: ['read'], notes: ['read'] },
			}),
		})
		expect(
			(
				await readBothApp.handle(
					new Request('http://localhost/links', {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ task_id: baseTaskRow.id, note_id: baseNoteRow.id }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readBothApp.handle(
					new Request(`http://localhost/tasks/${baseTaskRow.id}/notes`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ title: 'Blocked' }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readBothApp.handle(
					new Request(`http://localhost/links/${baseLinkRow.id}?expected_version=1`, {
						method: 'DELETE',
					}),
				)
			).status,
		).toBe(403)
	})
})
