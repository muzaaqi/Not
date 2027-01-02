import type { WebNoteSummary } from './queries'

export type NoteCreatorFilter = 'all' | 'human' | 'agent'
export type NoteScopeFilter = 'all' | 'pinned' | 'context'

export type NotesFilterState = {
	query: string
	scope: NoteScopeFilter
	creator: NoteCreatorFilter
}

export function filterProjectNotes(
	notes: readonly WebNoteSummary[],
	filters: NotesFilterState,
): WebNoteSummary[] {
	const normalizedQuery = filters.query.trim().toLowerCase()
	return notes.filter((note) => {
		if (filters.creator !== 'all' && note.created_by !== filters.creator) {
			return false
		}
		if (filters.scope === 'pinned' && note.pinned_at === null) {
			return false
		}
		if (filters.scope === 'context' && !note.is_context) {
			return false
		}
		if (normalizedQuery) {
			const matchesTitle = note.title.toLowerCase().includes(normalizedQuery)
			const matchesPreview = note.body_preview.toLowerCase().includes(normalizedQuery)
			if (!matchesTitle && !matchesPreview) {
				return false
			}
		}
		return true
	})
}
