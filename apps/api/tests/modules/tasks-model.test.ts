import { describe, expect, it } from 'bun:test'
import {
	ActiveTaskSchema,
	CreateTaskBodySchema,
	DeleteTaskQuerySchema,
	ListActiveTasksQuerySchema,
	ListTasksQuerySchema,
	MoveTaskBodySchema,
	ReorderTasksBodySchema,
	UpdateTaskBodySchema,
} from '../../src/modules/tasks/model'

const TASK_ID_A = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0101'
const TASK_ID_B = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0102'
const PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0201'

describe('tasks schemas', () => {
	it('validates CreateTaskBodySchema', () => {
		expect(CreateTaskBodySchema.parse({ title: '  Write report  ' })).toEqual({ title: 'Write report' })
		expect(
			CreateTaskBodySchema.parse({
				title: 'Subtask',
				description: '  Details  ',
				status: 'doing',
				parent_id: TASK_ID_A,
				position: 1024,
			}),
		).toEqual({
			title: 'Subtask',
			description: 'Details',
			status: 'doing',
			parent_id: TASK_ID_A,
			position: 1024,
		})
		expect(CreateTaskBodySchema.safeParse({ title: '   ' }).success).toBe(false)
		expect(CreateTaskBodySchema.safeParse({ title: 'Ok', position: -1 }).success).toBe(false)
		expect(CreateTaskBodySchema.safeParse({ title: 'Ok', status: 'archived' }).success).toBe(false)
		expect(CreateTaskBodySchema.parse({ title: 'Ok', color: 'sky' })).toEqual({
			title: 'Ok',
			color: 'sky',
		})
		expect(CreateTaskBodySchema.safeParse({ title: 'Ok', color: 'teal' }).success).toBe(false)
		expect(CreateTaskBodySchema.safeParse({ title: 'Ok', color: '#ff0000' }).success).toBe(false)
	})

	it('validates UpdateTaskBodySchema bounds and rejects no-op patches', () => {
		expect(UpdateTaskBodySchema.parse({ expected_version: 1, title: '  New  ' })).toEqual({
			expected_version: 1,
			title: 'New',
		})
		expect(UpdateTaskBodySchema.parse({ expected_version: 2, description: '' })).toEqual({
			expected_version: 2,
			description: '',
		})
		expect(UpdateTaskBodySchema.parse({ expected_version: 3, color: null })).toEqual({
			expected_version: 3,
			color: null,
		})
		expect(UpdateTaskBodySchema.parse({ expected_version: 4, color: 'sage' })).toEqual({
			expected_version: 4,
			color: 'sage',
		})
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 1 }).success).toBe(false)
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 0, title: 'X' }).success).toBe(false)
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 2_147_483_647, title: 'X' }).success).toBe(
			false,
		)
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 1, title: '   ' }).success).toBe(false)
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 1, color: 'teal' }).success).toBe(false)
		expect(UpdateTaskBodySchema.safeParse({ expected_version: 1, color: '' }).success).toBe(false)
	})

	it('validates MoveTaskBodySchema', () => {
		expect(
			MoveTaskBodySchema.parse({ expected_version: 3, target_project_id: PROJECT_ID, status: 'todo' }),
		).toEqual({
			expected_version: 3,
			target_project_id: PROJECT_ID,
			status: 'todo',
		})
		expect(MoveTaskBodySchema.safeParse({ expected_version: 1, target_project_id: 'bad' }).success).toBe(
			false,
		)
		expect(
			MoveTaskBodySchema.safeParse({ expected_version: 2_147_483_647, target_project_id: PROJECT_ID })
				.success,
		).toBe(false)
	})

	it('validates ReorderTasksBodySchema and rejects empty or duplicate IDs', () => {
		expect(
			ReorderTasksBodySchema.parse({
				status: 'todo',
				parent_id: null,
				items: [
					{ id: TASK_ID_A, expected_version: 1 },
					{ id: TASK_ID_B, expected_version: 2 },
				],
			}),
		).toEqual({
			status: 'todo',
			parent_id: null,
			items: [
				{ id: TASK_ID_A, expected_version: 1 },
				{ id: TASK_ID_B, expected_version: 2 },
			],
		})
		expect(ReorderTasksBodySchema.safeParse({ status: 'todo', items: [] }).success).toBe(false)
		expect(
			ReorderTasksBodySchema.safeParse({
				status: 'todo',
				items: [
					{ id: TASK_ID_A, expected_version: 1 },
					{ id: TASK_ID_A, expected_version: 2 },
				],
			}).success,
		).toBe(false)
	})

	it('validates ListTasksQuerySchema and DeleteTaskQuerySchema', () => {
		expect(
			ListTasksQuerySchema.parse({ status: 'doing', parent_id: TASK_ID_A, include_subtasks: 'true' }),
		).toEqual({
			status: 'doing',
			parent_id: TASK_ID_A,
			include_subtasks: 'true',
		})
		expect(ListTasksQuerySchema.safeParse({ include_subtasks: 'yes' }).success).toBe(false)
		expect(ListTasksQuerySchema.parse({ limit: '20', cursor: 'abc' })).toEqual({
			limit: 20,
			cursor: 'abc',
		})
		expect(ListActiveTasksQuerySchema.safeParse({ limit: '101' }).success).toBe(false)
		expect(
			ActiveTaskSchema.safeParse({
				id: TASK_ID_A,
				project_id: PROJECT_ID,
				project_name: 'Basis Data',
				project_icon: null,
				parent_id: null,
				title: 'Task',
				status: 'doing',
				description: '',
				color: 'amber',
				position: 1024,
				created_by: 'human',
				created_by_label: null,
				created_at: '2026-12-20T10:00:00.000Z',
				updated_at: '2026-12-20T10:00:00.000Z',
				version: 1,
			}).success,
		).toBe(true)
		expect(DeleteTaskQuerySchema.parse({ expected_version: '4' })).toEqual({ expected_version: 4 })
		expect(DeleteTaskQuerySchema.safeParse({ expected_version: '0' }).success).toBe(false)
		expect(DeleteTaskQuerySchema.safeParse({ expected_version: '2147483647' }).success).toBe(false)
	})
})
