export const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function isValidUuid(value: unknown): value is string {
	return typeof value === 'string' && UUID_PATTERN.test(value)
}

export const TASK_STATUSES = ['todo', 'doing', 'done'] as const
export type TaskStatusLiteral = (typeof TASK_STATUSES)[number]

export function isTaskStatus(value: unknown): value is TaskStatusLiteral {
	return value === 'todo' || value === 'doing' || value === 'done'
}
