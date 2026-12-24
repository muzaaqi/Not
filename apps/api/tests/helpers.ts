import type { Db, DbProvider } from '../src/db/client'

export const baseRow = {
	id: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
	name: 'Basis Data',
	icon: null,
	isInbox: false,
	archivedAt: null,
	createdBy: 'human' as const,
	createdByUserId: null,
	createdAt: new Date('2026-12-20T10:00:00.000Z'),
	updatedAt: new Date('2026-12-21T11:30:00.000Z'),
	deletedAt: null,
	version: 3,
}

/**
 * Fake provider that mimics the two Drizzle call chains the projects service uses
 * and counts how often a handle is opened and released.
 */
export function fakeProvider(rows: Array<typeof baseRow> = [baseRow]) {
	const counters = { acquired: 0, released: 0 }
	const db = {
		select: () => ({ from: () => ({ where: async () => rows }) }),
		insert: () => ({
			values: (value: { name: string; icon?: string | null }) => ({
				returning: async () => [
					{
						...baseRow,
						name: value.name,
						icon: value.icon ?? null,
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
