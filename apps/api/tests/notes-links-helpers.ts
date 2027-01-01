import type { SQL } from 'drizzle-orm'
import { PgDialect } from 'drizzle-orm/pg-core'
import type { Db, DbProvider } from '../src/db/client'
import { notes, projectMembers, taskNoteLinks, tasks } from '../src/db/schema'
import type { CardColor } from '../src/utils/card-color'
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
	color: CardColor | null
	pinnedAt: Date | null
	isContext: boolean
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
	color: null,
	pinnedAt: null,
	isContext: false,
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

function getInParams(sqlText: string, params: unknown[], columnSql: string): unknown[] | undefined {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	const match = sqlText.match(new RegExp(`${escaped}\\s+in\\s*\\(([^)]+)\\)`))
	if (!match?.[1]) return undefined
	const indices = match[1].match(/\$(\d+)/g) ?? []
	return indices.map((token) => params[Number(token.slice(1)) - 1])
}

function hasIsNull(sqlText: string, columnSql: string): boolean {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	return new RegExp(`${escaped}\\s+is\\s+null`).test(sqlText)
}

function cloneDate(value: Date | null): Date | null {
	return value ? new Date(value.getTime()) : null
}

function compareByOrderClauses(
	left: Record<string, unknown>,
	right: Record<string, unknown>,
	orderSqls: string[],
): number {
	for (const orderSql of orderSqls) {
		const normalized = orderSql.toLowerCase()
		if (normalized.includes('"pinned_at"') && normalized.includes('desc')) {
			const leftPin = left.pinnedAt instanceof Date ? left.pinnedAt.getTime() : -1
			const rightPin = right.pinnedAt instanceof Date ? right.pinnedAt.getTime() : -1
			if (leftPin !== rightPin) return rightPin - leftPin
			continue
		}
		if (normalized.includes('"updated_at"') && normalized.includes('desc')) {
			const leftUpdated = left.updatedAt instanceof Date ? left.updatedAt.getTime() : 0
			const rightUpdated = right.updatedAt instanceof Date ? right.updatedAt.getTime() : 0
			if (leftUpdated !== rightUpdated) return rightUpdated - leftUpdated
			continue
		}
		if (normalized.includes('"position"') && normalized.includes('asc')) {
			const leftPos = typeof left.position === 'number' ? left.position : 0
			const rightPos = typeof right.position === 'number' ? right.position : 0
			if (leftPos !== rightPos) return leftPos - rightPos
			continue
		}
		if (normalized.includes('"created_at"') && normalized.includes('asc')) {
			const leftCreated = left.createdAt instanceof Date ? left.createdAt.getTime() : 0
			const rightCreated = right.createdAt instanceof Date ? right.createdAt.getTime() : 0
			if (leftCreated !== rightCreated) return leftCreated - rightCreated
			continue
		}
		if (normalized.includes('"id"') && normalized.includes('desc')) {
			const leftId = String(left.id ?? '')
			const rightId = String(right.id ?? '')
			if (leftId !== rightId) return rightId.localeCompare(leftId)
		}
	}
	return 0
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

function makeSelectResult(items: Array<Record<string, unknown>>) {
	const withLock = (lockedItems: Array<Record<string, unknown>>) =>
		Object.assign(Promise.resolve(lockedItems), {
			limit: async (count: number) => lockedItems.slice(0, count),
			for: () =>
				Object.assign(Promise.resolve(lockedItems), {
					limit: async (count: number) => lockedItems.slice(0, count),
				}),
		})
	const makeLimit = (limitedItems: Array<Record<string, unknown>>) => (count: number) =>
		withLock(limitedItems.slice(0, count))
	return Object.assign(Promise.resolve(items), {
		limit: makeLimit(items),
		for: () => withLock(items),
		orderBy: (...orderExpressions: SQL[]) => {
			const orderSqls = orderExpressions.map((expression) => pgDialect.sqlToQuery(expression).sql)
			const ordered = [...items].sort((left, right) => compareByOrderClauses(left, right, orderSqls))
			return Object.assign(Promise.resolve(ordered), {
				limit: makeLimit(ordered),
				for: () => withLock(ordered),
			})
		},
	})
}

export function createNotesLinksFakeProvider(options: {
	projects?: FakeProjectRow[]
	members?: FakeMember[]
	tasks?: FakeTaskRow[]
	notes?: FakeNoteRow[]
	links?: FakeTaskNoteLinkRow[]
}) {
	let storeProjects = (options.projects ?? [baseRow]).map((project) => ({ ...project }))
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
	let storeTasks = (options.tasks ?? []).map((task) => ({ ...task }))
	let storeNotes = (options.notes ?? []).map((note) => ({ ...note }))
	let storeLinks = (options.links ?? []).map((link) => ({ ...link }))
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

	function matchesNoteCursor(note: FakeNoteRow, sqlText: string, params: unknown[]): boolean {
		const idMatch = sqlText.match(/"notes"\."id"\s*<\s*\$(\d+)/)
		if (!idMatch) return true
		const cursorId = String(params[Number(idMatch[1]) - 1])
		const updatedMatch = sqlText.match(/"notes"\."updated_at"\s*<\s*\$(\d+)/)
		const updatedAtMs = updatedMatch ? Date.parse(String(params[Number(updatedMatch[1]) - 1])) : 0
		const pinnedMatch = sqlText.match(/"notes"\."pinned_at"\s*<\s*\$(\d+)/)
		const pinnedAtMs = pinnedMatch ? Date.parse(String(params[Number(pinnedMatch[1]) - 1])) : null

		if (pinnedAtMs !== null) {
			if (note.pinnedAt === null) return true
			const notePinMs = note.pinnedAt.getTime()
			if (notePinMs < pinnedAtMs) return true
			if (notePinMs > pinnedAtMs) return false
		} else if (note.pinnedAt !== null) {
			return false
		}

		const noteUpdatedMs = note.updatedAt.getTime()
		if (noteUpdatedMs < updatedAtMs) return true
		if (noteUpdatedMs > updatedAtMs) return false
		return note.id.localeCompare(cursorId) < 0
	}

	function matchesTaskCursor(task: FakeTaskRow, sqlText: string, params: unknown[]): boolean {
		const posMatch = sqlText.match(/"tasks"\."position"\s*>\s*\$(\d+)/)
		if (!posMatch) return true
		const cursorPos = Number(params[Number(posMatch[1]) - 1])
		const createdMatch = sqlText.match(/"tasks"\."created_at"\s*>\s*\$(\d+)/)
		const cursorCreatedMs = createdMatch ? Date.parse(String(params[Number(createdMatch[1]) - 1])) : 0
		const idMatch = sqlText.match(/"tasks"\."id"\s*>\s*\$(\d+)/)
		const cursorId = idMatch ? String(params[Number(idMatch[1]) - 1]) : ''
		if (task.position > cursorPos) return true
		if (task.position < cursorPos) return false
		const taskCreatedMs = task.createdAt.getTime()
		if (taskCreatedMs > cursorCreatedMs) return true
		if (taskCreatedMs < cursorCreatedMs) return false
		return task.id.localeCompare(cursorId) > 0
	}

	const selectRows = (
		table: unknown,
		fields: Record<string, unknown> | undefined,
		query: { sql: string; params: unknown[] },
		joinedTables: unknown[],
	): Array<Record<string, unknown>> => {
		const sqlText = query.sql.toLowerCase()
		const userIdParam = getEqParam(sqlText, query.params, '"project_members"."user_id"')
		const projectIdParam = getEqParam(sqlText, query.params, '"project_members"."project_id"')

		if (table === projectMembers) {
			if (typeof userIdParam !== 'string' || typeof projectIdParam !== 'string') return []
			if (!hasActiveMember(projectIdParam, userIdParam, true)) return []
			const project = findActiveProject(projectIdParam, true)
			return storeMembers
				.filter(
					(member) =>
						member.projectId === projectIdParam && member.userId === userIdParam && member.deletedAt === null,
				)
				.map((member) => ({ ...member, archivedAt: project?.archivedAt ?? null }))
		}

		if (table === notes) {
			const noteIdParam = getEqParam(sqlText, query.params, '"notes"."id"')
			const noteIdList = getInParams(sqlText, query.params, '"notes"."id"')
			const noteProjectParam = getEqParam(sqlText, query.params, '"notes"."project_id"')
			const linkTaskParam = getEqParam(sqlText, query.params, '"task_note_links"."task_id"')
			const linkProjectParam = getEqParam(sqlText, query.params, '"task_note_links"."project_id"')
			const hideArchived = hasIsNull(sqlText, '"projects"."archived_at"')
			const matched = storeNotes.filter((note) => {
				if (hasIsNull(sqlText, '"notes"."deleted_at"') && note.deletedAt !== null) return false
				if (noteIdParam !== undefined && note.id !== noteIdParam) return false
				if (noteIdList !== undefined && !noteIdList.includes(note.id)) return false
				if (noteProjectParam !== undefined && note.projectId !== noteProjectParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(note.projectId, userIdParam, !hideArchived))
					return false
				if (joinedTables.includes(taskNoteLinks)) {
					const linked = storeLinks.some(
						(link) =>
							link.noteId === note.id &&
							link.deletedAt === null &&
							(linkProjectParam === undefined || link.projectId === linkProjectParam) &&
							(linkTaskParam === undefined || link.taskId === linkTaskParam),
					)
					if (!linked) return false
				}
				return matchesNoteCursor(note, sqlText, query.params)
			})
			if (fields && 'bodyPreview' in fields) {
				return matched.map((note) => ({
					id: note.id,
					projectId: note.projectId,
					title: note.title,
					bodyPreview: note.bodyMarkdown.slice(0, 240),
					color: note.color,
					pinnedAt: note.pinnedAt,
					isContext: note.isContext,
					createdBy: note.createdBy,
					createdByLabel: note.createdByLabel,
					createdAt: note.createdAt,
					updatedAt: note.updatedAt,
					version: note.version,
				}))
			}
			return matched.map((note) => ({ ...note }))
		}

		if (table === tasks) {
			const taskIdParam = getEqParam(sqlText, query.params, '"tasks"."id"')
			const taskIdList = getInParams(sqlText, query.params, '"tasks"."id"')
			const taskProjectParam = getEqParam(sqlText, query.params, '"tasks"."project_id"')
			const linkNoteParam = getEqParam(sqlText, query.params, '"task_note_links"."note_id"')
			const linkProjectParam = getEqParam(sqlText, query.params, '"task_note_links"."project_id"')
			const matched = storeTasks.filter((task) => {
				if (hasIsNull(sqlText, '"tasks"."deleted_at"') && task.deletedAt !== null) return false
				if (taskIdParam !== undefined && task.id !== taskIdParam) return false
				if (taskIdList !== undefined && !taskIdList.includes(task.id)) return false
				if (taskProjectParam !== undefined && task.projectId !== taskProjectParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(task.projectId, userIdParam, true))
					return false
				if (joinedTables.includes(taskNoteLinks)) {
					const linked = storeLinks.some(
						(link) =>
							link.taskId === task.id &&
							link.deletedAt === null &&
							(linkProjectParam === undefined || link.projectId === linkProjectParam) &&
							(linkNoteParam === undefined || link.noteId === linkNoteParam),
					)
					if (!linked) return false
				}
				return matchesTaskCursor(task, sqlText, query.params)
			})
			return matched.map((task) => ({ ...task }))
		}

		if (table === taskNoteLinks) {
			const linkIdParam = getEqParam(sqlText, query.params, '"task_note_links"."id"')
			const linkProjectParam = getEqParam(sqlText, query.params, '"task_note_links"."project_id"')
			const linkTaskParam = getEqParam(sqlText, query.params, '"task_note_links"."task_id"')
			const linkNoteParam = getEqParam(sqlText, query.params, '"task_note_links"."note_id"')
			const matched = storeLinks.filter((link) => {
				if (hasIsNull(sqlText, '"task_note_links"."deleted_at"') && link.deletedAt !== null) return false
				if (linkIdParam !== undefined && link.id !== linkIdParam) return false
				if (linkProjectParam !== undefined && link.projectId !== linkProjectParam) return false
				if (linkTaskParam !== undefined && link.taskId !== linkTaskParam) return false
				if (linkNoteParam !== undefined && link.noteId !== linkNoteParam) return false
				if (typeof userIdParam === 'string' && !hasActiveMember(link.projectId, userIdParam, true))
					return false
				return true
			})
			return matched.map((link) => ({ ...link }))
		}

		return []
	}

	const queryBuilder = {
		select: (fields?: Record<string, unknown>) => ({
			from: (table: unknown) => {
				const joinedTables: unknown[] = []
				const chain = {
					innerJoin: (joinedTable: unknown) => {
						joinedTables.push(joinedTable)
						return chain
					},
					where: (condition: SQL) =>
						makeSelectResult(selectRows(table, fields, pgDialect.sqlToQuery(condition), joinedTables)),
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
								color: (item.color as CardColor | null | undefined) ?? null,
								pinnedAt: (item.pinnedAt as Date | null | undefined) ?? null,
								isContext: (item.isContext as boolean | undefined) ?? false,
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
								throw { cause: { code: '23505', message: 'duplicate key value violates unique constraint' } }
							}
							const targetTask = storeTasks.find((task) => task.id === taskId && task.deletedAt === null)
							const targetNote = storeNotes.find((note) => note.id === noteId && note.deletedAt === null)
							if (!targetTask || !targetNote) {
								throw {
									cause: {
										code: 'P0001',
										message: 'task_note_links references missing or deleted task or note',
									},
								}
							}
							if (targetTask.projectId !== projectId || targetNote.projectId !== projectId) {
								throw {
									cause: {
										code: 'P0001',
										message: 'task and note must belong to the same project as the link',
									},
								}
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
							const projectIdParam = getEqParam(sqlText, query.params, '"task_note_links"."project_id"')
							const noteIdParam = getEqParam(sqlText, query.params, '"task_note_links"."note_id"')
							const taskIdList = getInParams(sqlText, query.params, '"task_note_links"."task_id"')
							const versionParam = getEqParam(sqlText, query.params, '"task_note_links"."version"')
							const updated: FakeTaskNoteLinkRow[] = []
							for (const link of storeLinks) {
								if (hasIsNull(sqlText, '"task_note_links"."deleted_at"') && link.deletedAt !== null) continue
								if (idParam !== undefined && link.id !== idParam) continue
								if (projectIdParam !== undefined && link.projectId !== projectIdParam) continue
								if (noteIdParam !== undefined && link.noteId !== noteIdParam) continue
								if (taskIdList !== undefined && !taskIdList.includes(link.taskId)) continue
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
							const projectIdParam = getEqParam(sqlText, query.params, '"notes"."project_id"')
							const versionParam = getEqParam(sqlText, query.params, '"notes"."version"')
							const updated: FakeNoteRow[] = []
							for (const note of storeNotes) {
								if (hasIsNull(sqlText, '"notes"."deleted_at"') && note.deletedAt !== null) continue
								if (idParam !== undefined && note.id !== idParam) continue
								if (projectIdParam !== undefined && note.projectId !== projectIdParam) continue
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
								if ('color' in values) note.color = (values.color as CardColor | null) ?? null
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
		transaction: async <Result>(callback: (transaction: Db) => Promise<Result>): Promise<Result> => {
			const projectsSnapshot = storeProjects.map((project) => ({
				...project,
				archivedAt: cloneDate(project.archivedAt),
				createdAt: new Date(project.createdAt.getTime()),
				updatedAt: new Date(project.updatedAt.getTime()),
				deletedAt: cloneDate(project.deletedAt),
			}))
			const tasksSnapshot = storeTasks.map((task) => ({
				...task,
				createdAt: new Date(task.createdAt.getTime()),
				updatedAt: new Date(task.updatedAt.getTime()),
				deletedAt: cloneDate(task.deletedAt),
			}))
			const notesSnapshot = storeNotes.map((note) => ({
				...note,
				pinnedAt: cloneDate(note.pinnedAt),
				isContext: note.isContext,
				createdAt: new Date(note.createdAt.getTime()),
				updatedAt: new Date(note.updatedAt.getTime()),
				deletedAt: cloneDate(note.deletedAt),
			}))
			const linksSnapshot = storeLinks.map((link) => ({
				...link,
				createdAt: new Date(link.createdAt.getTime()),
				updatedAt: new Date(link.updatedAt.getTime()),
				deletedAt: cloneDate(link.deletedAt),
			}))
			try {
				return await callback(queryBuilder as unknown as Db)
			} catch (error) {
				storeProjects = projectsSnapshot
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
		get projects() {
			return storeProjects
		},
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
