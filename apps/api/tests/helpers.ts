import type { Db, DbProvider } from '../src/db/client'
import type { ActorContext } from '../src/middleware/auth'

export const baseActor: ActorContext = {
	userId: 'user-1',
	actor: 'human',
	apiKeyId: null,
	label: null,
}

export const baseRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
	name: 'Basis Data',
	icon: null,
	isInbox: false,
	pinnedAt: null,
	archivedAt: null,
	createdBy: 'human' as const,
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
}

export function fakeProvider(
	rows: Array<typeof baseRow> = [baseRow],
	members: Array<FakeMember> = [{ projectId: baseRow.id, userId: 'user-1', role: 'owner' }],
) {
	const counters = { acquired: 0, released: 0 }
	const insertedProjects: Array<Record<string, unknown>> = []
	const insertedMembers: Array<Record<string, unknown>> = []

	const queryBuilder = {
		select: () => ({
			from: () => ({
				innerJoin: () => ({
					where: () => {
						const result = rows.filter((row) =>
							members.some((member) => member.projectId === row.id),
						)
						return Object.assign(Promise.resolve(result), {
							limit: async () =>
								result.map((row) => ({
									projectId: row.id,
									userId: members[0]?.userId ?? 'user-1',
									role: members[0]?.role ?? 'owner',
								})),
						})
					},
				}),
				where: () => ({
					limit: async () => rows,
				}),
			}),
		}),
		insert: () => ({
			values: (value: Record<string, unknown>) => {
				if ('name' in value) {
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
				}
				insertedMembers.push(value)
				return { returning: async () => [value] }
			},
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

	return { provider, counters, insertedProjects, insertedMembers }
}
