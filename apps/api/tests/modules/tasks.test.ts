import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import { ProjectArchivedError, ProjectNotFoundError } from '../../src/modules/projects/access'
import { POSITION_STEP, TaskNotFoundError, TasksService, toTask } from '../../src/modules/tasks/service'
import { ConflictError, MAX_PG_INT, UnprocessableError } from '../../src/utils/errors'
import { encodeCursor } from '../../src/utils/pagination'
import {
	baseActor,
	baseRow,
	baseTaskRow,
	createTasksFakeProvider,
	type FakeTaskNoteLinkRow,
} from '../helpers'

const OTHER_PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0002'
const SUBTASK_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0102'
const TASK_ID_2 = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0103'
const NOTE_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0301'

function makeLink(taskId: string, deletedAt: Date | null = null): FakeTaskNoteLinkRow {
	return {
		id: `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a04${taskId.slice(-2)}`,
		projectId: baseRow.id,
		taskId,
		noteId: NOTE_ID,
		createdBy: 'human',
		createdByUserId: 'user-1',
		createdByApiKeyId: null,
		createdByLabel: null,
		createdAt: new Date('2026-12-20T10:00:00.000Z'),
		updatedAt: new Date('2026-12-20T10:00:00.000Z'),
		deletedAt,
		version: 1,
	}
}

describe('toTask', () => {
	it('maps a task row to snake_case with ISO timestamps', () => {
		expect(toTask(baseTaskRow)).toEqual({
			id: baseTaskRow.id,
			project_id: baseRow.id,
			parent_id: null,
			title: 'Read chapter 3',
			status: 'todo',
			description: 'Focus on normalization',
			color: null,
			position: 1024,
			created_by: 'human',
			created_by_label: null,
			created_at: '2026-12-20T10:00:00.000Z',
			updated_at: '2026-12-21T11:30:00.000Z',
			version: 1,
		})
	})
})

describe('TasksService CRUD', () => {
	it('lists top-level tasks by default, supports filters, orders by position, and returns 404 for foreign project', async () => {
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id, position: 1024 }
		const secondTask = { ...baseTaskRow, id: TASK_ID_2, status: 'doing' as const, position: 2048 }
		const { db } = createTasksFakeProvider({
			tasks: [secondTask, subtask, baseTaskRow],
		})

		const topLevel = await TasksService.list(db, 'user-1', baseRow.id)
		expect(topLevel.items.map((task) => task.id)).toEqual([baseTaskRow.id, TASK_ID_2])
		expect(topLevel.next_cursor).toBeNull()

		const pageOne = await TasksService.list(db, 'user-1', baseRow.id, { limit: 1 })
		expect(pageOne.items.map((task) => task.id)).toEqual([baseTaskRow.id])
		expect(pageOne.next_cursor).not.toBeNull()
		const pageTwo = await TasksService.list(db, 'user-1', baseRow.id, {
			limit: 1,
			cursor: pageOne.next_cursor ?? undefined,
		})
		expect(pageTwo.items.map((task) => task.id)).toEqual([TASK_ID_2])
		expect(pageTwo.next_cursor).toBeNull()

		await expect(
			TasksService.list(db, 'user-1', baseRow.id, { cursor: 'bad-cursor' }),
		).rejects.toBeInstanceOf(UnprocessableError)
		const overflowCursor = encodeCursor({
			position: MAX_PG_INT + 1,
			created_at: '2026-12-20T10:00:00.000Z',
			id: baseTaskRow.id,
		})
		await expect(
			TasksService.list(db, 'user-1', baseRow.id, { cursor: overflowCursor }),
		).rejects.toBeInstanceOf(UnprocessableError)
		const zeroYearCursor = encodeCursor({
			position: 1024,
			created_at: '0000-01-01T00:00:00.000Z',
			id: baseTaskRow.id,
		})
		await expect(
			TasksService.list(db, 'user-1', baseRow.id, { cursor: zeroYearCursor }),
		).rejects.toBeInstanceOf(UnprocessableError)

		const withSubtasks = await TasksService.list(db, 'user-1', baseRow.id, { includeSubtasks: true })
		expect(withSubtasks.items).toHaveLength(3)

		const doingOnly = await TasksService.list(db, 'user-1', baseRow.id, { status: 'doing' })
		expect(doingOnly.items.map((task) => task.id)).toEqual([TASK_ID_2])

		const childrenOnly = await TasksService.list(db, 'user-1', baseRow.id, { parentId: baseTaskRow.id })
		expect(childrenOnly.items.map((task) => task.id)).toEqual([SUBTASK_ID])

		await expect(TasksService.list(db, 'user-2', baseRow.id)).rejects.toBeInstanceOf(ProjectNotFoundError)
	})

	it('lists active doing tasks across non-archived member projects with project metadata and cursor pagination', async () => {
		const archivedProjectId = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0003'
		const foreignProjectId = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0004'
		const activeOlder = {
			...baseTaskRow,
			id: TASK_ID_2,
			status: 'doing' as const,
			updatedAt: new Date('2026-12-20T10:00:00.000Z'),
		}
		const activeNewer = {
			...baseTaskRow,
			id: SUBTASK_ID,
			projectId: OTHER_PROJECT_ID,
			status: 'doing' as const,
			updatedAt: new Date('2026-12-23T10:00:00.000Z'),
		}
		const archivedDoing = {
			...baseTaskRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0104',
			projectId: archivedProjectId,
			status: 'doing' as const,
		}
		const foreignDoing = {
			...baseTaskRow,
			id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0105',
			projectId: foreignProjectId,
			status: 'doing' as const,
		}
		const { db } = createTasksFakeProvider({
			projects: [
				{ ...baseRow, name: 'Basis Data', icon: 'db' },
				{ ...baseRow, id: OTHER_PROJECT_ID, name: 'Mobile', icon: null },
				{
					...baseRow,
					id: archivedProjectId,
					name: 'Archived',
					archivedAt: new Date('2026-12-20T00:00:00.000Z'),
				},
				{ ...baseRow, id: foreignProjectId, name: 'Foreign' },
			],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
				{ projectId: archivedProjectId, userId: 'user-1', role: 'owner' },
				{ projectId: foreignProjectId, userId: 'user-2', role: 'owner' },
			],
			tasks: [baseTaskRow, activeOlder, activeNewer, archivedDoing, foreignDoing],
		})

		const pageOne = await TasksService.listActive(db, 'user-1', { limit: 1 })
		expect(pageOne.items).toHaveLength(1)
		expect(pageOne.items[0]?.id).toBe(activeNewer.id)
		expect(pageOne.items[0]?.project_name).toBe('Mobile')
		expect(pageOne.items[0]?.project_icon).toBeNull()
		expect(pageOne.next_cursor).not.toBeNull()

		const pageTwo = await TasksService.listActive(db, 'user-1', {
			limit: 1,
			cursor: pageOne.next_cursor ?? undefined,
		})
		expect(pageTwo.items.map((task) => [task.id, task.project_name, task.project_icon])).toEqual([
			[activeOlder.id, 'Basis Data', 'db'],
		])
		expect(pageTwo.next_cursor).toBeNull()
	})

	it('enforces archived project read-only on task mutations and move while keeping foreign 404', async () => {
		const archivedProject = {
			...baseRow,
			id: OTHER_PROJECT_ID,
			name: 'Archived',
			archivedAt: new Date('2026-12-22T00:00:00.000Z'),
		}
		const archivedTask = { ...baseTaskRow, id: TASK_ID_2, projectId: OTHER_PROJECT_ID }
		const fake = createTasksFakeProvider({
			projects: [baseRow, archivedProject],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, archivedTask],
			links: [makeLink(baseTaskRow.id)],
		})

		expect((await TasksService.list(fake.db, 'user-1', OTHER_PROJECT_ID)).items).toHaveLength(1)
		expect((await TasksService.getById(fake.db, 'user-1', archivedTask.id)).id).toBe(archivedTask.id)

		await expect(
			TasksService.create(fake.db, 'user-1', OTHER_PROJECT_ID, { title: 'Blocked' }, baseActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(
			TasksService.update(fake.db, 'user-1', archivedTask.id, { expected_version: 1, title: 'Blocked' }),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(TasksService.remove(fake.db, 'user-1', archivedTask.id, 1)).rejects.toBeInstanceOf(
			ProjectArchivedError,
		)
		await expect(
			TasksService.duplicate(fake.db, 'user-1', archivedTask.id, baseActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(
			TasksService.reorder(fake.db, 'user-1', OTHER_PROJECT_ID, {
				status: 'todo',
				items: [{ id: archivedTask.id, expected_version: 1 }],
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		await expect(
			TasksService.move(fake.db, 'user-1', baseTaskRow.id, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		expect(fake.links[0]?.deletedAt).toBeNull()
		await expect(
			TasksService.move(fake.db, 'user-1', archivedTask.id, {
				expected_version: 1,
				target_project_id: baseRow.id,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)

		await expect(
			TasksService.create(fake.db, 'user-2', OTHER_PROJECT_ID, { title: 'Foreign' }, baseActor),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		await expect(
			TasksService.update(fake.db, 'user-2', archivedTask.id, { expected_version: 99, title: 'Foreign' }),
		).rejects.toBeInstanceOf(TaskNotFoundError)
	})

	it('returns 404 when getting a task for a foreign user or soft-deleted project', async () => {
		const deletedProject = { ...baseRow, deletedAt: new Date('2026-12-22T00:00:00.000Z') }
		const foreignFake = createTasksFakeProvider({ tasks: [baseTaskRow] })
		await expect(TasksService.getById(foreignFake.db, 'user-2', baseTaskRow.id)).rejects.toBeInstanceOf(
			TaskNotFoundError,
		)

		const deletedFake = createTasksFakeProvider({ projects: [deletedProject], tasks: [baseTaskRow] })
		await expect(TasksService.getById(deletedFake.db, 'user-1', baseTaskRow.id)).rejects.toBeInstanceOf(
			TaskNotFoundError,
		)
	})

	it('creates tasks with gap position, actor attribution, 1-level subtasks, and enforces depth and project rules', async () => {
		const otherTask = { ...baseTaskRow, id: TASK_ID_2, projectId: OTHER_PROJECT_ID }
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id, position: 1024 }
		const { db } = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Other' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, subtask, otherTask],
		})

		const agentActor = { userId: 'user-1', kind: 'agent' as const, apiKeyId: 'key-1', label: 'claude' }
		const created = await TasksService.create(db, 'user-1', baseRow.id, { title: 'Next task' }, agentActor)
		expect(created.position).toBe(baseTaskRow.position + POSITION_STEP)
		expect(created.created_by).toBe('agent')
		expect(created.created_by_label).toBe('claude')

		const createdSub = await TasksService.create(
			db,
			'user-1',
			baseRow.id,
			{ title: 'Second subtask', parent_id: baseTaskRow.id },
			baseActor,
		)
		expect(createdSub.parent_id).toBe(baseTaskRow.id)
		expect(createdSub.position).toBe(subtask.position + POSITION_STEP)

		await expect(
			TasksService.create(db, 'user-1', baseRow.id, { title: 'Too deep', parent_id: SUBTASK_ID }, baseActor),
		).rejects.toBeInstanceOf(UnprocessableError)

		await expect(
			TasksService.create(
				db,
				'user-1',
				baseRow.id,
				{ title: 'Cross project', parent_id: TASK_ID_2 },
				baseActor,
			),
		).rejects.toBeInstanceOf(TaskNotFoundError)
	})

	it('updates task with optimistic concurrency and returns 404 for foreign task even with stale version', async () => {
		const { db } = createTasksFakeProvider({ tasks: [baseTaskRow] })

		const updated = await TasksService.update(db, 'user-1', baseTaskRow.id, {
			expected_version: 1,
			status: 'doing',
			title: 'Updated title',
		})
		expect(updated.status).toBe('doing')
		expect(updated.title).toBe('Updated title')
		expect(updated.version).toBe(2)

		await expect(
			TasksService.update(db, 'user-1', baseTaskRow.id, { expected_version: 1, status: 'done' }),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			TasksService.update(db, 'user-2', baseTaskRow.id, { expected_version: 99, status: 'done' }),
		).rejects.toBeInstanceOf(TaskNotFoundError)
	})

	it('soft-deletes task, active subtasks, and active links inside a transaction', async () => {
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id }
		const parentLink = makeLink(baseTaskRow.id)
		const subLink = makeLink(SUBTASK_ID)
		const fake = createTasksFakeProvider({
			tasks: [baseTaskRow, subtask],
			links: [parentLink, subLink],
		})

		await expect(TasksService.remove(fake.db, 'user-2', baseTaskRow.id, 99)).rejects.toBeInstanceOf(
			TaskNotFoundError,
		)
		await expect(TasksService.remove(fake.db, 'user-1', baseTaskRow.id, 99)).rejects.toBeInstanceOf(
			ConflictError,
		)

		const deleted = await TasksService.remove(fake.db, 'user-1', baseTaskRow.id, 1)
		expect(deleted.id).toBe(baseTaskRow.id)
		expect(deleted.version).toBe(2)
		expect(fake.tasks.every((task) => task.deletedAt !== null)).toBe(true)
		expect(fake.links.every((link) => link.deletedAt !== null)).toBe(true)
	})

	it('cleans active links on already soft-deleted subtasks when removing a parent task', async () => {
		const deletedSubtask = {
			...baseTaskRow,
			id: SUBTASK_ID,
			parentId: baseTaskRow.id,
			deletedAt: new Date('2026-12-21T00:00:00.000Z'),
		}
		const fake = createTasksFakeProvider({
			tasks: [baseTaskRow, deletedSubtask],
			links: [makeLink(SUBTASK_ID)],
		})

		await TasksService.remove(fake.db, 'user-1', baseTaskRow.id, 1)
		expect(fake.links[0]?.deletedAt).not.toBeNull()
	})

	it('rejects creating a subtask once MAX_SUBTASKS_PER_TASK (200) is reached', async () => {
		const subtasks = Array.from({ length: 200 }, (_, index) => ({
			...baseTaskRow,
			id: `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f20${String(index + 1).padStart(4, '0')}`,
			parentId: baseTaskRow.id,
			position: (index + 1) * POSITION_STEP,
		}))
		const fake = createTasksFakeProvider({ tasks: [baseTaskRow, ...subtasks] })

		await expect(
			TasksService.create(
				fake.db,
				'user-1',
				baseRow.id,
				{ title: 'Subtask 201', parent_id: baseTaskRow.id },
				baseActor,
			),
		).rejects.toBeInstanceOf(ConflictError)
	})

	it('rejects task create, update, move, remove, duplicate, and reorder when project is soft-deleted before tx lock', async () => {
		const withDeletedProject = (fake: ReturnType<typeof createTasksFakeProvider>, projectIndex = 0) => {
			const originalTransaction = fake.db.transaction
			fake.db.transaction = (async (callback: Parameters<typeof originalTransaction>[0]) => {
				const target = fake.projects[projectIndex]
				if (target) target.deletedAt = new Date('2026-12-23T00:00:00.000Z')
				return originalTransaction(callback)
			}) as typeof fake.db.transaction
		}

		const createFake = createTasksFakeProvider({ tasks: [] })
		withDeletedProject(createFake)
		await expect(
			TasksService.create(createFake.db, 'user-1', baseRow.id, { title: 'Race' }, baseActor),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		expect(createFake.tasks).toHaveLength(0)

		const updateFake = createTasksFakeProvider({ tasks: [baseTaskRow] })
		withDeletedProject(updateFake)
		await expect(
			TasksService.update(updateFake.db, 'user-1', baseTaskRow.id, { expected_version: 1, title: 'Race' }),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		expect(updateFake.tasks[0]?.title).toBe(baseTaskRow.title)

		const removeFake = createTasksFakeProvider({ tasks: [baseTaskRow], links: [makeLink(baseTaskRow.id)] })
		withDeletedProject(removeFake)
		await expect(TasksService.remove(removeFake.db, 'user-1', baseTaskRow.id, 1)).rejects.toBeInstanceOf(
			ProjectNotFoundError,
		)
		expect(removeFake.tasks[0]?.deletedAt).toBeNull()
		expect(removeFake.links[0]?.deletedAt).toBeNull()

		const moveFake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow],
			links: [makeLink(baseTaskRow.id)],
		})
		withDeletedProject(moveFake, 1)
		await expect(
			TasksService.move(moveFake.db, 'user-1', baseTaskRow.id, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		expect(moveFake.links[0]?.deletedAt).toBeNull()

		const duplicateFake = createTasksFakeProvider({ tasks: [baseTaskRow] })
		withDeletedProject(duplicateFake)
		await expect(
			TasksService.duplicate(duplicateFake.db, 'user-1', baseTaskRow.id, baseActor),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
		expect(duplicateFake.tasks).toHaveLength(1)

		const reorderFake = createTasksFakeProvider({ tasks: [baseTaskRow] })
		withDeletedProject(reorderFake)
		await expect(
			TasksService.reorder(reorderFake.db, 'user-1', baseRow.id, {
				status: 'todo',
				items: [{ id: baseTaskRow.id, expected_version: 1 }],
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
	})

	it('acquires FOR SHARE on project before FOR UPDATE on task during update and remove', async () => {
		const lockOrder: Array<{ strength: string; ofTables: number }> = []
		const fakeRows = [
			{
				...baseTaskRow,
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
						orderBy: () => ({
							for: async () => [],
						}),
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
									returning: async () => [{ ...baseTaskRow, version: 2, deletedAt: new Date() }],
								}),
						}),
					}),
				}),
		} as unknown as Parameters<typeof TasksService.update>[0]

		await TasksService.update(fakeDb, 'user-1', baseTaskRow.id, { expected_version: 1, title: 'Ordered' })
		expect(lockOrder).toEqual([
			{ strength: 'share', ofTables: 2 },
			{ strength: 'update', ofTables: 1 },
		])

		lockOrder.length = 0
		await TasksService.remove(fakeDb, 'user-1', baseTaskRow.id, 1)
		expect(lockOrder).toEqual([
			{ strength: 'share', ofTables: 2 },
			{ strength: 'update', ofTables: 1 },
		])
	})
})

describe('TasksService move, duplicate, and reorder', () => {
	it('moves a top-level task, soft-deletes active links before updating project_id, and cascades subtasks', async () => {
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id }
		const parentLink = makeLink(baseTaskRow.id)
		const subLink = makeLink(SUBTASK_ID)
		const existingTargetTask = {
			...baseTaskRow,
			id: TASK_ID_2,
			projectId: OTHER_PROJECT_ID,
			position: 2048,
		}
		const fake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, subtask, existingTargetTask],
			links: [parentLink, subLink],
		})

		const moved = await TasksService.move(fake.db, 'user-1', baseTaskRow.id, {
			expected_version: 1,
			target_project_id: OTHER_PROJECT_ID,
		})
		expect(moved.project_id).toBe(OTHER_PROJECT_ID)
		expect(moved.position).toBe(existingTargetTask.position + POSITION_STEP)
		expect(moved.version).toBe(2)
		expect(fake.tasks.find((task) => task.id === SUBTASK_ID)?.projectId).toBe(OTHER_PROJECT_ID)
		expect(fake.tasks.find((task) => task.id === SUBTASK_ID)?.version).toBe(2)
		expect(fake.links.every((link) => link.deletedAt !== null)).toBe(true)
	})

	it('cleans active links on soft-deleted subtasks before moving parent', async () => {
		const deletedSubtask = {
			...baseTaskRow,
			id: SUBTASK_ID,
			parentId: baseTaskRow.id,
			deletedAt: new Date('2026-12-21T00:00:00.000Z'),
			version: 2,
		}
		const staleActiveLinkOnDeletedSub = makeLink(SUBTASK_ID)
		const fake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, deletedSubtask],
			links: [staleActiveLinkOnDeletedSub],
		})

		const moved = await TasksService.move(fake.db, 'user-1', baseTaskRow.id, {
			expected_version: 1,
			target_project_id: OTHER_PROJECT_ID,
		})
		expect(moved.project_id).toBe(OTHER_PROJECT_ID)
		expect(fake.links[0]?.deletedAt).not.toBeNull()
		expect(fake.tasks.find((task) => task.id === SUBTASK_ID)?.projectId).toBe(OTHER_PROJECT_ID)
		expect(fake.tasks.find((task) => task.id === SUBTASK_ID)?.version).toBe(2)
	})

	it('returns ConflictError instead of overflowing int4 when auto-computing position near MAX_PG_INT', async () => {
		const nearMaxTask = { ...baseTaskRow, position: MAX_PG_INT }
		const fake = createTasksFakeProvider({ tasks: [nearMaxTask] })

		await expect(
			TasksService.create(fake.db, 'user-1', baseRow.id, { title: 'Overflow task' }, baseActor),
		).rejects.toBeInstanceOf(ConflictError)
	})

	it('enforces 404 for foreign task/target and 409 for subtask move, same project, or stale version without losing links', async () => {
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id }
		const parentLink = makeLink(baseTaskRow.id)
		const fake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, subtask],
			links: [parentLink],
		})

		await expect(
			TasksService.move(fake.db, 'user-2', baseTaskRow.id, {
				expected_version: 99,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(TaskNotFoundError)

		const foreignTarget = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Other User Project' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-2', role: 'owner' },
			],
			tasks: [baseTaskRow],
		})
		await expect(
			TasksService.move(foreignTarget.db, 'user-1', baseTaskRow.id, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)

		await expect(
			TasksService.move(fake.db, 'user-1', SUBTASK_ID, {
				expected_version: 1,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			TasksService.move(fake.db, 'user-1', baseTaskRow.id, {
				expected_version: 1,
				target_project_id: baseRow.id,
			}),
		).rejects.toBeInstanceOf(ConflictError)

		await expect(
			TasksService.move(fake.db, 'user-1', baseTaskRow.id, {
				expected_version: 99,
				target_project_id: OTHER_PROJECT_ID,
			}),
		).rejects.toBeInstanceOf(ConflictError)
		expect(fake.links[0]?.deletedAt).toBeNull()
	})

	it('duplicates a task and its active subtasks without copying links', async () => {
		const subtask = {
			...baseTaskRow,
			id: SUBTASK_ID,
			parentId: baseTaskRow.id,
			title: 'Step 1',
			position: 1024,
		}
		const fake = createTasksFakeProvider({
			tasks: [baseTaskRow, subtask],
			links: [makeLink(baseTaskRow.id)],
		})
		const agentActor = { userId: 'user-1', kind: 'agent' as const, apiKeyId: 'key-1', label: 'codex' }

		const duplicated = await TasksService.duplicate(fake.db, 'user-1', baseTaskRow.id, agentActor)
		expect(duplicated.id).not.toBe(baseTaskRow.id)
		expect(duplicated.title).toBe(baseTaskRow.title)
		expect(duplicated.position).toBe(baseTaskRow.position + POSITION_STEP)
		expect(duplicated.created_by).toBe('agent')
		expect(duplicated.created_by_label).toBe('codex')
		const copiedSubtasks = fake.tasks.filter((task) => task.parentId === duplicated.id)
		expect(copiedSubtasks).toHaveLength(1)
		expect(copiedSubtasks[0]?.title).toBe('Step 1')
		expect(copiedSubtasks[0]?.position).toBe(POSITION_STEP)
		expect(fake.links).toHaveLength(1)

		const dupSub = await TasksService.duplicate(fake.db, 'user-1', SUBTASK_ID, baseActor)
		expect(dupSub.parent_id).toBe(baseTaskRow.id)
		expect(dupSub.position).toBe(subtask.position + POSITION_STEP)

		await expect(TasksService.duplicate(fake.db, 'user-2', baseTaskRow.id, baseActor)).rejects.toBeInstanceOf(
			TaskNotFoundError,
		)
	})

	it('reorders a column atomically and rolls back on stale version or mismatched task', async () => {
		const secondTask = { ...baseTaskRow, id: TASK_ID_2, position: 2048 }
		const fake = createTasksFakeProvider({
			tasks: [baseTaskRow, secondTask],
		})

		const reordered = await TasksService.reorder(fake.db, 'user-1', baseRow.id, {
			status: 'todo',
			items: [
				{ id: TASK_ID_2, expected_version: 1 },
				{ id: baseTaskRow.id, expected_version: 1 },
			],
		})
		expect(reordered.map((task) => [task.id, task.position, task.version])).toEqual([
			[TASK_ID_2, 1024, 2],
			[baseTaskRow.id, 2048, 2],
		])

		await expect(
			TasksService.reorder(fake.db, 'user-1', baseRow.id, {
				status: 'todo',
				items: [
					{ id: baseTaskRow.id, expected_version: 2 },
					{ id: TASK_ID_2, expected_version: 99 },
				],
			}),
		).rejects.toBeInstanceOf(ConflictError)
		expect(fake.tasks.find((task) => task.id === baseTaskRow.id)?.position).toBe(2048)
		expect(fake.tasks.find((task) => task.id === baseTaskRow.id)?.version).toBe(2)

		await expect(
			TasksService.reorder(fake.db, 'user-1', baseRow.id, {
				status: 'doing',
				items: [{ id: baseTaskRow.id, expected_version: 2 }],
			}),
		).rejects.toBeInstanceOf(TaskNotFoundError)

		await expect(
			TasksService.reorder(fake.db, 'user-2', baseRow.id, {
				status: 'todo',
				items: [{ id: baseTaskRow.id, expected_version: 2 }],
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
	})
})

describe('tasks routes', () => {
	it('serves CRUD, move, duplicate, and reorder routes with proper status codes and handle release', async () => {
		const fake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow],
			links: [makeLink(baseTaskRow.id)],
		})
		const app = createApp(fake.provider, { resolveActorOverride: async () => baseActor })

		const unauthApp = createApp(fake.provider, { resolveActorOverride: async () => null })
		const unauthResponse = await unauthApp.handle(
			new Request(`http://localhost/projects/${baseRow.id}/tasks`),
		)
		expect(unauthResponse.status).toBe(401)

		const listResponse = await app.handle(new Request(`http://localhost/projects/${baseRow.id}/tasks`))
		expect(listResponse.status).toBe(200)
		const listBody = await listResponse.json()
		expect(listBody.items.map((task: { id: string }) => task.id)).toEqual([baseTaskRow.id])
		expect(listBody.next_cursor).toBeNull()

		const activeResponse = await app.handle(new Request('http://localhost/tasks/active'))
		expect(activeResponse.status).toBe(200)
		const activeBody = await activeResponse.json()
		expect(activeBody.items).toEqual([])
		expect(activeBody.next_cursor).toBeNull()

		expect((await unauthApp.handle(new Request('http://localhost/tasks/active'))).status).toBe(401)
		expect((await app.handle(new Request('http://localhost/tasks/active?cursor=bad'))).status).toBe(422)

		const createResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}/tasks`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ title: 'Second task' }),
			}),
		)
		const createdTask = await createResponse.json()
		expect(createResponse.status).toBe(201)
		expect(createdTask.position).toBe(2048)

		const getResponse = await app.handle(new Request(`http://localhost/tasks/${createdTask.id}`))
		expect(getResponse.status).toBe(200)

		const patchResponse = await app.handle(
			new Request(`http://localhost/tasks/${createdTask.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 1, title: 'Renamed task' }),
			}),
		)
		expect(patchResponse.status).toBe(200)
		expect((await patchResponse.json()).version).toBe(2)

		const stalePatch = await app.handle(
			new Request(`http://localhost/tasks/${createdTask.id}`, {
				method: 'PATCH',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 1, title: 'Stale' }),
			}),
		)
		expect(stalePatch.status).toBe(409)

		const reorderResponse = await app.handle(
			new Request(`http://localhost/projects/${baseRow.id}/tasks/reorder`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({
					status: 'todo',
					items: [
						{ id: createdTask.id, expected_version: 2 },
						{ id: baseTaskRow.id, expected_version: 1 },
					],
				}),
			}),
		)
		expect(reorderResponse.status).toBe(200)
		const reordered = await reorderResponse.json()
		expect(reordered[0].id).toBe(createdTask.id)
		expect(reordered[0].position).toBe(1024)

		const duplicateResponse = await app.handle(
			new Request(`http://localhost/tasks/${baseTaskRow.id}/duplicate`, { method: 'POST' }),
		)
		const duplicated = await duplicateResponse.json()
		expect(duplicateResponse.status).toBe(201)
		expect(duplicated.id).not.toBe(baseTaskRow.id)

		const moveResponse = await app.handle(
			new Request(`http://localhost/tasks/${baseTaskRow.id}/move`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 2, target_project_id: OTHER_PROJECT_ID }),
			}),
		)
		expect(moveResponse.status).toBe(200)
		expect((await moveResponse.json()).project_id).toBe(OTHER_PROJECT_ID)

		const deleteResponse = await app.handle(
			new Request(`http://localhost/tasks/${duplicated.id}?expected_version=1`, { method: 'DELETE' }),
		)
		expect(deleteResponse.status).toBe(200)
		expect((await deleteResponse.json()).version).toBe(2)

		expect(fake.counters.acquired).toBe(fake.counters.released)
	})

	it('enforces 401, 404, 409, 422, and snake_case keys across all 8 task routes', async () => {
		const subtask = { ...baseTaskRow, id: SUBTASK_ID, parentId: baseTaskRow.id }
		const fake = createTasksFakeProvider({
			projects: [baseRow, { ...baseRow, id: OTHER_PROJECT_ID, name: 'Target' }],
			members: [
				{ projectId: baseRow.id, userId: 'user-1', role: 'owner' },
				{ projectId: OTHER_PROJECT_ID, userId: 'user-1', role: 'owner' },
			],
			tasks: [baseTaskRow, subtask],
		})
		const ownerApp = createApp(fake.provider, { resolveActorOverride: async () => baseActor })
		const foreignApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({ ...baseActor, userId: 'user-2' }),
		})
		const anonymousApp = createApp(fake.provider, { resolveActorOverride: async () => null })

		const routeRequests = [
			() => new Request(`http://localhost/projects/${baseRow.id}/tasks`),
			() =>
				new Request(`http://localhost/projects/${baseRow.id}/tasks`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ title: 'Task' }),
				}),
			() =>
				new Request(`http://localhost/projects/${baseRow.id}/tasks/reorder`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({
						status: 'todo',
						items: [{ id: baseTaskRow.id, expected_version: 1 }],
					}),
				}),
			() => new Request(`http://localhost/tasks/${baseTaskRow.id}`),
			() =>
				new Request(`http://localhost/tasks/${baseTaskRow.id}`, {
					method: 'PATCH',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ expected_version: 99, title: 'Foreign' }),
				}),
			() => new Request(`http://localhost/tasks/${baseTaskRow.id}?expected_version=99`, { method: 'DELETE' }),
			() =>
				new Request(`http://localhost/tasks/${baseTaskRow.id}/move`, {
					method: 'POST',
					headers: { 'content-type': 'application/json' },
					body: JSON.stringify({ expected_version: 99, target_project_id: OTHER_PROJECT_ID }),
				}),
			() => new Request(`http://localhost/tasks/${baseTaskRow.id}/duplicate`, { method: 'POST' }),
		]

		for (const makeRequest of routeRequests) {
			expect((await anonymousApp.handle(makeRequest())).status).toBe(401)
			expect((await foreignApp.handle(makeRequest())).status).toBe(404)
		}

		expect((await ownerApp.handle(new Request('http://localhost/tasks/not-a-uuid'))).status).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/tasks`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ title: 'Too deep', parent_id: SUBTASK_ID }),
					}),
				)
			).status,
		).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/tasks/reorder`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ status: 'todo', items: [] }),
					}),
				)
			).status,
		).toBe(422)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/tasks/${baseTaskRow.id}?expected_version=99`, { method: 'DELETE' }),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/tasks/${baseTaskRow.id}/move`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 99, target_project_id: OTHER_PROJECT_ID }),
					}),
				)
			).status,
		).toBe(409)
		expect(
			(
				await ownerApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/tasks/reorder`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({
							status: 'todo',
							items: [{ id: baseTaskRow.id, expected_version: 99 }],
						}),
					}),
				)
			).status,
		).toBe(409)

		const taskJson = await (
			await ownerApp.handle(new Request(`http://localhost/tasks/${baseTaskRow.id}`))
		).json()
		const taskKeys = Object.keys(taskJson)
		for (const forbiddenKey of [
			'projectId',
			'parentId',
			'createdBy',
			'createdByLabel',
			'createdAt',
			'updatedAt',
			'deletedAt',
		]) {
			expect(taskKeys).not.toContain(forbiddenKey)
		}
		expect(fake.counters.acquired).toBe(fake.counters.released)
	})

	it('enforces API key read/write scope on tasks routes before resource lookups', async () => {
		const fake = createTasksFakeProvider({ tasks: [baseTaskRow] })
		const readOnlyAgentApp = createApp(fake.provider, {
			resolveActorOverride: async () => ({
				userId: 'user-2',
				kind: 'agent',
				apiKeyId: 'key-ro',
				label: 'reader',
				permissions: { tasks: ['read'] },
			}),
		})

		expect((await readOnlyAgentApp.handle(new Request('http://localhost/tasks/active'))).status).toBe(200)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/tasks`, {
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
					new Request(`http://localhost/tasks/${baseTaskRow.id}`, {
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
					new Request(`http://localhost/tasks/${baseTaskRow.id}?expected_version=1`, {
						method: 'DELETE',
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/tasks/${baseTaskRow.id}/move`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({ expected_version: 1, target_project_id: OTHER_PROJECT_ID }),
					}),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/tasks/${baseTaskRow.id}/duplicate`, { method: 'POST' }),
				)
			).status,
		).toBe(403)
		expect(
			(
				await readOnlyAgentApp.handle(
					new Request(`http://localhost/projects/${baseRow.id}/tasks/reorder`, {
						method: 'POST',
						headers: { 'content-type': 'application/json' },
						body: JSON.stringify({
							status: 'todo',
							items: [{ id: baseTaskRow.id, expected_version: 1 }],
						}),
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
				permissions: { projects: ['read'] },
			}),
		})
		expect((await noReadAgentApp.handle(new Request('http://localhost/tasks/active'))).status).toBe(403)
		expect(
			(await noReadAgentApp.handle(new Request(`http://localhost/projects/${baseRow.id}/tasks`))).status,
		).toBe(403)
		expect(
			(await noReadAgentApp.handle(new Request(`http://localhost/tasks/${baseTaskRow.id}`))).status,
		).toBe(403)
	})

	it('copies color when duplicating a task and preserves or clears color on update', async () => {
		const fake = createTasksFakeProvider({
			tasks: [{ ...baseTaskRow, color: 'amber' }],
		})
		const duplicated = await TasksService.duplicate(fake.db, 'user-1', baseTaskRow.id, baseActor)
		expect(duplicated.color).toBe('amber')

		const updatedTitle = await TasksService.update(fake.db, 'user-1', baseTaskRow.id, {
			expected_version: 1,
			title: 'Updated title',
		})
		expect(updatedTitle.color).toBe('amber')

		const cleared = await TasksService.update(fake.db, 'user-1', baseTaskRow.id, {
			expected_version: updatedTitle.version,
			color: null,
		})
		expect(cleared.color).toBeNull()
	})
})
