import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { ActivityCursorSchema, type AgentActivityAction } from '../../src/modules/agent-activity/model'
import {
	AgentActivityService,
	sanitizeActivitySnapshot,
	toAgentActivity,
} from '../../src/modules/agent-activity/service'
import { NOTE_BODY_PREVIEW_LENGTH } from '../../src/modules/notes/model'
import { TasksService } from '../../src/modules/tasks/service'
import { ConflictError } from '../../src/utils/errors'
import { decodeCursor, encodeCursor } from '../../src/utils/pagination'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

const dummyDb = {} as unknown as Db
const dummyProvider: DbProvider = async () => ({
	db: dummyDb,
	release: async () => {},
})

const humanActor: ActorContext = {
	userId: 'user-1',
	kind: 'human',
	apiKeyId: null,
	label: null,
}

const activityId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const projectId = '11111111-1111-4111-8111-111111111111'
const entityId = '22222222-2222-4222-8222-222222222222'

function makeActivityEntry(
	overrides: Partial<{
		action: AgentActivityAction
		entityType: 'project' | 'task' | 'note' | 'link'
		beforeSnapshot: Record<string, unknown> | null
		afterSnapshot: Record<string, unknown> | null
		revertedAt: Date | null
	}> = {},
) {
	return {
		id: activityId,
		userId: 'user-1',
		apiKeyId: 'key-1',
		apiKeyLabel: 'claude-code',
		projectId,
		entityType: overrides.entityType ?? 'task',
		entityId,
		action: overrides.action ?? 'create_task',
		beforeSnapshot: overrides.beforeSnapshot ?? null,
		afterSnapshot: overrides.afterSnapshot ?? { title: 'Draft API', version: 1 },
		revertedAt: overrides.revertedAt ?? null,
		createdAt: new Date('2026-12-29T05:00:00.000Z'),
	}
}

function makeRevertDb(entry: ReturnType<typeof makeActivityEntry>) {
	return {
		transaction: async <Result>(work: (transaction: Db) => Promise<Result>) => {
			const fakeTransaction = {
				select: () => ({
					from: () => ({
						where: () => ({
							limit: () => ({
								for: async () => [entry],
							}),
						}),
					}),
				}),
				update: () => ({
					set: (values: { revertedAt?: Date }) => ({
						where: () => ({
							returning: async () => [
								{
									...entry,
									revertedAt: values.revertedAt ?? new Date('2026-12-29T06:00:00.000Z'),
								},
							],
						}),
					}),
				}),
			} as unknown as Db
			return work(fakeTransaction)
		},
	} as unknown as Db
}

describe('ActivityCursorSchema', () => {
	it('accepts valid ISO UTC timestamps and rejects malformed timestamps with 422 via decodeCursor', () => {
		const validCursor = encodeCursor({
			created_at: '2026-12-29T05:00:00.123456Z',
			id: activityId,
		})
		expect(decodeCursor(validCursor, ActivityCursorSchema)).toEqual({
			created_at: '2026-12-29T05:00:00.123456Z',
			id: activityId,
		})

		const invalidCursor = encodeCursor({
			created_at: 'not-a-timestamp',
			id: activityId,
		})
		expect(() => decodeCursor(invalidCursor, ActivityCursorSchema)).toThrow('Invalid cursor')
	})
})

describe('toAgentActivity and snapshot bounding', () => {
	it('maps an agent_activity_log row to snake_case wire format and truncates oversized body_markdown', () => {
		const now = new Date('2026-12-29T05:00:00.000Z')
		const longBody = 'a'.repeat(5000)
		const mapped = toAgentActivity({
			id: activityId,
			userId: 'user-1',
			apiKeyId: 'key-1',
			apiKeyLabel: 'claude-code',
			projectId,
			entityType: 'note',
			entityId,
			action: 'append_to_note',
			beforeSnapshot: { title: 'Note', body_markdown: longBody },
			afterSnapshot: { title: 'Note', appended_length: 100, version: 2 },
			revertedAt: null,
			createdAt: now,
		})
		expect(mapped.before_snapshot?.body_markdown).toBe(longBody.slice(0, NOTE_BODY_PREVIEW_LENGTH))
		expect(mapped.before_snapshot?.title).toBe('Note')
		expect(mapped.before_snapshot?.body_markdown_truncated).toBe(true)
		expect(mapped.after_snapshot).toEqual({ title: 'Note', appended_length: 100, version: 2 })
		expect(sanitizeActivitySnapshot(null)).toBeNull()
	})
})

describe('AgentActivityService.revert delegation', () => {
	it('rejects double revert with ConflictError', async () => {
		const database = makeRevertDb(makeActivityEntry({ revertedAt: new Date('2026-12-29T05:30:00.000Z') }))
		await expect(AgentActivityService.revert(database, 'user-1', activityId, humanActor)).rejects.toThrow(
			ConflictError,
		)
	})

	it('delegates all 5 actions to domain service helpers and propagates version conflicts', async () => {
		const calls: string[] = []
		const dependencies = {
			assertMember: async () => ({
				projectId,
				userId: 'user-1',
				role: 'owner' as const,
				archivedAt: null,
			}),
			softDeleteTask: async () => {
				calls.push('softDeleteTask')
			},
			softDeleteProject: async () => {
				calls.push('softDeleteProject')
			},
			restoreProject: async (
				_transaction: Db,
				_projectId: string,
				_snapshot: Record<string, unknown>,
				expectedAfterVersion: number | undefined,
			) => {
				calls.push(`restoreProject:${expectedAfterVersion}`)
			},
			restoreDeletedProject: async () => {
				calls.push('restoreDeletedProject')
			},
			restoreDeletedTask: async () => {
				calls.push('restoreDeletedTask')
			},
			restoreTask: async (
				_transaction: Db,
				_projectId: string,
				_taskId: string,
				_snapshot: Record<string, unknown>,
				expectedAfterVersion: number | undefined,
			) => {
				calls.push(`restoreTask:${expectedAfterVersion}`)
			},
			softDeleteNote: async () => {
				calls.push('softDeleteNote')
			},
			restoreNote: async (
				_transaction: Db,
				_projectId: string,
				_noteId: string,
				snapshot: {
					title?: string
					body_markdown: string
					color?: string | null
					pinned_at?: string | null
				},
				expectedAfterVersion: number | undefined,
			) => {
				calls.push(`restoreNote:${expectedAfterVersion}:${snapshot.color ?? ''}:${snapshot.pinned_at ?? ''}`)
			},
			softDeleteLink: async () => {
				calls.push('softDeleteLink')
			},
			restoreDeletedNote: async () => {
				calls.push('restoreDeletedNote')
			},
			restoreDeletedLink: async () => {
				calls.push('restoreDeletedLink')
			},
		}

		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'create_task', entityType: 'task' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(
				makeActivityEntry({
					action: 'update_task',
					entityType: 'task',
					beforeSnapshot: { title: 'Old', status: 'todo', position: 1024 },
					afterSnapshot: { title: 'New', version: 3 },
				}),
			),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'create_note', entityType: 'note' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(
				makeActivityEntry({
					action: 'append_to_note',
					entityType: 'note',
					beforeSnapshot: { title: 'Note', body_markdown: 'Original body' },
					afterSnapshot: { title: 'Note', version: 4 },
				}),
			),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'link_task_note', entityType: 'link' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)

		expect(calls).toEqual([
			'softDeleteTask',
			'restoreTask:3',
			'softDeleteNote',
			'restoreNote:4::',
			'softDeleteLink',
		])

		calls.length = 0
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'create_project', entityType: 'project' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(
				makeActivityEntry({
					action: 'update_project',
					entityType: 'project',
					beforeSnapshot: { name: 'Old' },
					afterSnapshot: { name: 'New', version: 2 },
				}),
			),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'delete_project', entityType: 'project' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'duplicate_task', entityType: 'task' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'delete_task', entityType: 'task' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		expect(calls).toEqual([
			'softDeleteProject',
			'restoreProject:2',
			'restoreDeletedProject',
			'softDeleteTask',
			'restoreDeletedTask',
		])

		await expect(
			AgentActivityService.revert(
				makeRevertDb(makeActivityEntry({ action: 'move_task', entityType: 'task' })),
				'user-1',
				activityId,
				humanActor,
				dependencies,
			),
		).rejects.toThrow('not supported')
		await expect(
			AgentActivityService.revert(
				makeRevertDb(makeActivityEntry({ action: 'reorder_tasks', entityType: 'task' })),
				'user-1',
				activityId,
				humanActor,
				dependencies,
			),
		).rejects.toThrow('not supported')

		calls.length = 0
		await AgentActivityService.revert(
			makeRevertDb(
				makeActivityEntry({
					action: 'update_note',
					entityType: 'note',
					beforeSnapshot: {
						title: 'Old note',
						body_markdown: 'Old body',
						color: 'sage',
						pinned_at: '2026-12-26T06:55:50.949Z',
					},
					afterSnapshot: { title: 'New note', version: 5 },
				}),
			),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(
				makeActivityEntry({
					action: 'restore_note_revision',
					entityType: 'note',
					beforeSnapshot: { title: 'Before restore', body_markdown: 'Before body' },
					afterSnapshot: { title: 'After restore', restored_revision_id: activityId, version: 6 },
				}),
			),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'delete_note', entityType: 'note' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		await AgentActivityService.revert(
			makeRevertDb(makeActivityEntry({ action: 'unlink_task_note', entityType: 'link' })),
			'user-1',
			activityId,
			humanActor,
			dependencies,
		)
		expect(calls).toEqual([
			'restoreNote:5:sage:2026-12-26T06:55:50.949Z',
			'restoreNote:6::',
			'restoreDeletedNote',
			'restoreDeletedLink',
		])
		await expect(
			AgentActivityService.revert(
				makeRevertDb(makeActivityEntry({ action: 'move_note', entityType: 'note' })),
				'user-1',
				activityId,
				humanActor,
				dependencies,
			),
		).rejects.toThrow('not supported')

		await expect(
			AgentActivityService.revert(
				makeRevertDb(
					makeActivityEntry({
						action: 'update_task',
						entityType: 'task',
						beforeSnapshot: { title: 'Old' },
						afterSnapshot: { title: 'New' },
					}),
				),
				'user-1',
				activityId,
				humanActor,
				{
					...dependencies,
					restoreTask: TasksService.restoreSnapshotForRevert,
				},
			),
		).rejects.toThrow('Missing snapshot version')

		await expect(
			AgentActivityService.revert(
				makeRevertDb(
					makeActivityEntry({
						action: 'update_task',
						entityType: 'task',
						beforeSnapshot: { title: 'Old' },
						afterSnapshot: { title: 'New', version: 3 },
					}),
				),
				'user-1',
				activityId,
				humanActor,
				{
					...dependencies,
					softDeleteProject: async () => {
						calls.push('softDeleteProject')
					},
					restoreProject: async (
						_transaction: Db,
						_projectId: string,
						_snapshot: Record<string, unknown>,
						expectedAfterVersion: number | undefined,
					) => {
						calls.push(`restoreProject:${expectedAfterVersion}`)
					},
					restoreDeletedProject: async () => {
						calls.push('restoreDeletedProject')
					},
					restoreDeletedTask: async () => {
						calls.push('restoreDeletedTask')
					},
					restoreTask: async () => {
						throw new ConflictError('Entity was modified after this agent action')
					},
				},
			),
		).rejects.toThrow('modified after')
	})
})

describe('agent-activity HTTP route authorization', () => {
	it('rejects agent API keys on POST /agent-activity/:activityId/revert with 403', async () => {
		const agentActor: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-1',
			label: 'agent',
			permissions: { projects: ['read'], tasks: ['read', 'write'], notes: ['read', 'write'] },
		}
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => agentActor,
		})

		const response = await app.handle(
			new Request(`http://localhost/agent-activity/${activityId}/revert`, {
				method: 'POST',
			}),
		)
		expect(response.status).toBe(403)
	})

	it('rejects agent API keys on GET /agent-activity with 403', async () => {
		const agentActor: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-1',
			label: 'agent',
			permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
		}
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => agentActor,
		})

		const response = await app.handle(new Request('http://localhost/agent-activity'))
		expect(response.status).toBe(403)
	})
})
