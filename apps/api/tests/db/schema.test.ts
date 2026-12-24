import { describe, expect, it } from 'bun:test'
import { getColumns } from 'drizzle-orm'
import { getTableConfig } from 'drizzle-orm/pg-core'
import { notes, projectMembers, projects, taskNoteLinks, tasks } from '../../src/db/schema'

const SNAKE_CASE_PATTERN = /^[a-z][a-z0-9_]*$/
const SHARED_COLUMNS = [
	'id',
	'created_by',
	'created_by_user_id',
	'created_at',
	'updated_at',
	'deleted_at',
	'version',
]

describe('schema invariants', () => {
	it('uses snake_case column names and shared sync fields on every table', () => {
		const allTables = [projects, projectMembers, tasks, notes, taskNoteLinks]
		for (const table of allTables) {
			const columnNames = Object.values(getColumns(table)).map((column) => column.name)
			for (const columnName of columnNames) {
				expect(columnName).toMatch(SNAKE_CASE_PATTERN)
			}
			for (const sharedColumn of SHARED_COLUMNS) {
				expect(columnNames).toContain(sharedColumn)
			}
		}
	})

	it('enforces one active General project per user via partial unique index', () => {
		const config = getTableConfig(projects)
		const inboxIndex = config.indexes.find((item) => item.config.name === 'projects_one_inbox_per_user')

		expect(inboxIndex).toBeDefined()
		expect(inboxIndex?.config.unique).toBe(true)
		expect(inboxIndex?.config.where).toBeDefined()
	})

	it('keeps project_members and task_note_links soft-deletable with partial unique indexes', () => {
		const membersConfig = getTableConfig(projectMembers)
		const linksConfig = getTableConfig(taskNoteLinks)

		expect(membersConfig.primaryKeys).toHaveLength(0)
		expect(linksConfig.primaryKeys).toHaveLength(0)

		const memberUnique = membersConfig.indexes.find(
			(item) => item.config.name === 'project_members_active_unique',
		)
		const linkUnique = linksConfig.indexes.find(
			(item) => item.config.name === 'task_note_links_active_unique',
		)

		expect(memberUnique?.config.unique).toBe(true)
		expect(memberUnique?.config.where).toBeDefined()
		expect(linkUnique?.config.unique).toBe(true)
		expect(linkUnique?.config.where).toBeDefined()
	})

	it('configures task_status enum, subtask self-reference, and board/note indexes', () => {
		const taskColumns = getColumns(tasks)
		expect(taskColumns.status.enumValues).toEqual(['todo', 'doing', 'done'])

		const tasksConfig = getTableConfig(tasks)
		const selfForeignKey = tasksConfig.foreignKeys.find(
			(foreignKey) =>
				foreignKey.reference().columns.some((column) => column.name === 'parent_id') &&
				foreignKey.reference().foreignTable === tasks,
		)
		expect(selfForeignKey).toBeDefined()

		const taskIndexNames = tasksConfig.indexes.map((item) => item.config.name)
		expect(taskIndexNames).toContain('tasks_board_idx')
		expect(taskIndexNames).toContain('tasks_parent_idx')

		const noteIndexNames = getTableConfig(notes).indexes.map((item) => item.config.name)
		expect(noteIndexNames).toContain('notes_project_recent_idx')
	})
})
