import { describe, expect, it } from 'bun:test'
import { getColumns } from 'drizzle-orm'
import { getTableConfig } from 'drizzle-orm/pg-core'
import {
	accounts,
	apikeys,
	cardColor,
	devicePlatform,
	devicePushTokens,
	jwks,
	noteRevisions,
	notes,
	oauthAccessTokens,
	oauthClientAssertions,
	oauthClientResources,
	oauthClients,
	oauthConsents,
	oauthRefreshTokens,
	oauthResources,
	projectMembers,
	projects,
	rateLimits,
	sessions,
	taskNoteLinks,
	tasks,
	users,
	verifications,
} from '../../src/db/schema'

const SNAKE_CASE_PATTERN = /^[a-z][a-z0-9_]*$/
const SHARED_COLUMNS = [
	'id',
	'created_by',
	'created_by_user_id',
	'created_by_api_key_id',
	'created_by_label',
	'created_at',
	'updated_at',
	'deleted_at',
	'version',
]

describe('schema invariants', () => {
	it('defines Better Auth, API key, and rate limit tables with snake_case columns and indexes', () => {
		const authTables = [users, sessions, accounts, verifications, apikeys, rateLimits]
		for (const table of authTables) {
			const columnNames = Object.values(getColumns(table)).map((column) => column.name)
			for (const columnName of columnNames) {
				expect(columnName).toMatch(SNAKE_CASE_PATTERN)
			}
			for (const indexConfig of getTableConfig(table).indexes) {
				expect(indexConfig.config.name).toMatch(SNAKE_CASE_PATTERN)
			}
		}
	})

	it('uses snake_case column names and shared sync/attribution fields on every domain table', () => {
		const domainTables = [projects, projectMembers, tasks, notes, taskNoteLinks]
		for (const table of domainTables) {
			const columns = getColumns(table)
			const columnNames = Object.values(columns).map((column) => column.name)
			for (const columnName of columnNames) {
				expect(columnName).toMatch(SNAKE_CASE_PATTERN)
			}
			for (const sharedColumn of SHARED_COLUMNS) {
				expect(columnNames).toContain(sharedColumn)
			}
			expect(columns.createdByUserId.notNull).toBe(true)
		}
	})

	it('enforces one active General project per user, pinned_at, and CHECK constraints on projects', () => {
		const config = getTableConfig(projects)
		const columnNames = Object.values(getColumns(projects)).map((column) => column.name)
		const inboxIndex = config.indexes.find((item) => item.config.name === 'projects_one_inbox_per_user')
		const checkNames = config.checks.map((item) => item.name)

		expect(columnNames).toContain('pinned_at')
		expect(inboxIndex?.config.unique).toBe(true)
		expect(inboxIndex?.config.where).toBeDefined()
		expect(checkNames).toContain('projects_name_non_empty')
		expect(checkNames).toContain('projects_version_positive')
	})

	it('keeps project_members and task_note_links soft-deletable with partial unique indexes and project_id', () => {
		const membersConfig = getTableConfig(projectMembers)
		const linksConfig = getTableConfig(taskNoteLinks)
		const linkColumnNames = Object.values(getColumns(taskNoteLinks)).map((column) => column.name)

		expect(membersConfig.primaryKeys).toHaveLength(0)
		expect(linksConfig.primaryKeys).toHaveLength(0)
		expect(linkColumnNames).toContain('project_id')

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

	it('configures task_status enum, composite same-project subtask FK with cascade, checks, and indexes', () => {
		const taskColumns = getColumns(tasks)
		expect(taskColumns.status.enumValues).toEqual(['todo', 'doing', 'done'])

		const tasksConfig = getTableConfig(tasks)
		const parentForeignKey = tasksConfig.foreignKeys.find(
			(foreignKey) => foreignKey.getName() === 'tasks_parent_same_project_fkey',
		)
		expect(parentForeignKey).toBeDefined()
		expect(parentForeignKey?.onUpdate).toBe('cascade')

		const taskCheckNames = tasksConfig.checks.map((item) => item.name)
		expect(taskCheckNames).toContain('tasks_no_self_parent')
		expect(taskCheckNames).toContain('tasks_title_non_empty')
		expect(taskCheckNames).toContain('tasks_position_non_negative')
		expect(taskCheckNames).toContain('tasks_version_positive')

		const taskIndexNames = tasksConfig.indexes.map((item) => item.config.name)
		expect(taskIndexNames).toContain('tasks_board_idx')
		expect(taskIndexNames).toContain('tasks_parent_idx')
		expect(taskIndexNames).toContain('tasks_active_idx')
	})

	it('configures notes pinned_at, global recent index, and note_revisions invariants', () => {
		const noteColumnNames = Object.values(getColumns(notes)).map((column) => column.name)
		const noteIndexNames = getTableConfig(notes).indexes.map((item) => item.config.name)

		expect(noteColumnNames).toContain('pinned_at')
		expect(noteIndexNames).toContain('notes_project_recent_idx')
		expect(noteIndexNames).toContain('notes_global_recent_idx')

		const revConfig = getTableConfig(noteRevisions)
		const revColumnNames = Object.values(getColumns(noteRevisions)).map((column) => column.name)
		const revUnique = revConfig.indexes.find((item) => item.config.name === 'note_revisions_note_rev_unique')
		const revCheckNames = revConfig.checks.map((item) => item.name)

		expect(revColumnNames).toContain('revision_number')
		expect(revColumnNames).toContain('created_by_label')
		expect(revUnique?.config.unique).toBe(true)
		expect(revCheckNames).toContain('note_revisions_number_positive')
	})

	it('defines card_color enum without teal and nullable color columns on projects, tasks, and notes', () => {
		expect(cardColor.enumValues).toEqual(['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'])
		expect(cardColor.enumValues).not.toContain('teal')

		for (const table of [projects, tasks, notes]) {
			const columns = getColumns(table)
			expect(columns.color).toBeDefined()
			expect(columns.color.name).toBe('color')
			expect(columns.color.notNull).toBe(false)
			expect(columns.color.enumValues).toEqual(['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'])
		}
	})

	it('defines Better Auth OAuth and JWKS tables with snake_case columns, indexes, and foreign keys', () => {
		const oauthTables = [
			jwks,
			oauthClients,
			oauthResources,
			oauthClientResources,
			oauthRefreshTokens,
			oauthAccessTokens,
			oauthConsents,
			oauthClientAssertions,
		]
		for (const table of oauthTables) {
			const columnNames = Object.values(getColumns(table)).map((column) => column.name)
			for (const columnName of columnNames) {
				expect(columnName).toMatch(SNAKE_CASE_PATTERN)
			}
			for (const indexConfig of getTableConfig(table).indexes) {
				expect(indexConfig.config.name).toMatch(SNAKE_CASE_PATTERN)
			}
		}

		const clientColumns = getColumns(oauthClients)
		expect(clientColumns.clientId.isUnique).toBe(true)

		const refreshConfig = getTableConfig(oauthRefreshTokens)
		const refreshFkTables = refreshConfig.foreignKeys.map(
			(foreignKey) => getTableConfig(foreignKey.reference().foreignTable).name,
		)
		expect(refreshFkTables).toContain('oauth_clients')
		expect(refreshFkTables).toContain('sessions')
		expect(refreshFkTables).toContain('users')

		const accessConfig = getTableConfig(oauthAccessTokens)
		const accessFkTables = accessConfig.foreignKeys.map(
			(foreignKey) => getTableConfig(foreignKey.reference().foreignTable).name,
		)
		expect(accessFkTables).toContain('oauth_clients')
		expect(accessFkTables).toContain('sessions')
		expect(accessFkTables).toContain('users')
		expect(accessFkTables).toContain('oauth_refresh_tokens')
	})

	it('defines device_push_tokens with snake_case columns, shared fields, and active token partial unique index', () => {
		expect(devicePlatform.enumValues).toEqual(['android'])

		const columns = getColumns(devicePushTokens)
		const columnNames = Object.values(columns).map((column) => column.name)
		for (const columnName of columnNames) {
			expect(columnName).toMatch(SNAKE_CASE_PATTERN)
		}
		for (const sharedColumn of SHARED_COLUMNS) {
			expect(columnNames).toContain(sharedColumn)
		}
		expect(columnNames).toContain('user_id')
		expect(columnNames).toContain('token')
		expect(columnNames).toContain('platform')
		expect(columnNames).toContain('last_seen_at')

		const tableConfig = getTableConfig(devicePushTokens)
		const activeTokenIndex = tableConfig.indexes.find(
			(item) => item.config.name === 'device_push_tokens_active_token_uidx',
		)
		const userActiveIndex = tableConfig.indexes.find(
			(item) => item.config.name === 'device_push_tokens_user_active_idx',
		)
		expect(activeTokenIndex?.config.unique).toBe(true)
		expect(activeTokenIndex?.config.where).toBeDefined()
		expect(userActiveIndex).toBeDefined()
	})
})
