import { describe, expect, it } from 'bun:test'
import { sortProjectsForSidebar } from '../../src/features/projects/queries'
import type { WebProject } from '../../src/lib/api-client'

function makeProject(overrides: Partial<WebProject>): WebProject {
	return {
		id: '00000000-0000-0000-0000-000000000001',
		name: 'Project',
		icon: null,
		color: null,
		is_inbox: false,
		pinned_at: null,
		archived_at: null,
		created_by: 'human',
		created_by_label: null,
		created_at: '2027-01-01T00:00:00.000Z',
		updated_at: '2027-01-01T00:00:00.000Z',
		version: 1,
		...overrides,
	}
}

describe('sortProjectsForSidebar', () => {
	it('places inbox first, then pinned projects, then alphabetical by name', () => {
		const unsorted = [
			makeProject({ id: '3', name: 'Zeta' }),
			makeProject({ id: '2', name: 'Beta', pinned_at: '2027-01-01T00:00:00.000Z' }),
			makeProject({ id: '1', name: 'General', is_inbox: true }),
			makeProject({ id: '4', name: 'Alpha' }),
		]

		const sorted = sortProjectsForSidebar(unsorted)
		expect(sorted.map((project) => project.id)).toEqual(['1', '2', '4', '3'])
	})
})
