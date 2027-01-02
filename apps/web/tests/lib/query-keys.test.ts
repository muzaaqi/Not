import { describe, expect, it } from 'bun:test'
import { queryKeys } from '../../src/lib/query-keys'

describe('queryKeys', () => {
	it('produces stable hierarchical keys for projects, tasks, and notes', () => {
		expect(queryKeys.projects.all).toEqual(['projects'])
		expect(queryKeys.projects.list({ includeArchived: false })).toEqual([
			'projects',
			'list',
			{ includeArchived: false },
		])
		expect(queryKeys.projects.detail('proj-1')).toEqual(['projects', 'detail', 'proj-1'])
		expect(queryKeys.tasks.byProject('proj-1')).toEqual(['tasks', 'project', 'proj-1'])
		expect(queryKeys.tasks.notes('task-1')).toEqual(['tasks', 'notes', 'task-1'])
		expect(queryKeys.notes.byProject('proj-1')).toEqual(['notes', 'project', 'proj-1'])
		expect(queryKeys.notes.revisions('note-1')).toEqual(['notes', 'revisions', 'note-1'])
		expect(queryKeys.notes.revisionDetail('note-1', 'rev-1')).toEqual([
			'notes',
			'revisions',
			'note-1',
			'rev-1',
		])
		expect(queryKeys.notes.tasks('note-1')).toEqual(['notes', 'tasks', 'note-1'])
	})
})
