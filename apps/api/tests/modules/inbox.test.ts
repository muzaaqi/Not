import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import { ensureInboxProject } from '../../src/modules/projects/inbox'

type InsertCall = {
	values: Record<string, unknown>
}

function createFakeInboxDb(existingProjectId?: string) {
	const inserted: InsertCall[] = []
	let transactionCalls = 0

	const queryBuilder = {
		select: () => ({
			from: () => ({
				where: () => ({
					limit: async () => (existingProjectId ? [{ id: existingProjectId }] : []),
				}),
			}),
		}),
		insert: () => ({
			values: (values: Record<string, unknown>) => {
				inserted.push({ values })
				return {
					returning: async () => [{ id: 'inbox-project-id', ...values }],
				}
			},
		}),
	}

	const db = {
		...queryBuilder,
		transaction: async (callback: (transaction: unknown) => Promise<unknown>) => {
			transactionCalls += 1
			return callback(queryBuilder)
		},
	} as unknown as Db

	return { db, inserted, getTransactionCalls: () => transactionCalls }
}

describe('ensureInboxProject', () => {
	it('creates a General project and owner membership when none exists', async () => {
		const fake = createFakeInboxDb()
		await ensureInboxProject(fake.db, 'user-1')

		expect(fake.getTransactionCalls()).toBe(1)
		expect(fake.inserted).toHaveLength(2)
		expect(fake.inserted[0].values).toMatchObject({
			name: 'General',
			isInbox: true,
			createdBy: 'human',
			createdByUserId: 'user-1',
		})
		expect(fake.inserted[1].values).toMatchObject({
			projectId: 'inbox-project-id',
			userId: 'user-1',
			role: 'owner',
			createdBy: 'human',
			createdByUserId: 'user-1',
		})
	})

	it('does nothing when the user already has an active General project', async () => {
		const fake = createFakeInboxDb('existing-inbox-id')
		await ensureInboxProject(fake.db, 'user-1')

		expect(fake.inserted).toHaveLength(0)
	})

	it('ignores unique violation (23505) on concurrent creation outside the aborted transaction', async () => {
		let transactionRolledBack = false
		const queryBuilder = {
			select: () => ({
				from: () => ({
					where: () => ({
						limit: async () => [],
					}),
				}),
			}),
			insert: () => ({
				values: () => ({
					returning: async () => {
						throw { cause: { code: '23505' } }
					},
				}),
			}),
		}

		const db = {
			...queryBuilder,
			transaction: async (callback: (transaction: unknown) => Promise<unknown>) => {
				try {
					return await callback(queryBuilder)
				} catch (error) {
					transactionRolledBack = true
					throw error
				}
			},
		} as unknown as Db

		await expect(ensureInboxProject(db, 'user-1')).resolves.toBeUndefined()
		expect(transactionRolledBack).toBe(true)
	})
})
