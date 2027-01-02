import { isValidUuid } from '../../lib/validation'
import type { WebTask, WebTaskStatus } from './queries'

export type KanbanColumns = Record<WebTaskStatus, WebTask[]>

export type ProjectWorkspaceSearch = {
	tab?: 'board' | 'notes'
	task?: string
	note?: string
}

function compareTasks(first: WebTask, second: WebTask): number {
	if (first.position !== second.position) {
		return first.position - second.position
	}
	const createdOrder = first.created_at.localeCompare(second.created_at)
	if (createdOrder !== 0) {
		return createdOrder
	}
	return first.id.localeCompare(second.id)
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

	topLevel.sort(compareTasks)
	for (const subtasks of subtasksByParent.values()) {
		subtasks.sort(compareTasks)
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

export function computeInsertPosition(destinationTasks: readonly WebTask[], targetIndex: number): number {
	const clamped = Math.max(0, Math.min(targetIndex, destinationTasks.length))
	if (destinationTasks.length === 0) {
		return 1024
	}
	if (clamped === 0) {
		const firstPosition = destinationTasks[0]?.position ?? 1024
		return firstPosition > 1 ? Math.floor(firstPosition / 2) : 0
	}
	if (clamped >= destinationTasks.length) {
		const lastPosition = destinationTasks[destinationTasks.length - 1]?.position ?? 0
		return lastPosition + 1024
	}
	const prevPosition = destinationTasks[clamped - 1]?.position ?? 0
	const nextPosition = destinationTasks[clamped]?.position ?? prevPosition + 1024
	return Math.floor((prevPosition + nextPosition) / 2)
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
