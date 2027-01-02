import type { WebTask, WebTaskStatus } from './queries'

export type KanbanColumns = Record<WebTaskStatus, WebTask[]>

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export type ProjectWorkspaceSearch = {
	tab?: 'board' | 'notes'
	task?: string
	note?: string
}

function isValidUuid(value: unknown): value is string {
	return typeof value === 'string' && UUID_PATTERN.test(value)
}

export function splitTopLevelAndSubtasks(tasks: readonly WebTask[]): {
	topLevel: WebTask[]
	subtasksByParent: Map<string, WebTask[]>
} {
	const topLevel: WebTask[] = []
	const subtasksByParent = new Map<string, WebTask[]>()

	for (const task of tasks) {
		if (task.parent_id === null) {
			topLevel.push(task)
		} else {
			const existing = subtasksByParent.get(task.parent_id)
			if (existing) {
				existing.push(task)
			} else {
				subtasksByParent.set(task.parent_id, [task])
			}
		}
	}

	topLevel.sort((first, second) => first.position - second.position)
	for (const subtasks of subtasksByParent.values()) {
		subtasks.sort((first, second) => first.position - second.position)
	}

	return { topLevel, subtasksByParent }
}

export function groupTasksByStatus(tasks: readonly WebTask[]): KanbanColumns {
	const { topLevel } = splitTopLevelAndSubtasks(tasks)
	const columns: KanbanColumns = {
		todo: [],
		doing: [],
		done: [],
	}

	for (const task of topLevel) {
		columns[task.status].push(task)
	}

	return columns
}

export function computeOptimisticMove(
	columns: KanbanColumns,
	taskId: string,
	targetStatus: WebTaskStatus,
	targetIndex: number,
): KanbanColumns {
	let movingTask: WebTask | undefined
	const nextColumns: KanbanColumns = {
		todo: [],
		doing: [],
		done: [],
	}

	for (const status of ['todo', 'doing', 'done'] as const) {
		for (const task of columns[status]) {
			if (task.id === taskId) {
				movingTask = task
			} else {
				nextColumns[status].push(task)
			}
		}
	}

	if (!movingTask) {
		return columns
	}

	const destination = nextColumns[targetStatus]
	const clampedIndex = Math.max(0, Math.min(targetIndex, destination.length))
	destination.splice(clampedIndex, 0, { ...movingTask, status: targetStatus })

	return nextColumns
}

export function buildReorderPayload(status: WebTaskStatus, columnTasks: readonly WebTask[]) {
	return {
		status,
		parent_id: null as null,
		items: columnTasks.map((task) => ({
			id: task.id,
			expected_version: task.version,
		})),
	}
}

export function parseProjectWorkspaceSearch(search: Record<string, unknown>): ProjectWorkspaceSearch {
	const tab = search.tab === 'notes' ? 'notes' : 'board'
	const result: ProjectWorkspaceSearch = { tab }
	if (isValidUuid(search.task)) {
		result.task = search.task
	}
	if (isValidUuid(search.note)) {
		result.note = search.note
	}
	return result
}
