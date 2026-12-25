import { describe, expect, it } from 'bun:test'
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const SNAKE_CASE_PATTERN = /^[a-z][a-z0-9_]*$/
const DRIZZLE_DIR = join(import.meta.dir, '../../drizzle')

function readAllMigrationSql(): string {
	const entries = readdirSync(DRIZZLE_DIR, { withFileTypes: true })
		.filter((entry) => entry.isDirectory())
		.sort((left, right) => left.name.localeCompare(right.name))
	return entries
		.map((entry) => readFileSync(join(DRIZZLE_DIR, entry.name, 'migration.sql'), 'utf8'))
		.join('\n')
}

describe('migrations', () => {
	it('uses snake_case for every double-quoted SQL identifier', () => {
		const sql = readAllMigrationSql()
		const matches = sql.matchAll(/"([^"]+)"/g)
		for (const match of matches) {
			expect(match[1]).toMatch(SNAKE_CASE_PATTERN)
		}
	})

	it('creates required partial unique indexes, revisions unique index, and same-project link trigger', () => {
		const sql = readAllMigrationSql()
		expect(sql).toContain('projects_one_inbox_per_user')
		expect(sql).toContain('project_members_active_unique')
		expect(sql).toContain('task_note_links_active_unique')
		expect(sql).toContain('note_revisions_note_rev_unique')
		expect(sql).toContain('tasks_parent_same_project_fkey')
		expect(sql).toContain('ON UPDATE CASCADE')
		expect(sql).toContain('enforce_task_note_link_same_project')
		expect(sql).toContain('task_note_links_task_same_project_fkey')
		expect(sql).toContain('task_note_links_note_same_project_fkey')
		expect(sql).toContain('DROP CONSTRAINT "task_note_links_task_same_project_fkey"')
		expect(sql).toContain('DROP CONSTRAINT "task_note_links_note_same_project_fkey"')
		expect(sql).toContain('enforce_no_active_links_on_move')
		expect(sql).toContain('tasks_no_active_links_on_move_trigger')
		expect(sql).toContain('notes_no_active_links_on_move_trigger')
		expect(sql).toContain('FOR SHARE')
		expect(sql).toContain('rate_limits')
		expect(sql).toContain('WHERE "deleted_at" IS NULL')
	})
})
