import type { Db, DbProvider } from '../src/db/client'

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

export function fakeProvider(rows: Array<typeof baseRow> = [baseRow]) {
	const counters = { acquired: 0, released: 0 }
	const db = {
		select: () => ({ from: () => ({ where: async () => rows }) }),
		insert: () => ({
			values: (value: { name: string; icon?: string | null; createdByUserId?: string }) => ({
				returning: async () => [
					{
						...baseRow,
						name: value.name,
						icon: value.icon ?? null,
						createdByUserId: value.createdByUserId ?? 'user-1',
						version: 1,
					},
				],
			}),
		}),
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
	return { provider, counters }
}
