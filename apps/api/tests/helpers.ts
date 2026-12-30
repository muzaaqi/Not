import type { SQL } from 'drizzle-orm'
import { PgDialect } from 'drizzle-orm/pg-core'
import type { Db, DbProvider } from '../src/db/client'
import { projectMembers, projects, taskNoteLinks, tasks } from '../src/db/schema'
import type { ActorContext } from '../src/middleware/auth'
import type { CardColor } from '../src/utils/card-color'

const pgDialect = new PgDialect()

export const baseActor: ActorContext = {
	userId: 'user-1',
	kind: 'human',
	apiKeyId: null,
	label: null,
}

export type FakeProjectRow = {
	id: string
	name: string
	icon: string | null
	color: CardColor | null
	isInbox: boolean
	pinnedAt: Date | null
	archivedAt: Date | null
	createdBy: 'human' | 'agent'
	createdByUserId: string
	createdByApiKeyId: string | null
	createdByLabel: string | null
	createdAt: Date
	updatedAt: Date
	deletedAt: Date | null
	version: number
}

export const baseRow: FakeProjectRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
	name: 'Basis Data',
	icon: null,
	color: null,
	isInbox: false,
	pinnedAt: null,
	archivedAt: null,
	createdBy: 'human',
	createdByUserId: 'user-1',
	createdByApiKeyId: null,
	createdByLabel: null,
	createdAt: new Date('2026-12-20T10:00:00.000Z'),
	updatedAt: new Date('2026-12-21T11:30:00.000Z'),
	deletedAt: null,
	version: 3,
}

export type FakeMember = {
	projectId: string
	userId: string
	role: 'owner' | 'editor' | 'viewer'
	deletedAt?: Date | null
	updatedAt?: Date
	version?: number
}

function matchesMemberWhere(
	member: FakeMember,
	row: typeof baseRow,
	sqlText: string,
	params: unknown[],
): boolean {
	if (member.deletedAt !== null && member.deletedAt !== undefined) return false
	if (member.projectId !== row.id) return false
	if (sqlText.includes('"archived_at" is null') && row.archivedAt !== null) return false
	if (params.length === 0) return true
	if (!params.includes(member.userId)) return false
	if (sqlText.includes('"project_members"."project_id" = ') && !params.includes(row.id)) return false
	return true
}

function compareProjectRows(left: typeof baseRow, right: typeof baseRow): number {
	if (left.isInbox !== right.isInbox) return left.isInbox ? -1 : 1
	const leftPin = left.pinnedAt ? left.pinnedAt.getTime() : -1
	const rightPin = right.pinnedAt ? right.pinnedAt.getTime() : -1
	if (leftPin !== rightPin) return rightPin - leftPin
	const updatedDiff = right.updatedAt.getTime() - left.updatedAt.getTime()
	if (updatedDiff !== 0) return updatedDiff
	return right.id.localeCompare(left.id)
}

function matchesProjectCursor(row: typeof baseRow, sqlText: string, params: unknown[]): boolean {
	const idMatch = sqlText.match(/"projects"\."id"\s*<\s*\$(\d+)/)
	if (!idMatch) return true
	const cursorId = String(params[Number(idMatch[1]) - 1])
	const updatedMatch = sqlText.match(/"projects"\."updated_at"\s*<\s*\$(\d+)/)
	const updatedAtMs = updatedMatch ? Date.parse(String(params[Number(updatedMatch[1]) - 1])) : 0
	const pinnedMatch = sqlText.match(/"projects"\."pinned_at"\s*<\s*\$(\d+)/)
	const pinnedAtMs = pinnedMatch ? Date.parse(String(params[Number(pinnedMatch[1]) - 1])) : null
	const inboxMatches = [...sqlText.matchAll(/"projects"\."is_inbox"\s*=\s*\$(\d+)/g)]
	const cursorIsInbox = inboxMatches.some((match) => params[Number(match[1]) - 1] === true)

	if (cursorIsInbox && !row.isInbox) return true
	if (!cursorIsInbox && row.isInbox) return false

	if (pinnedAtMs !== null) {
		if (row.pinnedAt === null) return true
		const rowPinMs = row.pinnedAt.getTime()
		if (rowPinMs < pinnedAtMs) return true
		if (rowPinMs > pinnedAtMs) return false
	} else if (row.pinnedAt !== null) {
		return false
	}

	const rowUpdatedMs = row.updatedAt.getTime()
	if (rowUpdatedMs < updatedAtMs) return true
	if (rowUpdatedMs > updatedAtMs) return false
	return row.id.localeCompare(cursorId) < 0
}

export function fakeProvider(
	rows: Array<typeof baseRow> = [baseRow],
	members: Array<FakeMember> = [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }],
) {
	const storeRows = rows.map((row) => ({ ...row }))
	const storeMembers = members.map((member) => ({
		...member,
		deletedAt: member.deletedAt ?? null,
		version: member.version ?? 1,
	}))
	const counters = { acquired: 0, released: 0 }
	const insertedProjects: Array<Record<string, unknown>> = []
	const insertedMembers: Array<Record<string, unknown>> = []

	const withLock = <Item>(items: Item[]) =>
		Object.assign(Promise.resolve(items), {
			limit: (count?: number) => {
				const sliced = count === undefined ? items : items.slice(0, count)
				return Object.assign(Promise.resolve(sliced), {
					for: async () => sliced,
				})
			},
			for: () =>
				Object.assign(Promise.resolve(items), {
					limit: async (count?: number) => (count === undefined ? items : items.slice(0, count)),
				}),
		})

	const queryBuilder = {
		select: () => ({
			from: () => ({
				innerJoin: () => ({
					where: (condition: SQL) => {
						const query = pgDialect.sqlToQuery(condition)
						const sqlText = query.sql.toLowerCase()
						const result = storeRows.filter(
							(row) =>
								row.deletedAt === null &&
								storeMembers.some((member) => matchesMemberWhere(member, row, sqlText, query.params)) &&
								matchesProjectCursor(row, sqlText, query.params),
						)
						const sorted = [...result].sort(compareProjectRows)
						return Object.assign(withLock(result), {
							orderBy: () => withLock(sorted),
						})
					},
				}),
				where: () => ({
					limit: async () => storeRows,
				}),
			}),
		}),
		insert: () => ({
			values: (value: Record<string, unknown>) => {
				if ('projectId' in value) {
					insertedMembers.push(value)
					return { returning: async () => [value] }
				}
				insertedProjects.push(value)
				const created = {
					...baseRow,
					name: String(value.name),
					icon: (value.icon as string | null | undefined) ?? null,
					color: (value.color as CardColor | null | undefined) ?? null,
					createdBy: (value.createdBy as 'human' | 'agent' | undefined) ?? 'human',
					createdByUserId: String(value.createdByUserId ?? 'user-1'),
					createdByApiKeyId: (value.createdByApiKeyId as string | null | undefined) ?? null,
					createdByLabel: (value.createdByLabel as string | null | undefined) ?? null,
					version: 1,
				}
				return { returning: async () => [created] }
			},
		}),
		update: (table: unknown) => ({
			set: (values: Record<string, unknown>) => ({
				where: (condition: SQL) => {
					const query = pgDialect.sqlToQuery(condition)
					const sqlText = query.sql.toLowerCase()
					const execute = () => {
						if (table === projectMembers) {
							const updated: typeof storeMembers = []
							for (const member of storeMembers) {
								if (member.deletedAt !== null) continue
								if (!query.params.includes(member.projectId)) continue
								if (values.deletedAt instanceof Date) member.deletedAt = values.deletedAt
								if (values.updatedAt instanceof Date) member.updatedAt = values.updatedAt
								member.version += 1
								updated.push(member)
							}
							return updated
						}
						if (table === projects) {
							const updated: Array<typeof baseRow> = []
							for (const row of storeRows) {
								if (sqlText.includes('"deleted_at" is null') && row.deletedAt !== null) continue
								if (!query.params.includes(row.id)) continue
								if (sqlText.includes('"is_inbox" = ') && row.isInbox !== false) continue
								if (sqlText.includes('"version" = ')) {
									const versionParam = query.params.find((param) => typeof param === 'number')
									if (row.version !== versionParam) continue
								}
								if ('name' in values && typeof values.name === 'string') row.name = values.name
								if ('icon' in values) row.icon = (values.icon as string | null) ?? null
								if ('color' in values) row.color = (values.color as CardColor | null) ?? null
								if ('pinnedAt' in values) row.pinnedAt = (values.pinnedAt as Date | null) ?? null
								if ('archivedAt' in values) row.archivedAt = (values.archivedAt as Date | null) ?? null
								if ('deletedAt' in values) row.deletedAt = (values.deletedAt as Date | null) ?? null
								if (values.updatedAt instanceof Date) row.updatedAt = values.updatedAt
								row.version += 1
								updated.push({ ...row })
							}
							return updated
						}
						return []
					}
					let executed = false
					let cachedResult: unknown[] = []
					const runOnce = () => {
						if (!executed) {
							executed = true
							cachedResult = execute()
						}
						return cachedResult
					}
					return Object.assign(Promise.resolve().then(runOnce), {
						returning: async () => runOnce(),
					})
				},
			}),
		}),
	}

	const db = {
		...queryBuilder,
		transaction: async (callback: (transaction: unknown) => Promise<unknown>) => callback(queryBuilder),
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
		rows: storeRows,
		members: storeMembers,
		insertedProjects,
		insertedMembers,
	}
}

export type FakeTaskRow = {
	id: string
	projectId: string
	parentId: string | null
	title: string
	status: 'todo' | 'doing' | 'done'
	description: string
	color: CardColor | null
	position: number
	createdBy: 'human' | 'agent'
	createdByUserId: string
	createdByApiKeyId: string | null
	createdByLabel: string | null
	createdAt: Date
	updatedAt: Date
	deletedAt: Date | null
	version: number
}

export type FakeTaskNoteLinkRow = {
	id: string
	projectId: string
	taskId: string
	noteId: string
	createdBy: 'human' | 'agent'
	createdByUserId: string
	createdByApiKeyId: string | null
	createdByLabel: string | null
	createdAt: Date
	updatedAt: Date
	deletedAt: Date | null
	version: number
}

export const baseTaskRow: FakeTaskRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0101',
	projectId: baseRow.id,
	parentId: null,
	title: 'Read chapter 3',
	status: 'todo',
	description: 'Focus on normalization',
	color: null,
	position: 1024,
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
	const index = Number(match[1]) - 1
	return params[index]
}

function getInParams(sqlText: string, params: unknown[], columnSql: string): unknown[] | undefined {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	const match = sqlText.match(new RegExp(`${escaped}\\s+in\\s*\\(([^)]+)\\)`))
	if (!match) return undefined
	const placeholders = match[1]?.match(/\$(\d+)/g) ?? []
	return placeholders.map((placeholder) => params[Number(placeholder.slice(1)) - 1])
}

function hasIsNull(sqlText: string, columnSql: string): boolean {
	const escaped = columnSql.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
	return new RegExp(`${escaped}\\s+is\\s+null`).test(sqlText)
}

function matchTaskRow(row: FakeTaskRow, sqlText: string, params: unknown[]): boolean {
	if (hasIsNull(sqlText, '"tasks"."deleted_at"') && row.deletedAt !== null) return false
	if (hasIsNull(sqlText, '"tasks"."parent_id"') && row.parentId !== null) return false
	const idParam = getEqParam(sqlText, params, '"tasks"."id"')
	if (idParam !== undefined && row.id !== idParam) return false
	const idIn = getInParams(sqlText, params, '"tasks"."id"')
	if (idIn !== undefined && !idIn.includes(row.id)) return false
	const projectIdParam = getEqParam(sqlText, params, '"tasks"."project_id"')
	if (projectIdParam !== undefined && row.projectId !== projectIdParam) return false
	const parentIdParam = getEqParam(sqlText, params, '"tasks"."parent_id"')
	if (parentIdParam !== undefined && row.parentId !== parentIdParam) return false
	const statusParam = getEqParam(sqlText, params, '"tasks"."status"')
	if (statusParam !== undefined && row.status !== statusParam) return false
	const versionParam = getEqParam(sqlText, params, '"tasks"."version"')
	if (versionParam !== undefined && row.version !== versionParam) return false
	return true
}

function hasActiveMember(
	members: Array<Required<FakeMember>>,
	projectRows: FakeProjectRow[],
	projectId: string,
	userId: string,
	includeArchived = true,
): boolean {
	const project = projectRows.find(
		(row) => row.id === projectId && row.deletedAt === null && (includeArchived || row.archivedAt === null),
	)
	if (!project) return false
	return members.some(
		(member) => member.projectId === projectId && member.userId === userId && member.deletedAt === null,
	)
}

function matchesTaskCursor(row: FakeTaskRow, sqlText: string, params: unknown[]): boolean {
	const posMatch = sqlText.match(/"tasks"\."position"\s*>\s*\$(\d+)/)
	if (posMatch) {
		const cursorPosition = Number(params[Number(posMatch[1]) - 1])
		const createdMatch = sqlText.match(/"tasks"\."created_at"\s*>\s*\$(\d+)/)
		const cursorCreatedMs = createdMatch ? Date.parse(String(params[Number(createdMatch[1]) - 1])) : 0
		const idMatch = sqlText.match(/"tasks"\."id"\s*>\s*\$(\d+)/)
		const cursorId = idMatch ? String(params[Number(idMatch[1]) - 1]) : ''
		if (row.position > cursorPosition) return true
		if (row.position < cursorPosition) return false
		const rowCreatedMs = row.createdAt.getTime()
		if (rowCreatedMs > cursorCreatedMs) return true
		if (rowCreatedMs < cursorCreatedMs) return false
		return row.id.localeCompare(cursorId) > 0
	}
	const updatedMatch = sqlText.match(/"tasks"\."updated_at"\s*<\s*\$(\d+)/)
	if (updatedMatch) {
		const cursorUpdatedMs = Date.parse(String(params[Number(updatedMatch[1]) - 1]))
		const idMatch = sqlText.match(/"tasks"\."id"\s*<\s*\$(\d+)/)
		const cursorId = idMatch ? String(params[Number(idMatch[1]) - 1]) : ''
		const rowUpdatedMs = row.updatedAt.getTime()
		if (rowUpdatedMs < cursorUpdatedMs) return true
		if (rowUpdatedMs > cursorUpdatedMs) return false
		return row.id.localeCompare(cursorId) < 0
	}
	return true
}

function compareTaskByOrderClauses(
	left: Record<string, unknown>,
	right: Record<string, unknown>,
	orderSqls: string[],
): number {
	for (const orderSql of orderSqls) {
		const normalized = orderSql.toLowerCase()
		if (normalized.includes('"position"') && normalized.includes('asc')) {
			const diff = (Number(left.position) || 0) - (Number(right.position) || 0)
			if (diff !== 0) return diff
			continue
		}
		if (normalized.includes('"created_at"') && normalized.includes('asc')) {
			const leftMs = left.createdAt instanceof Date ? left.createdAt.getTime() : 0
			const rightMs = right.createdAt instanceof Date ? right.createdAt.getTime() : 0
			if (leftMs !== rightMs) return leftMs - rightMs
			continue
		}
		if (normalized.includes('"updated_at"') && normalized.includes('desc')) {
			const leftMs = left.updatedAt instanceof Date ? left.updatedAt.getTime() : 0
			const rightMs = right.updatedAt instanceof Date ? right.updatedAt.getTime() : 0
			if (leftMs !== rightMs) return rightMs - leftMs
			continue
		}
		if (normalized.includes('"id"')) {
			const leftId = String(left.id ?? '')
			const rightId = String(right.id ?? '')
			const cmp = normalized.includes('desc') ? rightId.localeCompare(leftId) : leftId.localeCompare(rightId)
			if (cmp !== 0) return cmp
		}
	}
	return 0
}

function cloneDate(value: Date | null): Date | null {
	return value ? new Date(value.getTime()) : null
}

export function createTasksFakeProvider(options: {
	projects?: FakeProjectRow[]
	members?: FakeMember[]
	tasks?: FakeTaskRow[]
	links?: FakeTaskNoteLinkRow[]
}) {
	let storeProjects = (options.projects ?? [baseRow]).map((row) => ({ ...row }))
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
	let storeLinks = (options.links ?? []).map((row) => ({ ...row }))
	let idCounter = 1
	const counters = { acquired: 0, released: 0 }

	const selectRows = (
		table: unknown,
		fields: Record<string, unknown> | undefined,
		query: { sql: string; params: unknown[] },
		joined: boolean,
	) => {
		const sqlText = query.sql.toLowerCase()
		if (table === projectMembers || (table === projects && joined)) {
			const userIdParam = getEqParam(sqlText, query.params, '"project_members"."user_id"')
			const projectIdParam = getEqParam(sqlText, query.params, '"project_members"."project_id"')
			if (typeof userIdParam !== 'string' || typeof projectIdParam !== 'string') return []
			if (!hasActiveMember(storeMembers, storeProjects, projectIdParam, userIdParam, true)) return []
			const project = storeProjects.find((row) => row.id === projectIdParam && row.deletedAt === null)
			return storeMembers
				.filter(
					(member) =>
						member.projectId === projectIdParam && member.userId === userIdParam && member.deletedAt === null,
				)
				.map((member) => ({ ...member, archivedAt: project?.archivedAt ?? null }))
		}
		if (table === tasks) {
			const hideArchived = sqlText.includes('"projects"."archived_at" is null')
			let matched = storeTasks.filter(
				(row) => matchTaskRow(row, sqlText, query.params) && matchesTaskCursor(row, sqlText, query.params),
			)
			if (joined) {
				const userIdParam = getEqParam(sqlText, query.params, '"project_members"."user_id"')
				if (typeof userIdParam === 'string') {
					matched = matched.filter((row) =>
						hasActiveMember(storeMembers, storeProjects, row.projectId, userIdParam, !hideArchived),
					)
				}
			}
			if (fields && 'maxPosition' in fields) {
				const maxPosition = matched.reduce((max, row) => Math.max(row.position, max), 0)
				return [{ maxPosition: matched.length > 0 ? maxPosition : null }]
			}
			if (fields && 'projectName' in fields) {
				return matched.map((row) => {
					const project = storeProjects.find((item) => item.id === row.projectId)
					return { ...row, projectName: project?.name ?? '', projectIcon: project?.icon ?? null }
				})
			}
			return matched.map((row) => ({ ...row }))
		}
		return []
	}

	const makeSelectResult = (rows: Array<Record<string, unknown>>) => {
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
			orderBy: (...orderExpressions: SQL[]) => {
				const orderSqls = orderExpressions.map((expression) => pgDialect.sqlToQuery(expression).sql)
				const sorted = [...rows].sort((left, right) => compareTaskByOrderClauses(left, right, orderSqls))
				return Object.assign(Promise.resolve(sorted), {
					limit: makeLimit(sorted),
					for: () => withLock(sorted),
				})
			},
		})
	}

	const queryBuilder = {
		select: (fields?: Record<string, unknown>) => ({
			from: (table: unknown) => {
				let joined = false
				const chain = {
					innerJoin: () => {
						joined = true
						return chain
					},
					where: (condition: SQL) =>
						makeSelectResult(selectRows(table, fields, pgDialect.sqlToQuery(condition), joined)),
				}
				return chain
			},
		}),
		insert: (table: unknown) => ({
			values: (value: Record<string, unknown> | Array<Record<string, unknown>>) => {
				const items = Array.isArray(value) ? value : [value]
				const execute = () => {
					if (table !== tasks) return items
					const inserted: FakeTaskRow[] = []
					for (const item of items) {
						const now = new Date()
						const suffix = String(idCounter).padStart(4, '0')
						idCounter += 1
						const created: FakeTaskRow = {
							id: (item.id as string | undefined) ?? `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f10${suffix}`,
							projectId: String(item.projectId),
							parentId: (item.parentId as string | null | undefined) ?? null,
							title: String(item.title),
							status: (item.status as FakeTaskRow['status'] | undefined) ?? 'todo',
							description: (item.description as string | undefined) ?? '',
							color: (item.color as CardColor | null | undefined) ?? null,
							position: typeof item.position === 'number' ? item.position : 1024,
							createdBy: (item.createdBy as 'human' | 'agent' | undefined) ?? 'human',
							createdByUserId: String(item.createdByUserId ?? 'user-1'),
							createdByApiKeyId: (item.createdByApiKeyId as string | null | undefined) ?? null,
							createdByLabel: (item.createdByLabel as string | null | undefined) ?? null,
							createdAt: now,
							updatedAt: now,
							deletedAt: null,
							version: 1,
						}
						storeTasks.push(created)
						inserted.push({ ...created })
					}
					return inserted
				}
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
			},
		}),
		update: (table: unknown) => ({
			set: (values: Record<string, unknown>) => ({
				where: (condition: SQL) => {
					const query = pgDialect.sqlToQuery(condition)
					const sqlText = query.sql.toLowerCase()
					const execute = () => {
						if (table === taskNoteLinks) {
							const taskIdParam = getEqParam(sqlText, query.params, '"task_note_links"."task_id"')
							const taskIdIn = getInParams(sqlText, query.params, '"task_note_links"."task_id"')
							const updated: FakeTaskNoteLinkRow[] = []
							for (const link of storeLinks) {
								if (hasIsNull(sqlText, '"task_note_links"."deleted_at"') && link.deletedAt !== null) continue
								if (taskIdParam !== undefined && link.taskId !== taskIdParam) continue
								if (taskIdIn !== undefined && !taskIdIn.includes(link.taskId)) continue
								if ('deletedAt' in values) link.deletedAt = values.deletedAt as Date | null
								if (values.updatedAt instanceof Date) link.updatedAt = values.updatedAt
								link.version += 1
								updated.push({ ...link })
							}
							return updated
						}
						if (table === tasks) {
							const updated: FakeTaskRow[] = []
							const movedParents = new Map<string, string>()
							for (const row of storeTasks) {
								if (!matchTaskRow(row, sqlText, query.params)) continue
								if ('projectId' in values && typeof values.projectId === 'string') {
									const hasActiveLink = storeLinks.some(
										(link) => link.taskId === row.id && link.deletedAt === null,
									)
									if (hasActiveLink && values.projectId !== row.projectId) {
										throw new Error('cannot move task while active task_note_links exist')
									}
									row.projectId = values.projectId
									movedParents.set(row.id, values.projectId)
								}
								if ('title' in values && typeof values.title === 'string') row.title = values.title
								if ('description' in values && typeof values.description === 'string')
									row.description = values.description
								if ('color' in values) row.color = (values.color as CardColor | null) ?? null
								if ('status' in values && typeof values.status === 'string')
									row.status = values.status as FakeTaskRow['status']
								if ('position' in values && typeof values.position === 'number')
									row.position = values.position
								if ('deletedAt' in values) row.deletedAt = values.deletedAt as Date | null
								if (values.updatedAt instanceof Date) row.updatedAt = values.updatedAt
								row.version += 1
								updated.push({ ...row })
							}
							for (const row of storeTasks) {
								if (row.parentId && movedParents.has(row.parentId)) {
									const hasActiveChildLink = storeLinks.some(
										(link) => link.taskId === row.id && link.deletedAt === null,
									)
									const nextProjectId = movedParents.get(row.parentId) as string
									if (hasActiveChildLink && row.projectId !== nextProjectId) {
										throw new Error('cannot move task while active task_note_links exist')
									}
									row.projectId = nextProjectId
								}
							}
							return updated
						}
						return []
					}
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
				},
			}),
		}),
	}

	const db = {
		...queryBuilder,
		transaction: async <Result>(callback: (transaction: unknown) => Promise<Result>): Promise<Result> => {
			const projectsSnapshot = storeProjects.map((project) => ({
				...project,
				archivedAt: cloneDate(project.archivedAt),
				createdAt: new Date(project.createdAt.getTime()),
				updatedAt: new Date(project.updatedAt.getTime()),
				deletedAt: cloneDate(project.deletedAt),
			}))
			const tasksSnapshot = storeTasks.map((row) => ({
				...row,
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
				storeProjects = projectsSnapshot
				storeTasks = tasksSnapshot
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
		get links() {
			return storeLinks
		},
	}
}
