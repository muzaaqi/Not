import { expect } from 'bun:test'
import type { Db } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { SECURITY_HEADERS } from '../../src/utils/security-headers'
import { baseRow } from '../helpers'

export const readAllAgent: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-1',
	label: 'claude',
	permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
}

export async function parseMcpBody(response: Response): Promise<Record<string, unknown>> {
	const text = await response.text()
	const contentType = response.headers.get('content-type') ?? ''
	const jsonText = contentType.includes('text/event-stream')
		? (text
				.split('\n')
				.find((line) => line.startsWith('data: '))
				?.slice(6) ?? '{}')
		: text
	return JSON.parse(jsonText) as Record<string, unknown>
}

export function expectSecurityHeaders(response: Response): void {
	for (const [headerName, headerValue] of Object.entries(SECURITY_HEADERS)) {
		expect(response.headers.get(headerName)).toBe(headerValue)
	}
}

export function makeProjectStateFakeDb(): {
	db: Db
	markReleased: () => void
	queryAfterRelease: () => boolean
} {
	const memberRow = { projectId: baseRow.id, userId: 'user-1', role: 'owner', archivedAt: null }
	let released = false
	let usedAfterRelease = false
	const ensureOpen = async () => {
		await new Promise((resolve) => setTimeout(resolve, 10))
		if (released) {
			usedAfterRelease = true
			throw new Error('DB handle released before query completed')
		}
	}
	const db = {
		select: (fields: Record<string, unknown>) => ({
			from: () => ({
				innerJoin: () => ({
					where: () => ({
						limit: async () => {
							await ensureOpen()
							return 'id' in fields ? [baseRow] : [memberRow]
						},
					}),
				}),
				where: () => {
					if ('status' in fields && 'total' in fields) {
						return {
							groupBy: async () => {
								await ensureOpen()
								return [
									{ status: 'todo', total: 2 },
									{ status: 'doing', total: 1 },
									{ status: 'done', total: 3 },
								]
							},
						}
					}
					if ('total' in fields) {
						return ensureOpen().then(() => [{ total: 1 }])
					}
					return {
						orderBy: () => ({
							limit: async () => {
								await ensureOpen()
								return []
							},
						}),
					}
				},
			}),
		}),
	} as unknown as Db
	return {
		db,
		markReleased: () => {
			released = true
		},
		queryAfterRelease: () => usedAfterRelease,
	}
}
