import type { CardColorValue } from '../../components/card-color-picker'
import type { WebTask } from './queries'

export type CreatorFilter = 'all' | 'human' | 'agent'
export type CardColorFilter = 'all' | Exclude<CardColorValue, null>

export type BoardFilterState = {
	query: string
	creator: CreatorFilter
	color: CardColorFilter
}

export function filterBoardTasks(tasks: readonly WebTask[], filters: BoardFilterState): WebTask[] {
	const normalizedQuery = filters.query.trim().toLowerCase()
	return tasks.filter((task) => {
		if (filters.creator !== 'all' && task.created_by !== filters.creator) {
			return false
		}
		if (filters.color !== 'all' && task.color !== filters.color) {
			return false
		}
		if (normalizedQuery) {
			const matchesTitle = task.title.toLowerCase().includes(normalizedQuery)
			const matchesDescription = task.description.toLowerCase().includes(normalizedQuery)
			if (!matchesTitle && !matchesDescription) {
				return false
			}
		}
		return true
	})
}
