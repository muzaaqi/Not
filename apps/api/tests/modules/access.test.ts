import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import {
	assertProjectMember,
	ProjectArchivedError,
	type ProjectMemberRow,
	ProjectNotFoundError,
} from '../../src/modules/projects/access'

function createFakeAccessDb(rows: ProjectMemberRow[]) {
	return {
		select: () => ({
			from: () => ({
				innerJoin: () => ({
					where: () => ({
						limit: () => Object.assign(Promise.resolve(rows), { for: async () => rows }),
					}),
				}),
			}),
		}),
	} as unknown as Db
}

describe('assertProjectMember', () => {
	it('returns the membership row when the user belongs to an active project', async () => {
		const expected: ProjectMemberRow = {
			projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
			userId: 'user-1',
			role: 'owner',
			archivedAt: null,
		}
		const membership = await assertProjectMember(createFakeAccessDb([expected]), 'user-1', expected.projectId)
		expect(membership).toEqual(expected)
	})

	it('throws ProjectNotFoundError (404) when the user is not a member or project is deleted', async () => {
		try {
			await assertProjectMember(createFakeAccessDb([]), 'user-2', '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001')
			throw new Error('Expected ProjectNotFoundError')
		} catch (error) {
			expect(error).toBeInstanceOf(ProjectNotFoundError)
			expect((error as ProjectNotFoundError).status).toBe(404)
		}
	})

	it('enforces requireUnarchived with 409 for members and 404 for foreign archived projects', async () => {
		const archivedRow: ProjectMemberRow = {
			projectId: '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
			userId: 'user-1',
			role: 'owner',
			archivedAt: new Date('2026-12-20T00:00:00.000Z'),
		}
		const activeRow: ProjectMemberRow = { ...archivedRow, archivedAt: null }

		expect(
			await assertProjectMember(createFakeAccessDb([activeRow]), 'user-1', activeRow.projectId, {
				requireUnarchived: true,
			}),
		).toEqual(activeRow)

		await expect(
			assertProjectMember(createFakeAccessDb([archivedRow]), 'user-1', archivedRow.projectId, {
				requireUnarchived: true,
			}),
		).rejects.toBeInstanceOf(ProjectArchivedError)

		await expect(
			assertProjectMember(createFakeAccessDb([]), 'user-2', archivedRow.projectId, {
				requireUnarchived: true,
			}),
		).rejects.toBeInstanceOf(ProjectNotFoundError)
	})
})
