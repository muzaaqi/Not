import { describe, expect, it } from 'bun:test'
import { filterProjectNotes } from '../../src/features/notes/filter-utils'
import type { WebNoteSummary } from '../../src/features/notes/queries'
import { filterBoardTasks } from '../../src/features/tasks/filter-utils'
import type { WebTask } from '../../src/features/tasks/queries'

function makeTask(overrides: Partial<WebTask> & Pick<WebTask, 'id' | 'title'>): WebTask {
	return {
		project_id: '11111111-1111-4111-8111-111111111111',
		parent_id: null,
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

function makeNote(overrides: Partial<WebNoteSummary> & Pick<WebNoteSummary, 'id' | 'title'>): WebNoteSummary {
	return {
		project_id: '11111111-1111-4111-8111-111111111111',
		body_preview: '',
		color: null,
		pinned_at: null,
		is_context: false,
		created_by: 'human',
		created_by_label: null,
		created_at: '2027-01-01T00:00:00.000Z',
		updated_at: '2027-01-01T00:00:00.000Z',
		version: 1,
		...overrides,
	}
}

describe('workspace filter utilities', () => {
	it('filters board tasks by query, creator, and color', () => {
		const tasks = [
			makeTask({
				id: 't1',
				title: 'Write API spec',
				description: 'OpenAPI export',
				color: 'sky',
				created_by: 'agent',
			}),
			makeTask({
				id: 't2',
				title: 'Design logo',
				description: 'Vector mark',
				color: 'lavender',
				created_by: 'human',
			}),
		]
		expect(filterBoardTasks(tasks, { query: '', creator: 'all', color: 'all' })).toHaveLength(2)
		expect(
			filterBoardTasks(tasks, { query: 'openapi', creator: 'all', color: 'all' }).map((task) => task.id),
		).toEqual(['t1'])
		expect(
			filterBoardTasks(tasks, { query: '', creator: 'agent', color: 'all' }).map((task) => task.id),
		).toEqual(['t1'])
		expect(
			filterBoardTasks(tasks, { query: '', creator: 'all', color: 'lavender' }).map((task) => task.id),
		).toEqual(['t2'])
	})

	it('filters project notes by query, scope, and creator', () => {
		const notes = [
			makeNote({
				id: 'n1',
				title: 'Project Context',
				body_preview: 'Live architecture',
				is_context: true,
				created_by: 'agent',
			}),
			makeNote({
				id: 'n2',
				title: 'Meeting Notes',
				body_preview: 'Sprint plan',
				pinned_at: '2027-01-01T00:00:00.000Z',
				created_by: 'human',
			}),
		]
		expect(filterProjectNotes(notes, { query: '', scope: 'all', creator: 'all' })).toHaveLength(2)
		expect(
			filterProjectNotes(notes, { query: 'sprint', scope: 'all', creator: 'all' }).map((note) => note.id),
		).toEqual(['n2'])
		expect(
			filterProjectNotes(notes, { query: '', scope: 'context', creator: 'all' }).map((note) => note.id),
		).toEqual(['n1'])
		expect(
			filterProjectNotes(notes, { query: '', scope: 'pinned', creator: 'all' }).map((note) => note.id),
		).toEqual(['n2'])
		expect(
			filterProjectNotes(notes, { query: '', scope: 'all', creator: 'agent' }).map((note) => note.id),
		).toEqual(['n1'])
	})
})
