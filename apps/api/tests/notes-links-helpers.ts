import type { SQL } from 'drizzle-orm'
import { PgDialect } from 'drizzle-orm/pg-core'
import type { Db, DbProvider } from '../src/db/client'
import { notes, projectMembers, projects, taskNoteLinks, tasks } from '../src/db/schema'
import {
	baseRow,
	baseTaskRow,
	type FakeMember,
	type FakeProjectRow,
	type FakeTaskNoteLinkRow,
	type FakeTaskRow,
} from './helpers'

const pgDialect = new PgDialect()

export type FakeNoteRow = {
	id: string
	projectId: string
	title: string
	bodyMarkdown: string
	pinnedAt: Date | null
	createdBy: 'human' | 'agent'
	createdByUserId: string
	createdByApiKeyId: string | null
	createdByLabel: string | null
	createdAt: Date
	updatedAt: Date
	deletedAt: Date | null
	version: number
}

export const baseNoteRow: FakeNoteRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0301',
	projectId: baseRow.id,
	title: 'Database Design Notes',
	bodyMarkdown: '# Schema\n\n```mermaid\nerDiagram\n  TASK ||--o{ LINK : has\n```\n',
	pinnedAt: null,
	createdBy: 'human',
	createdByUserId: 'user-1',
	createdByApiKeyId: null,
	createdByLabel: null,
	createdAt: new Date('2026-12-20T10:00:00.000Z'),
	updatedAt: new Date('2026-12-21T11:30:00.000Z'),
	deletedAt: null,
	version: 1,
}

export const baseLinkRow: FakeTaskNoteLinkRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0401',
	projectId: baseRow.id,
	taskId: baseTaskRow.id,
	noteId: baseNoteRow.id,
	createdBy: 'human',
	createdByUserId: 'user-1',
	createdByApiKeyId: null,
	createdByLabel: null,
	createdAt: new Date('2026-12-20T10:00:00.000Z'),
	updatedAt: new Date('2026-12-21T11:30:00.000Z'),
	deletedAt: null,
	version: 1,
}

function getEqParam(sqlText: string, params: unknown[], columnSql: string): unknown | undefined {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	const match = sqlText.match(new RegExp(`${escaped}\\s*=\\s*\\$(\\d+)`))
	if (!match) return undefined
	return params[Number(match[1]) - 1]
}

function hasIsNull(sqlText: string, columnSql: string): boolean {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	return new RegExp(`${escaped}\\s+is\\s+null`).test(sqlText)
}

function cloneDate(value: Date | null): Date | null {
	return value ? new Date(value.getTime()) : null
}

function sortNotes(rows: FakeNoteRow[]): FakeNoteRow[] {
	return [...rows].sort((left, right) => {
		const leftPin = left.pinnedAt ? left.pinnedAt.getTime() : -1
		const rightPin = right.pinnedAt ? right.pinnedAt.getTime() : -1
		if (leftPin !== rightPin) return rightPin - leftPin
		return right.updatedAt.getTime() - left.updatedAt.getTime()
	})
}

function runOnceWrapper(execute: () => unknown[]) {
	let executed = false
	let cached: unknown[] = []
	const runOnce = () => {
		if (!executed) {
			executed = true
			cached = execute()
		}
		return cached
	}
	return Object.assign(Promise.resolve().then(runOnce), {
		returning: async () => runOnce(),
	})
}

function makeSelectResult(rows: Array<Record<string, unknown>>) {
	const withLock = (items: Array<Record<string, unknown>>) =>
		Object.assign(Promise.resolve(items), {
			limit: async (count: number) => items.slice(0, count),
			for: () =>
				Object.assign(Promise.resolve(items), {
					limit: async (count: number) => items.slice(0, count),
				}),
		})
	const makeLimit = (items: Array<Record<string, unknown>>) => (count: number) =>
		withLock(items.slice(0, count))
	return Object.assign(Promise.resolve(rows), {
		limit: makeLimit(rows),
		for: () => withLock(rows),
		orderBy: () =>
			Object.assign(Promise.resolve(rows), {
				limit: makeLimit(rows),
				for: () => withLock(rows),
			}),
	})
}

export function createNotesLinksFakeProvider(options: {
	projects?: FakeProjectRow[]
	members?: FakeMember[]
	tasks?: FakeTaskRow[]
	notes?: FakeNoteRow[]
	links?: FakeTaskNoteLinkRow[]
}) {
	const storeProjects = (options.projects ?? [baseRow]).map((row) => ({ ...row }))
	const storeMembers: Array<Required<FakeMember>> = (
		options.members ?? [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }]
	).map((member) => ({
		projectId: member.projectId,
		userId: member.userId,
		role: member.role,
		deletedAt: member.deletedAt ?? null,
		updatedAt: member.updatedAt ?? new Date('2026-12-20T10:00:00.000Z'),
		version: member.version ?? 1,
	}))
	let storeTasks = (options.tasks ?? []).map((row) => ({ ...row }))
	let storeNotes = (options.notes ?? []).map((row) => ({ ...row }))
	let storeLinks = (options.links ?? []).map((row) => ({ ...row }))
	let idCounter = 1
	const counters = { acquired: 0, released: 0 }

	const findActiveProject = (projectId: string, includeArchived: boolean): FakeProjectRow | undefined =>
		storeProjects.find(
			(project) =>
				project.id === projectId &&
				project.deletedAt === null &&
				(includeArchived || project.archivedAt === null),
		)

	const hasActiveMember = (projectId: string, userId: string, includeArchived = true): boolean => {
		if (!findActiveProject(projectId, includeArchived)) return false
		return storeMembers.some(
			(member) => member.projectId === projectId && member.userId === userId && member.deletedAt === null,
		)
	}

	const selectRows = (
		table: unknown,
		query: { sql: string; params: unknown[] },
		joinedTables: unknown[],
	): Array<Record<string, unknown>> => {
		const sqlText = query.sql.toLowerCase()
		const userIdParam = getEqParam(sqlText, query.params, '"project_members"."user_id"')
		const projectIdParam = getEqParam(sqlText, query.params, '"project_members"."project_id"')

		if (table === projectMembers) {
			if (typeof userIdParam !== 'string' || typeof projectIdParam !== 'string') return []
			if (!hasActiveMember(projectIdParam, userIdParam, true)) return []
			return storeMembers.filter(
				(member) =>
					member.projectId === projectIdParam &&
					member.userId === userIdParam &&
					member.deletedAt === null,
			)
		}

		if (table === notes) {
			const noteIdParam = getEqParam(sqlText, query.params, '"notes"."id"')
			const noteProjectParam = getEqParam(sqlText, query.params, '"notes"."project_id"')
			const linkTaskParam = getEqParam(sqlText, query.params, '"task_note_links"."task_id"')
			const hideArchived = hasIsNull(sqlText, '"projects"."archived_at"')
			let matched = storeNotes.filter((note) => {
				if (hasIsNull(sqlText, '"notes"."deleted_at"') && note.deletedAt !== null) return false
				if (noteIdParam !== undefined && note.id !== noteIdParam) return false
				if (noteProjectParam !== undefined && note.projectId !== noteProjectParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(note.projectId, userIdParam, !hideArchived))
					return false
				if (joinedTables.includes(taskNoteLinks)) {
					const linked = storeLinks.some(
						(link) =>
							link.noteId === note.id &&
							link.deletedAt === null &&
							(linkTaskParam === undefined || link.taskId === linkTaskParam),
					)
					if (!linked) return false
				}
				return true
			})
			matched = sortNotes(matched)
			return matched.map((row) => ({ ...row }))
		}

		if (table === tasks) {
			const taskIdParam = getEqParam(sqlText, query.params, '"tasks"."id"')
			const linkNoteParam = getEqParam(sqlText, query.params, '"task_note_links"."note_id"')
			const matched = storeTasks.filter((task) => {
				if (hasIsNull(sqlText, '"tasks"."deleted_at"') && task.deletedAt !== null) return false
				if (taskIdParam !== undefined && task.id !== taskIdParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(task.projectId, userIdParam, true))
					return false
				if (joinedTables.includes(taskNoteLinks)) {
					const linked = storeLinks.some(
						(link) =>
							link.taskId === task.id &&
							link.deletedAt === null &&
							(linkNoteParam === undefined || link.noteId === linkNoteParam),
					)
					if (!linked) return false
				}
				return true
			})
			return matched.map((row) => ({ ...row }))
		}

		if (table === taskNoteLinks) {
			const linkIdParam = getEqParam(sqlText, query.params, '"task_note_links"."id"')
			const matched = storeLinks.filter((link) => {
				if (hasIsNull(sqlText, '"task_note_links"."deleted_at"') && link.deletedAt !== null) return false
				if (linkIdParam !== undefined && link.id !== linkIdParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(link.projectId, userIdParam, true))
					return false
				return true
			})
			return matched.map((row) => ({ ...row }))
		}

		return []
	}

	const queryBuilder = {
		select: () => ({
			from: (table: unknown) => {
				const joinedTables: unknown[] = []
				const chain = {
					innerJoin: (joinedTable: unknown) => {
						joinedTables.push(joinedTable)
						return chain
					},
					where: (condition: SQL) =>
						makeSelectResult(selectRows(table, pgDialect.sqlToQuery(condition), joinedTables)),
				}
				return chain
			},
		}),
		insert: (table: unknown) => ({
			values: (value: Record<string, unknown> | Array<Record<string, unknown>>) => {
				const items = Array.isArray(value) ? value : [value]
				return runOnceWrapper(() => {
					const inserted: unknown[] = []
					for (const item of items) {
						const now = new Date()
						const suffix = String(idCounter).padStart(4, '0')
						idCounter += 1
						if (table === notes) {
							const created: FakeNoteRow = {
								id: (item.id as string | undefined) ?? `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f30${suffix}`,
								projectId: String(item.projectId),
								title: String(item.title),
								bodyMarkdown: (item.bodyMarkdown as string | undefined) ?? '',
								pinnedAt: (item.pinnedAt as Date | null | undefined) ?? null,
								createdBy: (item.createdBy as 'human' | 'agent' | undefined) ?? 'human',
								createdByUserId: String(item.createdByUserId ?? 'user-1'),
								createdByApiKeyId: (item.createdByApiKeyId as string | null | undefined) ?? null,
								createdByLabel: (item.createdByLabel as string | null | undefined) ?? null,
								createdAt: now,
								updatedAt: now,
								deletedAt: null,
								version: 1,
							}
							storeNotes.push(created)
							inserted.push({ ...created })
						} else if (table === taskNoteLinks) {
							const taskId = String(item.taskId)
							const noteId = String(item.noteId)
							const projectId = String(item.projectId)
							const duplicate = storeLinks.some(
								(link) => link.taskId === taskId && link.noteId === noteId && link.deletedAt === null,
							)
							if (duplicate) {
								throw { code: '23505', message: 'duplicate key value violates unique constraint' }
							}
							const targetTask = storeTasks.find((task) => task.id === taskId && task.deletedAt === null)
							const targetNote = storeNotes.find((note) => note.id === noteId && note.deletedAt === null)
							if (!targetTask || !targetNote) {
								throw new Error('task_note_links references missing or deleted task or note')
							}
							if (targetTask.projectId !== projectId || targetNote.projectId !== projectId) {
								throw new Error('task and note must belong to the same project as the link')
							}
							const created: FakeTaskNoteLinkRow = {
								id: (item.id as string | undefined) ?? `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f40${suffix}`,
								projectId,
								taskId,
								noteId,
								createdBy: (item.createdBy as 'human' | 'agent' | undefined) ?? 'human',
								createdByUserId: String(item.createdByUserId ?? 'user-1'),
								createdByApiKeyId: (item.createdByApiKeyId as string | null | undefined) ?? null,
								createdByLabel: (item.createdByLabel as string | null | undefined) ?? null,
								createdAt: now,
								updatedAt: now,
								deletedAt: null,
								version: 1,
							}
							storeLinks.push(created)
							inserted.push({ ...created })
						}
					}
					return inserted
				})
			},
		}),
		update: (table: unknown) => ({
			set: (values: Record<string, unknown>) => ({
				where: (condition: SQL) => {
					const query = pgDialect.sqlToQuery(condition)
					const sqlText = query.sql.toLowerCase()
					return runOnceWrapper(() => {
						if (table === taskNoteLinks) {
							const idParam = getEqParam(sqlText, query.params, '"task_note_links"."id"')
							const noteIdParam = getEqParam(sqlText, query.params, '"task_note_links"."note_id"')
							const versionParam = getEqParam(sqlText, query.params, '"task_note_links"."version"')
							const updated: FakeTaskNoteLinkRow[] = []
							for (const link of storeLinks) {
								if (hasIsNull(sqlText, '"task_note_links"."deleted_at"') && link.deletedAt !== null) continue
								if (idParam !== undefined && link.id !== idParam) continue
								if (noteIdParam !== undefined && link.noteId !== noteIdParam) continue
								if (versionParam !== undefined && link.version !== versionParam) continue
								if ('deletedAt' in values) link.deletedAt = values.deletedAt as Date | null
								if (values.updatedAt instanceof Date) link.updatedAt = values.updatedAt
								link.version += 1
								updated.push({ ...link })
							}
							return updated
						}
						if (table === notes) {
							const idParam = getEqParam(sqlText, query.params, '"notes"."id"')
							const versionParam = getEqParam(sqlText, query.params, '"notes"."version"')
							const updated: FakeNoteRow[] = []
							for (const note of storeNotes) {
								if (hasIsNull(sqlText, '"notes"."deleted_at"') && note.deletedAt !== null) continue
								if (idParam !== undefined && note.id !== idParam) continue
								if (versionParam !== undefined && note.version !== versionParam) continue
								if ('projectId' in values && typeof values.projectId === 'string') {
									const hasActiveLink = storeLinks.some(
										(link) => link.noteId === note.id && link.deletedAt === null,
									)
									if (hasActiveLink && values.projectId !== note.projectId) {
										throw new Error('cannot move note while active task_note_links exist')
									}
									note.projectId = values.projectId
								}
								if ('title' in values && typeof values.title === 'string') note.title = values.title
								if ('bodyMarkdown' in values && typeof values.bodyMarkdown === 'string')
									note.bodyMarkdown = values.bodyMarkdown
								if ('pinnedAt' in values) note.pinnedAt = values.pinnedAt as Date | null
								if ('deletedAt' in values) note.deletedAt = values.deletedAt as Date | null
								if (values.updatedAt instanceof Date) note.updatedAt = values.updatedAt
								note.version += 1
								updated.push({ ...note })
							}
							return updated
						}
						return []
					})
				},
			}),
		}),
	}

	const db = {
		...queryBuilder,
		transaction: async <Result>(callback: (transaction: unknown) => Promise<Result>): Promise<Result> => {
			const tasksSnapshot = storeTasks.map((row) => ({
				...row,
				createdAt: new Date(row.createdAt.getTime()),
				updatedAt: new Date(row.updatedAt.getTime()),
				deletedAt: cloneDate(row.deletedAt),
			}))
			const notesSnapshot = storeNotes.map((row) => ({
				...row,
				pinnedAt: cloneDate(row.pinnedAt),
				createdAt: new Date(row.createdAt.getTime()),
				updatedAt: new Date(row.updatedAt.getTime()),
				deletedAt: cloneDate(row.deletedAt),
			}))
			const linksSnapshot = storeLinks.map((row) => ({
				...row,
				createdAt: new Date(row.createdAt.getTime()),
				updatedAt: new Date(row.updatedAt.getTime()),
				deletedAt: cloneDate(row.deletedAt),
			}))
			try {
				return await callback(queryBuilder)
			} catch (error) {
				storeTasks = tasksSnapshot
				storeNotes = notesSnapshot
				storeLinks = linksSnapshot
				throw error
			}
		},
	} as unknown as Db

	const provider: DbProvider = async () => {
		counters.acquired += 1
		return {
			db,
			release: async () => {
				counters.released += 1
			},
		}
	}

	return {
		provider,
		db,
		counters,
		get tasks() {
			return storeTasks
		},
		get notes() {
			return storeNotes
		},
		get links() {
			return storeLinks
		},
	}
}
