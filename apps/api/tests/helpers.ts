import type { SQL } from 'drizzle-orm'
import { PgDialect } from 'drizzle-orm/pg-core'
import type { Db, DbProvider } from '../src/db/client'
import { projectMembers, projects } from '../src/db/schema'
import type { ActorContext } from '../src/middleware/auth'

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
	return right.updatedAt.getTime() - left.updatedAt.getTime()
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
								storeMembers.some((member) => matchesMemberWhere(member, row, sqlText, query.params)),
						)
						const sorted = [...result].sort(compareProjectRows)
						return Object.assign(Promise.resolve(result), {
							limit: async (count?: number) => (count === undefined ? result : result.slice(0, count)),
							orderBy: () =>
								Object.assign(Promise.resolve(sorted), {
									limit: async (count?: number) => (count === undefined ? sorted : sorted.slice(0, count)),
								}),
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
