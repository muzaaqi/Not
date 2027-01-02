import { describe, expect, it } from 'bun:test'
import {
	buildReorderPayload,
	computeOptimisticMove,
	groupTasksByStatus,
	parseProjectWorkspaceSearch,
	splitTopLevelAndSubtasks,
} from '../../src/features/tasks/board-utils'
import type { WebTask } from '../../src/features/tasks/queries'

function makeTask(overrides: Partial<WebTask> & Pick<WebTask, 'id'>): WebTask {
	return {
		project_id: '11111111-1111-4111-8111-111111111111',
		parent_id: null,
		title: overrides.id,
		status: 'todo',
		description: '',
		color: null,
		position: 1024,
		created_by: 'human',
		created_by_label: null,
		created_at: '2027-01-01T00:00:00.000Z',
		updated_at: '2027-01-01T00:00:00.000Z',
		version: 1,
		...overrides,
	}
}

describe('board-utils', () => {
	it('separates top-level tasks from subtasks and sorts subtasks by position', () => {
		const parent = makeTask({ id: 'parent-1', position: 1024 })
		const subSecond = makeTask({ id: 'sub-2', parent_id: 'parent-1', position: 2048 })
		const subFirst = makeTask({ id: 'sub-1', parent_id: 'parent-1', position: 1024 })

		const result = splitTopLevelAndSubtasks([parent, subSecond, subFirst])
		expect(result.topLevel.map((task) => task.id)).toEqual(['parent-1'])
		expect(result.subtasksByParent.get('parent-1')?.map((task) => task.id)).toEqual(['sub-1', 'sub-2'])
	})

	it('groups top-level tasks by status sorted by position and excludes subtasks', () => {
		const tasks = [
			makeTask({ id: 'todo-2', status: 'todo', position: 2048 }),
			makeTask({ id: 'todo-1', status: 'todo', position: 1024 }),
			makeTask({ id: 'doing-1', status: 'doing', position: 1024 }),
			makeTask({ id: 'done-1', status: 'done', position: 1024 }),
			makeTask({ id: 'sub-1', parent_id: 'todo-1', status: 'doing', position: 512 }),
		]

		const columns = groupTasksByStatus(tasks)
		expect(columns.todo.map((task) => task.id)).toEqual(['todo-1', 'todo-2'])
		expect(columns.doing.map((task) => task.id)).toEqual(['doing-1'])
		expect(columns.done.map((task) => task.id)).toEqual(['done-1'])
	})

	it('computes optimistic reorder within the same column and across columns including empty', () => {
		const initial = groupTasksByStatus([
			makeTask({ id: 't1', status: 'todo', position: 1024 }),
			makeTask({ id: 't2', status: 'todo', position: 2048 }),
			makeTask({ id: 't3', status: 'todo', position: 3072 }),
		])

		const reordered = computeOptimisticMove(initial, 't1', 'todo', 2)
		expect(reordered.todo.map((task) => task.id)).toEqual(['t2', 't3', 't1'])

		const movedToEmpty = computeOptimisticMove(reordered, 't2', 'doing', 0)
		expect(movedToEmpty.todo.map((task) => task.id)).toEqual(['t3', 't1'])
		expect(movedToEmpty.doing.map((task) => task.id)).toEqual(['t2'])
		expect(movedToEmpty.doing[0]?.status).toBe('doing')
	})

	it('builds reorder payload preserving order and expected_version', () => {
		const payload = buildReorderPayload('doing', [
			makeTask({ id: 'a', version: 3, status: 'doing' }),
			makeTask({ id: 'b', version: 7, status: 'doing' }),
		])
		expect(payload).toEqual({
			status: 'doing',
			parent_id: null,
			items: [
				{ id: 'a', expected_version: 3 },
				{ id: 'b', expected_version: 7 },
			],
		})
	})

	it('validates project workspace search params safely', () => {
		const validUuid = '22222222-2222-4222-8222-222222222222'
		expect(parseProjectWorkspaceSearch({ tab: 'notes', note: validUuid, task: 'bad' })).toEqual({
			tab: 'notes',
			note: validUuid,
		})
		expect(parseProjectWorkspaceSearch({ tab: 'invalid', task: validUuid })).toEqual({
			tab: 'board',
			task: validUuid,
		})
		expect(parseProjectWorkspaceSearch({})).toEqual({ tab: 'board' })
	})
})
