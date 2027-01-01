import { describe, expect, it } from 'bun:test'
import { McpServer } from '@modelcontextprotocol/server'
import type { Db } from '../../src/db/client'
import {
	CreateTaskInputSchema,
	computeRequestHash,
	executeIdempotentWrite,
	MAX_BATCH_CREATE_SUBTASKS,
	type McpWriteServices,
	registerWriteTools,
} from '../../src/mcp/write-tools'
import type { ActorContext } from '../../src/middleware/auth'
import { McpIdempotencyService } from '../../src/modules/agent-activity/idempotency-service'
import { baseRow } from '../helpers'

const projectA = '11111111-1111-4111-8111-111111111111'
const projectB = '22222222-2222-4222-8222-222222222222'
const taskId = '33333333-3333-4333-8333-333333333333'
const parentTaskId = '66666666-6666-4666-8666-666666666666'
const noteId = '44444444-4444-4444-8444-444444444444'
const linkId = '55555555-5555-4555-8555-555555555555'

const readWriteAgent: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-rw',
	label: 'claude-rw',
	permissions: {
		projects: ['read'],
		tasks: ['read', 'write'],
		notes: ['read', 'write'],
	},
	allowedProjectIds: [projectA],
}

const readOnlyAgent: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-ro',
	label: 'claude-ro',
	permissions: {
		projects: ['read'],
		tasks: ['read'],
		notes: ['read'],
	},
}

const fakeDb = {} as unknown as Db
const fakeTransaction = { isTransaction: true } as unknown as Db

type RegisteredToolHandler = (args: Record<string, unknown>) => Promise<{
	isError?: boolean
	content: Array<{ text: string }>
}>

function getRegisteredTool(server: McpServer, toolName: string): RegisteredToolHandler {
	const tool = getRegisteredTools(server)[toolName]
	if (!tool) {
		throw new Error(`Expected tool ${toolName} to be registered`)
	}
	return tool.handler
}

function readToolText(response: { content: Array<{ text: string }> }): string {
	const first = response.content[0]
	if (!first) {
		throw new Error('Expected tool response content')
	}
	return first.text
}

function getRegisteredTools(server: McpServer): Record<string, { handler: RegisteredToolHandler }> {
	return (
		server as unknown as {
			_registeredTools: Record<string, { handler: RegisteredToolHandler }>
		}
	)._registeredTools
}

function makeTaskFixture(projectId = projectA, version = 1) {
	return {
		id: taskId,
		project_id: projectId,
		parent_id: null,
		title: 'Draft PRD',
		status: 'todo' as const,
		description: 'Initial',
		color: null,
		position: 1024,
		created_by: 'agent' as const,
		created_by_label: 'claude-rw',
		created_at: baseRow.createdAt.toISOString(),
		updated_at: baseRow.updatedAt.toISOString(),
		version,
	}
}

function makeNoteFixture(projectId = projectA, body = '# Hello', version = 1) {
	return {
		id: noteId,
		project_id: projectId,
		title: 'Spec note',
		body_markdown: body,
		color: null,
		pinned_at: null,
		is_context: false,
		created_by: 'agent' as const,
		created_by_label: 'claude-rw',
		created_at: baseRow.createdAt.toISOString(),
		updated_at: baseRow.updatedAt.toISOString(),
		version,
	}
}

function makeFakeServices(overrides: Partial<McpWriteServices> = {}): {
	services: McpWriteServices
	recordedActivities: Array<Record<string, unknown>>
	idempotencyStore: Map<string, { requestHash: string; responseJson: Record<string, unknown> }>
	observedDbHandles: Db[]
} {
	const recordedActivities: Array<Record<string, unknown>> = []
	const observedDbHandles: Db[] = []
	const idempotencyStore = new Map<string, { requestHash: string; responseJson: Record<string, unknown> }>()

	const services: McpWriteServices = {
		withTransaction: async (_db, work) => work(fakeTransaction),
		getProject: async (_db, _userId, projectId) => ({
			...baseRow,
			id: projectId,
			is_inbox: false,
			pinned_at: null,
			archived_at: null,
			created_by: 'human',
			created_by_label: null,
			created_at: baseRow.createdAt.toISOString(),
			updated_at: baseRow.updatedAt.toISOString(),
		}),
		createProject: async (dbHandle, body) => {
			observedDbHandles.push(dbHandle)
			return {
				id: projectA,
				name: body.name,
				icon: body.icon ?? null,
				color: body.color ?? null,
				is_inbox: false,
				pinned_at: null,
				archived_at: null,
				created_by: 'agent',
				created_by_label: 'claude-rw',
				created_at: baseRow.createdAt.toISOString(),
				updated_at: baseRow.updatedAt.toISOString(),
				version: 1,
			}
		},
		updateProject: async (dbHandle, _userId, projectId, body) => {
			observedDbHandles.push(dbHandle)
			return {
				id: projectId,
				name: body.name ?? baseRow.name,
				icon: body.icon !== undefined ? body.icon : null,
				color: body.color !== undefined ? body.color : null,
				is_inbox: false,
				pinned_at: body.pinned ? baseRow.updatedAt.toISOString() : null,
				archived_at: body.archived ? baseRow.updatedAt.toISOString() : null,
				created_by: 'human',
				created_by_label: null,
				created_at: baseRow.createdAt.toISOString(),
				updated_at: baseRow.updatedAt.toISOString(),
				version: body.expected_version + 1,
			}
		},
		removeProject: async (dbHandle, _userId, projectId, expectedVersion) => {
			observedDbHandles.push(dbHandle)
			return {
				id: projectId,
				deleted_at: baseRow.updatedAt.toISOString(),
				version: expectedVersion + 1,
			}
		},
		createTask: async (dbHandle, _userId, projectId, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeTaskFixture(projectId, 1),
				title: body.title,
				description: body.description ?? '',
				status: body.status ?? 'todo',
				color: body.color ?? null,
			}
		},
		getTask: async (_db, _userId, id) => ({ ...makeTaskFixture(projectA, 1), id }),
		updateTask: async (dbHandle, _userId, id, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeTaskFixture(projectA, body.expected_version + 1),
				id,
				...(body.title ? { title: body.title } : {}),
				...(body.status ? { status: body.status } : {}),
				...(body.color !== undefined ? { color: body.color } : {}),
			}
		},
		createNote: async (dbHandle, projectId, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeNoteFixture(projectId, body.body_markdown ?? '', 1),
				title: body.title,
				color: body.color ?? null,
			}
		},
		getNote: async (_db, _userId, id) => ({ ...makeNoteFixture(projectA, '# Hello', 1), id }),
		appendNote: async (dbHandle, _userId, id, body) => {
			observedDbHandles.push(dbHandle)
			return {
				note: {
					...makeNoteFixture(projectA, `# Hello\n\n${body.content}`, body.expected_version + 1),
					id,
				},
				before: { title: 'Spec note', body_markdown: '# Hello' },
			}
		},
		moveTask: async (dbHandle, _userId, id, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeTaskFixture(body.target_project_id, body.expected_version + 1),
				id,
				...(body.status ? { status: body.status } : {}),
				...(body.position !== undefined ? { position: body.position } : {}),
			}
		},
		duplicateTask: async (dbHandle, _userId, _id) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeTaskFixture(projectA, 1),
				id: parentTaskId,
				color: 'amber',
			}
		},
		duplicateTaskWithCount: async (dbHandle, _userId, _id, _actor, options) => {
			observedDbHandles.push(dbHandle)
			return {
				task: {
					...makeTaskFixture(projectA, 1),
					id: parentTaskId,
					status: options?.status ?? 'todo',
					color: 'amber',
				},
				copiedSubtaskCount: 2,
			}
		},
		countTaskDeleteImpact: async () => ({ affectedSubtaskCount: 1, affectedLinkCount: 2 }),
		countNoteDeleteImpact: async () => ({ affectedLinkCount: 3 }),
		countProjectDeleteImpact: async () => ({ affectedTaskCount: 4, affectedNoteCount: 2 }),
		getProjectContextNote: async () => null,
		reorderTasks: async (dbHandle, _userId, projectId, body) => {
			observedDbHandles.push(dbHandle)
			return body.items.map((item, index) => ({
				...makeTaskFixture(projectId, item.expected_version + 1),
				id: item.id,
				status: body.status,
				position: (index + 1) * 1024,
			}))
		},
		removeTask: async (dbHandle, _userId, id, expectedVersion) => {
			observedDbHandles.push(dbHandle)
			return {
				id,
				deleted_at: baseRow.updatedAt.toISOString(),
				version: expectedVersion + 1,
			}
		},
		createLink: async (dbHandle, body) => {
			observedDbHandles.push(dbHandle)
			return {
				id: linkId,
				project_id: projectA,
				task_id: body.task_id,
				note_id: body.note_id,
				created_by: 'agent',
				created_by_label: 'claude-rw',
				created_at: baseRow.createdAt.toISOString(),
				updated_at: baseRow.updatedAt.toISOString(),
				version: 1,
			}
		},
		updateNote: async (dbHandle, _userId, id, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeNoteFixture(projectA, body.body_markdown ?? '# Hello', body.expected_version + 1),
				id,
				...(body.title !== undefined ? { title: body.title } : {}),
				...(body.color !== undefined ? { color: body.color } : {}),
				...(body.pinned !== undefined
					? { pinned_at: body.pinned ? baseRow.updatedAt.toISOString() : null }
					: {}),
			}
		},
		moveNote: async (dbHandle, _userId, id, body) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeNoteFixture(body.target_project_id, '# Hello', body.expected_version + 1),
				id,
			}
		},
		getNoteRevision: async (_db, _userId, targetNoteId, revisionId) => ({
			id: revisionId,
			note_id: targetNoteId,
			revision_number: 1,
			title: 'Previous title',
			body_markdown: 'Previous body',
			created_by: 'human',
			created_by_label: null,
			created_at: baseRow.createdAt.toISOString(),
		}),
		restoreNoteRevision: async (dbHandle, _userId, id, _revisionId, expectedVersion) => {
			observedDbHandles.push(dbHandle)
			return {
				...makeNoteFixture(projectA, 'Previous body', expectedVersion + 1),
				id,
				title: 'Previous title',
			}
		},
		removeNote: async (dbHandle, _userId, id, expectedVersion) => {
			observedDbHandles.push(dbHandle)
			return {
				id,
				deleted_at: baseRow.updatedAt.toISOString(),
				version: expectedVersion + 1,
			}
		},
		getLink: async (_db, _userId, id) => ({
			id,
			project_id: projectA,
			task_id: taskId,
			note_id: noteId,
			created_by: 'human',
			created_by_label: null,
			created_at: baseRow.createdAt.toISOString(),
			updated_at: baseRow.updatedAt.toISOString(),
			version: 1,
		}),
		removeLink: async (dbHandle, _userId, id, expectedVersion) => {
			observedDbHandles.push(dbHandle)
			return {
				id,
				deleted_at: baseRow.updatedAt.toISOString(),
				version: expectedVersion + 1,
			}
		},
		recordActivity: async (dbHandle, input) => {
			observedDbHandles.push(dbHandle)
			recordedActivities.push(input as unknown as Record<string, unknown>)
			return {
				id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
				api_key_id: input.apiKeyId,
				api_key_label: input.apiKeyLabel,
				project_id: input.projectId,
				entity_type: input.entityType,
				entity_id: input.entityId,
				action: input.action,
				before_snapshot: input.beforeSnapshot,
				after_snapshot: input.afterSnapshot,
				reverted_at: null,
				created_at: baseRow.createdAt.toISOString(),
			}
		},
		claimIdempotency: async (dbHandle, params) => {
			observedDbHandles.push(dbHandle)
			const key = `${params.userId}:${params.apiKeyId}:${params.toolName}:${params.idempotencyKey}`
			const existing = idempotencyStore.get(key)
			if (!existing) {
				idempotencyStore.set(key, { requestHash: params.requestHash, responseJson: {} })
				return { status: 'proceed' as const }
			}
			if (existing.requestHash !== params.requestHash) {
				const { ConflictError } = await import('../../src/utils/errors')
				throw new ConflictError('Idempotency key was already used with different arguments')
			}
			return { status: 'replay' as const, responseJson: existing.responseJson }
		},
		completeIdempotency: async (dbHandle, params) => {
			observedDbHandles.push(dbHandle)
			const key = `${params.userId}:${params.apiKeyId}:${params.toolName}:${params.idempotencyKey}`
			idempotencyStore.set(key, {
				requestHash: params.requestHash,
				responseJson: params.responseJson,
			})
		},
		...overrides,
	}

	return { services, recordedActivities, idempotencyStore, observedDbHandles }
}

describe('computeRequestHash', () => {
	it('produces deterministic SHA-256 hex digest independent of object key order', async () => {
		const firstHash = await computeRequestHash({ second: 2, first: 1 })
		const secondHash = await computeRequestHash({ first: 1, second: 2 })
		const thirdHash = await computeRequestHash({ first: 1, second: 3 })
		expect(firstHash).toBe(secondHash)
		expect(firstHash).not.toBe(thirdHash)
		expect(firstHash).toHaveLength(64)
	})
})

describe('executeIdempotentWrite', () => {
	it('replays cached result for identical payload and throws ConflictError for mismatched payload', async () => {
		const { services, observedDbHandles } = makeFakeServices()
		let executions = 0

		const first = await executeIdempotentWrite({
			db: fakeDb,
			actor: readWriteAgent,
			toolName: 'create_task',
			idempotencyKey: 'idem-1',
			requestPayload: { project_id: projectA, title: 'One' },
			dryRun: false,
			validateDryRun: async () => ({ preview: true }),
			execute: async (transaction) => {
				expect(transaction).toBe(fakeTransaction)
				executions += 1
				return { id: taskId, title: 'One' }
			},
			services,
		})
		expect(first).toEqual({ id: taskId, title: 'One' })
		expect(executions).toBe(1)
		expect(observedDbHandles.every((handle) => handle === fakeTransaction)).toBe(true)

		const replay = await executeIdempotentWrite({
			db: fakeDb,
			actor: readWriteAgent,
			toolName: 'create_task',
			idempotencyKey: 'idem-1',
			requestPayload: { title: 'One', project_id: projectA },
			dryRun: false,
			validateDryRun: async () => ({ preview: true }),
			execute: async () => {
				executions += 1
				return { id: 'different' }
			},
			services,
		})
		expect(replay).toEqual({ id: taskId, title: 'One' })
		expect(executions).toBe(1)

		await expect(
			executeIdempotentWrite({
				db: fakeDb,
				actor: readWriteAgent,
				toolName: 'create_task',
				idempotencyKey: 'idem-1',
				requestPayload: { project_id: projectA, title: 'Changed' },
				dryRun: false,
				validateDryRun: async () => ({ preview: true }),
				execute: async () => ({ id: 'other' }),
				services,
			}),
		).rejects.toThrow('different arguments')
	})

	it('does not call completeIdempotency if execute throws', async () => {
		let completed = false
		const { services } = makeFakeServices({
			completeIdempotency: async () => {
				completed = true
			},
		})

		await expect(
			executeIdempotentWrite({
				db: fakeDb,
				actor: readWriteAgent,
				toolName: 'create_task',
				idempotencyKey: 'idem-fail',
				requestPayload: { project_id: projectA, title: 'Boom' },
				dryRun: false,
				validateDryRun: async () => ({ preview: true }),
				execute: async () => {
					throw new Error('activity insert failed')
				},
				services,
			}),
		).rejects.toThrow('activity insert failed')
		expect(completed).toBe(false)
	})

	it('returns dry_run preview without executing mutations or storing idempotency key', async () => {
		const { services, idempotencyStore } = makeFakeServices()
		let executed = false

		const result = await executeIdempotentWrite({
			db: fakeDb,
			actor: readWriteAgent,
			toolName: 'create_task',
			idempotencyKey: 'idem-dry',
			requestPayload: { project_id: projectA, title: 'Preview' },
			dryRun: true,
			validateDryRun: async () => ({ action: 'create_task', title: 'Preview' }),
			execute: async () => {
				executed = true
				return { id: taskId }
			},
			services,
		})

		expect(executed).toBe(false)
		expect(idempotencyStore.size).toBe(0)
		expect(result).toEqual({
			dry_run: true,
			valid: true,
			preview: { action: 'create_task', title: 'Preview' },
		})
	})

	it('exposes claim and complete on McpIdempotencyService', () => {
		expect(typeof McpIdempotencyService.claim).toBe('function')
		expect(typeof McpIdempotencyService.complete).toBe('function')
	})
})

describe('registerWriteTools', () => {
	it('registers all 17 write tools including soft-delete project, task, note, and link tools', () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services } = makeFakeServices()
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		expect(Object.keys(getRegisteredTools(server)).sort()).toEqual([
			'append_to_note',
			'create_note',
			'create_project',
			'create_task',
			'delete_note',
			'delete_project',
			'delete_task',
			'duplicate_task',
			'link_task_note',
			'move_note',
			'move_task',
			'reorder_tasks',
			'restore_note_revision',
			'unlink_task_note',
			'update_note',
			'update_project',
			'update_task',
		])
	})

	it('rejects read-only agent keys on create_task with Forbidden error', async () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services, recordedActivities } = makeFakeServices()
		registerWriteTools(server, fakeDb, readOnlyAgent, services)

		const response = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Blocked',
		})
		expect(response.isError).toBe(true)
		expect(response.content[0]?.text).toBe('Forbidden')
		expect(recordedActivities).toHaveLength(0)
	})

	it('prevents parent_id scope oracle on create_task dry_run', async () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services } = makeFakeServices({
			getTask: async (_db, _userId, id) => ({
				...makeTaskFixture(projectB, 1),
				id,
			}),
		})
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const response = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Subtask',
			parent_id: parentTaskId,
			dry_run: true,
		})
		expect(response.isError).toBe(true)
		expect(response.content[0]?.text).toBe('Not found')
	})

	it('executes all 5 handlers with bounded note outputs and version snapshots', async () => {
		const longBody = 'x'.repeat(5000)
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services, recordedActivities, observedDbHandles } = makeFakeServices({
			createNote: async (dbHandle, projectId, body) => {
				observedDbHandles.push(dbHandle)
				return {
					...makeNoteFixture(projectId, body.body_markdown ?? '', 1),
					title: body.title,
				}
			},
			appendNote: async (dbHandle, _userId, id, body) => {
				observedDbHandles.push(dbHandle)
				return {
					note: {
						...makeNoteFixture(projectA, longBody, body.expected_version + 1),
						id,
					},
					before: { title: 'Spec note', body_markdown: '# Hello' },
				}
			},
		})
		registerWriteTools(server, fakeDb, readWriteAgent, services)
		const createdTask = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'In scope',
		})
		expect(createdTask.isError).toBeUndefined()

		const updatedTask = await getRegisteredTool(
			server,
			'update_task',
		)({
			task_id: taskId,
			expected_version: 1,
			title: 'Updated title',
		})
		expect(updatedTask.isError).toBeUndefined()

		const createdNote = await getRegisteredTool(
			server,
			'create_note',
		)({
			project_id: projectA,
			title: 'Large note',
			body_markdown: longBody,
		})
		expect(createdNote.isError).toBeUndefined()
		const createdNotePayload = JSON.parse(readToolText(createdNote)) as {
			note: Record<string, unknown>
		}
		expect(createdNotePayload.note.body_markdown).toBeUndefined()
		expect(String(createdNotePayload.note.body_preview)).toHaveLength(240)
		expect(createdNotePayload.note.body_length).toBe(5000)

		const appendedNote = await getRegisteredTool(
			server,
			'append_to_note',
		)({
			note_id: noteId,
			expected_version: 1,
			content: 'Added line',
		})
		expect(appendedNote.isError).toBeUndefined()
		const appendedNotePayload = JSON.parse(readToolText(appendedNote)) as {
			note: Record<string, unknown>
		}
		expect(appendedNotePayload.note.body_markdown).toBeUndefined()
		expect(String(appendedNotePayload.note.body_preview)).toHaveLength(240)
		expect(appendedNotePayload.note.body_length).toBe(5000)

		const createdLink = await getRegisteredTool(
			server,
			'link_task_note',
		)({
			task_id: taskId,
			note_id: noteId,
		})
		expect(createdLink.isError).toBeUndefined()

		expect(recordedActivities.map((entry) => entry.action)).toEqual([
			'create_task',
			'update_task',
			'create_note',
			'append_to_note',
			'link_task_note',
		])
		expect((recordedActivities[1]?.afterSnapshot as Record<string, unknown>)?.version).toBe(2)
		expect((recordedActivities[3]?.afterSnapshot as Record<string, unknown>)?.version).toBe(2)
		expect(observedDbHandles.every((handle) => handle === fakeTransaction)).toBe(true)
	})

	it('supports dry_run on all 5 write tools without recording activity', async () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services, recordedActivities } = makeFakeServices()
		registerWriteTools(server, fakeDb, readWriteAgent, services)
		const dryResponses = await Promise.all([
			getRegisteredTool(
				server,
				'create_task',
			)({
				project_id: projectA,
				title: 'Dry',
				dry_run: true,
			}),
			getRegisteredTool(
				server,
				'update_task',
			)({
				task_id: taskId,
				expected_version: 1,
				title: 'Dry',
				dry_run: true,
			}),
			getRegisteredTool(
				server,
				'create_note',
			)({
				project_id: projectA,
				title: 'Dry',
				dry_run: true,
			}),
			getRegisteredTool(
				server,
				'append_to_note',
			)({
				note_id: noteId,
				expected_version: 1,
				content: 'Dry',
				dry_run: true,
			}),
			getRegisteredTool(
				server,
				'link_task_note',
			)({
				task_id: taskId,
				note_id: noteId,
				dry_run: true,
			}),
		])

		for (const response of dryResponses) {
			expect(response.isError).toBeUndefined()
			const payload = JSON.parse(readToolText(response)) as { dry_run: boolean; valid: boolean }
			expect(payload.dry_run).toBe(true)
			expect(payload.valid).toBe(true)
		}
		expect(recordedActivities).toHaveLength(0)
	})

	it('supports curated card colors on create_task, update_task, and create_note and records activity snapshots', async () => {
		const { services, recordedActivities } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const taskResponse = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Tinted task',
			color: 'sky',
		})
		expect(taskResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(taskResponse)).task.color).toBe('sky')

		const updateResponse = await getRegisteredTool(
			server,
			'update_task',
		)({
			task_id: taskId,
			expected_version: 1,
			color: null,
		})
		expect(updateResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(updateResponse)).task.color).toBeNull()

		const noteResponse = await getRegisteredTool(
			server,
			'create_note',
		)({
			project_id: projectA,
			title: 'Tinted note',
			color: 'sage',
		})
		expect(noteResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(noteResponse)).note.color).toBe('sage')

		expect(recordedActivities).toHaveLength(3)
		expect((recordedActivities[0]?.afterSnapshot as Record<string, unknown> | undefined)?.color).toBe('sky')
		expect((recordedActivities[1]?.beforeSnapshot as Record<string, unknown> | undefined)?.color).toBeNull()
		expect((recordedActivities[1]?.afterSnapshot as Record<string, unknown> | undefined)?.color).toBeNull()
		expect((recordedActivities[2]?.afterSnapshot as Record<string, unknown> | undefined)?.color).toBe('sage')
	})

	it('registers project write tools with scope, General protection, dry_run, and activity snapshots', async () => {
		const unscopedProjectsWriter: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-proj',
			label: 'claude-proj',
			permissions: { projects: ['read', 'write'] },
		}
		const { services, recordedActivities } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, unscopedProjectsWriter, services)

		const createdResponse = await getRegisteredTool(
			server,
			'create_project',
		)({
			name: 'Not App',
			color: 'lavender',
		})
		expect(createdResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(createdResponse)).project.name).toBe('Not App')

		const dryCreate = await getRegisteredTool(
			server,
			'create_project',
		)({
			name: 'Dry Project',
			dry_run: true,
		})
		expect(dryCreate.isError).toBeUndefined()
		expect(JSON.parse(readToolText(dryCreate)).dry_run).toBe(true)

		const updatedResponse = await getRegisteredTool(
			server,
			'update_project',
		)({
			project_id: projectA,
			expected_version: 3,
			name: 'Renamed App',
			color: 'sky',
		})
		expect(updatedResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(updatedResponse)).project.name).toBe('Renamed App')

		const deletedResponse = await getRegisteredTool(
			server,
			'delete_project',
		)({
			project_id: projectA,
			expected_version: 3,
		})
		expect(deletedResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(deletedResponse)).deleted.id).toBe(projectA)
		expect(recordedActivities).toHaveLength(3)
		expect(recordedActivities[0]?.action).toBe('create_project')
		expect(recordedActivities[1]?.action).toBe('update_project')
		expect(recordedActivities[2]?.action).toBe('delete_project')

		const scopedServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(
			scopedServer,
			fakeDb,
			{ ...unscopedProjectsWriter, allowedProjectIds: [projectA] },
			services,
		)
		const scopedCreate = await getRegisteredTool(scopedServer, 'create_project')({ name: 'Blocked' })
		expect(scopedCreate.isError).toBe(true)
		expect(readToolText(scopedCreate)).toContain('Project-scoped API keys cannot create projects')

		const inboxServices = makeFakeServices({
			getProject: async (_db, _userId, projectId) => ({
				...baseRow,
				id: projectId,
				is_inbox: true,
				pinned_at: null,
				archived_at: null,
				created_by: 'human',
				created_by_label: null,
				created_at: baseRow.createdAt.toISOString(),
				updated_at: baseRow.updatedAt.toISOString(),
			}),
		}).services
		const inboxServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(inboxServer, fakeDb, unscopedProjectsWriter, inboxServices)
		const archiveInbox = await getRegisteredTool(
			inboxServer,
			'update_project',
		)({ project_id: projectA, expected_version: 3, archived: true, dry_run: true })
		expect(archiveInbox.isError).toBe(true)
		const deleteInbox = await getRegisteredTool(
			inboxServer,
			'delete_project',
		)({ project_id: projectA, expected_version: 3, dry_run: true })
		expect(deleteInbox.isError).toBe(true)

		const readOnlyServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(readOnlyServer, fakeDb, readOnlyAgent, services)
		expect((await getRegisteredTool(readOnlyServer, 'create_project')({ name: 'No' })).isError).toBe(true)
		expect(
			(
				await getRegisteredTool(
					readOnlyServer,
					'update_project',
				)({ project_id: projectA, expected_version: 1, name: 'No' })
			).isError,
		).toBe(true)
		expect(
			(
				await getRegisteredTool(
					readOnlyServer,
					'delete_project',
				)({ project_id: projectA, expected_version: 1 })
			).isError,
		).toBe(true)
	})

	it('registers task move, duplicate, reorder, and delete tools with scope and dry_run checks', async () => {
		const multiProjectActor: ActorContext = {
			...readWriteAgent,
			allowedProjectIds: [projectA, projectB],
		}
		const { services, recordedActivities } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, multiProjectActor, services)

		const moveResponse = await getRegisteredTool(
			server,
			'move_task',
		)({
			task_id: taskId,
			expected_version: 1,
			target_project_id: projectB,
			status: 'doing',
		})
		expect(moveResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(moveResponse)).task.project_id).toBe(projectB)

		const singleScopeServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(singleScopeServer, fakeDb, readWriteAgent, services)
		const forbiddenMove = await getRegisteredTool(
			singleScopeServer,
			'move_task',
		)({
			task_id: taskId,
			expected_version: 1,
			target_project_id: projectB,
		})
		expect(forbiddenMove.isError).toBe(true)
		expect(readToolText(forbiddenMove)).toBe('Not found')

		const duplicateResponse = await getRegisteredTool(server, 'duplicate_task')({ task_id: taskId })
		expect(duplicateResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(duplicateResponse)).task.color).toBe('amber')

		const reorderResponse = await getRegisteredTool(
			server,
			'reorder_tasks',
		)({
			project_id: projectA,
			status: 'todo',
			items: [
				{ id: taskId, expected_version: 1 },
				{ id: parentTaskId, expected_version: 2 },
			],
		})
		expect(reorderResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(reorderResponse)).tasks).toHaveLength(2)

		const deleteResponse = await getRegisteredTool(
			server,
			'delete_task',
		)({
			task_id: taskId,
			expected_version: 1,
		})
		expect(deleteResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(deleteResponse)).deleted.id).toBe(taskId)
		expect(recordedActivities.map((entry) => entry.action)).toEqual([
			'move_task',
			'duplicate_task',
			'reorder_tasks',
			'delete_task',
		])
	})

	it('registers note update, move, restore revision, delete, and unlink_task_note tools', async () => {
		const multiProjectActor: ActorContext = {
			...readWriteAgent,
			allowedProjectIds: [projectA, projectB],
		}
		const { services, recordedActivities } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, multiProjectActor, services)

		const emptyUpdate = await getRegisteredTool(
			server,
			'update_note',
		)({
			note_id: noteId,
			expected_version: 1,
		})
		expect(emptyUpdate.isError).toBe(true)
		expect(readToolText(emptyUpdate)).toContain('At least one field must be provided')

		const updateDryRun = await getRegisteredTool(
			server,
			'update_note',
		)({
			note_id: noteId,
			expected_version: 1,
			title: 'Updated title',
			color: 'sky',
			pinned: true,
			dry_run: true,
		})
		expect(updateDryRun.isError).toBeUndefined()
		expect(JSON.parse(readToolText(updateDryRun))).toMatchObject({ dry_run: true, valid: true })

		const updateResponse = await getRegisteredTool(
			server,
			'update_note',
		)({
			note_id: noteId,
			expected_version: 1,
			title: 'Updated title',
			body_markdown: 'Updated body',
			color: 'sky',
			pinned: true,
		})
		expect(updateResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(updateResponse)).note.title).toBe('Updated title')

		const singleScopeServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(singleScopeServer, fakeDb, readWriteAgent, services)
		const forbiddenMove = await getRegisteredTool(
			singleScopeServer,
			'move_note',
		)({
			note_id: noteId,
			expected_version: 1,
			target_project_id: projectB,
		})
		expect(forbiddenMove.isError).toBe(true)
		expect(readToolText(forbiddenMove)).toBe('Not found')

		const moveResponse = await getRegisteredTool(
			server,
			'move_note',
		)({
			note_id: noteId,
			expected_version: 1,
			target_project_id: projectB,
		})
		expect(moveResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(moveResponse)).note.project_id).toBe(projectB)

		const revisionId = '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100001'
		const restoreDryRun = await getRegisteredTool(
			server,
			'restore_note_revision',
		)({
			note_id: noteId,
			revision_id: revisionId,
			expected_version: 1,
			dry_run: true,
		})
		expect(restoreDryRun.isError).toBeUndefined()
		expect(JSON.parse(readToolText(restoreDryRun))).toMatchObject({ dry_run: true, valid: true })

		const restoreMissingServices = makeFakeServices({
			getNoteRevision: async () => {
				throw new Error('Note revision not found')
			},
		})
		const restoreMissingServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(restoreMissingServer, fakeDb, multiProjectActor, restoreMissingServices.services)
		const missingDryRun = await getRegisteredTool(
			restoreMissingServer,
			'restore_note_revision',
		)({
			note_id: noteId,
			revision_id: revisionId,
			expected_version: 1,
			dry_run: true,
		})
		expect(missingDryRun.isError).toBe(true)

		const restoreResponse = await getRegisteredTool(
			server,
			'restore_note_revision',
		)({
			note_id: noteId,
			revision_id: revisionId,
			expected_version: 1,
		})
		expect(restoreResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(restoreResponse)).note.title).toBe('Previous title')

		const deleteNoteResponse = await getRegisteredTool(
			server,
			'delete_note',
		)({
			note_id: noteId,
			expected_version: 1,
		})
		expect(deleteNoteResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(deleteNoteResponse)).deleted.id).toBe(noteId)

		const unlinkResponse = await getRegisteredTool(
			server,
			'unlink_task_note',
		)({
			link_id: linkId,
			expected_version: 1,
		})
		expect(unlinkResponse.isError).toBeUndefined()
		expect(JSON.parse(readToolText(unlinkResponse)).deleted.id).toBe(linkId)

		expect(recordedActivities.map((entry) => entry.action)).toEqual([
			'update_note',
			'move_note',
			'restore_note_revision',
			'delete_note',
			'unlink_task_note',
		])
	})

	it('emits realtime invalidation events on MCP writes, skips dry_run, and isolates publisher errors', async () => {
		const emitted: Array<{ userId: string; type: string; action: string }> = []
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services, {
			publishToUser: (userId, event) => {
				emitted.push({ userId, type: event.type, action: event.action })
			},
		})

		await getRegisteredTool(server, 'create_task')({ project_id: projectA, title: 'Dry task', dry_run: true })
		expect(emitted).toHaveLength(0)

		const created = await getRegisteredTool(
			server,
			'create_task',
		)({ project_id: projectA, title: 'Real task' })
		expect(created.isError).toBeUndefined()
		expect(emitted).toEqual([{ userId: readWriteAgent.userId, type: 'task.changed', action: 'created' }])

		const originalConsoleError = console.error
		console.error = () => {}
		try {
			const failingServer = new McpServer({ name: 'not-api', version: '0.1.0' })
			registerWriteTools(failingServer, fakeDb, readWriteAgent, services, {
				publishToUser: () => {
					throw new Error('DO RPC failure')
				},
			})
			const stillOk = await getRegisteredTool(
				failingServer,
				'create_task',
			)({ project_id: projectA, title: 'Resilient task' })
			expect(stillOk.isError).toBeUndefined()
		} finally {
			console.error = originalConsoleError
		}
	})

	it('dispatches post-commit agent push summaries, skips dry_run/rollback, and isolates errors', async () => {
		const dispatched: Array<{ userId: string; summary: Record<string, unknown> }> = []
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services, undefined, {
			dispatchAgentSummary: (userId, summary) => {
				dispatched.push({ userId, summary })
			},
		})

		await getRegisteredTool(server, 'create_task')({ project_id: projectA, title: 'Dry task', dry_run: true })
		expect(dispatched).toHaveLength(0)

		const created = await getRegisteredTool(
			server,
			'create_task',
		)({ project_id: projectA, title: 'Push task' })
		expect(created.isError).toBeUndefined()
		expect(dispatched).toHaveLength(1)
		expect(dispatched[0]).toMatchObject({
			userId: readWriteAgent.userId,
			summary: {
				projectId: projectA,
				projectName: 'Basis Data',
				entityType: 'task.changed',
				action: 'created',
				toolAction: 'create_task',
				count: 1,
				actorLabel: 'claude-rw',
			},
		})

		const rollingBackServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		const rollbackDispatched: unknown[] = []
		registerWriteTools(
			rollingBackServer,
			fakeDb,
			readWriteAgent,
			{
				...services,
				withTransaction: async (targetDb, work) => {
					await services.withTransaction(targetDb, async (transaction) => {
						await work(transaction)
						throw new Error('rollback')
					})
					throw new Error('unreachable')
				},
			},
			undefined,
			{
				dispatchAgentSummary: (_userId, summary) => {
					rollbackDispatched.push(summary)
				},
			},
		)
		const failed = await getRegisteredTool(
			rollingBackServer,
			'create_task',
		)({ project_id: projectA, title: 'Rollback task' })
		expect(failed.isError).toBe(true)
		expect(rollbackDispatched).toHaveLength(0)

		const originalConsoleError = console.error
		console.error = () => {}
		try {
			const failingPushServer = new McpServer({ name: 'not-api', version: '0.1.0' })
			registerWriteTools(failingPushServer, fakeDb, readWriteAgent, services, undefined, {
				dispatchAgentSummary: () => {
					throw new Error('FCM failure')
				},
			})
			const stillOk = await getRegisteredTool(
				failingPushServer,
				'create_task',
			)({ project_id: projectA, title: 'Resilient push task' })
			expect(stillOk.isError).toBeUndefined()
		} finally {
			console.error = originalConsoleError
		}
	})
})

describe('Plan 1 MCP improvement regressions', () => {
	it('returns compact task output by default and full task when verbose is true', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const longDescription = 'a'.repeat(300)
		const compactResult = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Compact task',
			description: longDescription,
		})
		expect(compactResult.isError).toBeUndefined()
		const compactPayload = JSON.parse(readToolText(compactResult)) as { task: Record<string, unknown> }
		expect(compactPayload.task.description).toBeUndefined()
		expect(compactPayload.task.description_length).toBe(300)
		expect((compactPayload.task.description_preview as string).length).toBe(240)

		const verboseResult = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Verbose task',
			description: longDescription,
			verbose: true,
		})
		expect(verboseResult.isError).toBeUndefined()
		const verbosePayload = JSON.parse(readToolText(verboseResult)) as { task: Record<string, unknown> }
		expect(verbosePayload.task.description).toBe(longDescription)
	})

	it('rejects duplicate_task idempotency reuse with a different status and reports copied_subtask_count', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const first = await getRegisteredTool(
			server,
			'duplicate_task',
		)({
			task_id: taskId,
			status: 'todo',
			idempotency_key: 'dup-status-key',
		})
		expect(first.isError).toBeUndefined()
		const firstPayload = JSON.parse(readToolText(first)) as {
			task: { status: string }
			copied_subtask_count: number
		}
		expect(firstPayload.task.status).toBe('todo')
		expect(firstPayload.copied_subtask_count).toBe(2)

		const mismatch = await getRegisteredTool(
			server,
			'duplicate_task',
		)({
			task_id: taskId,
			status: 'doing',
			idempotency_key: 'dup-status-key',
		})
		expect(mismatch.isError).toBe(true)
	})

	it('records previous_context_note_id when create_note or update_note replaces the project context note', async () => {
		const previousNoteId = '77777777-7777-4777-8777-777777777777'
		const { services, recordedActivities } = makeFakeServices({
			getProjectContextNote: async () => ({
				...makeNoteFixture(projectA, '# Old context', 1),
				id: previousNoteId,
				is_context: true,
			}),
		})
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const created = await getRegisteredTool(
			server,
			'create_note',
		)({
			project_id: projectA,
			title: 'New context',
			is_context: true,
		})
		expect(created.isError).toBeUndefined()
		expect(recordedActivities[0]?.beforeSnapshot).toEqual({
			previous_context_note_id: previousNoteId,
		})

		const updated = await getRegisteredTool(
			server,
			'update_note',
		)({
			note_id: noteId,
			expected_version: 1,
			is_context: true,
		})
		expect(updated.isError).toBeUndefined()
		const updateBefore = recordedActivities[1]?.beforeSnapshot as Record<string, unknown> | undefined
		expect(updateBefore?.previous_context_note_id).toBe(previousNoteId)
	})

	it('enforces tasks:write and same-project check on create_note with task_id', async () => {
		const { services, recordedActivities } = makeFakeServices()
		const notesOnlyAgent: ActorContext = {
			...readWriteAgent,
			permissions: { projects: ['read'], tasks: ['read'], notes: ['read', 'write'] },
		}
		const notesOnlyServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(notesOnlyServer, fakeDb, notesOnlyAgent, services)
		const denied = await getRegisteredTool(
			notesOnlyServer,
			'create_note',
		)({ project_id: projectA, title: 'Linked note', task_id: taskId })
		expect(denied.isError).toBe(true)

		const crossProjectServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		const { services: crossServices } = makeFakeServices({
			getTask: async (_db, _userId, id) => ({ ...makeTaskFixture(projectB, 1), id }),
		})
		registerWriteTools(crossProjectServer, fakeDb, readWriteAgent, crossServices)
		const crossResult = await getRegisteredTool(
			crossProjectServer,
			'create_note',
		)({ project_id: projectA, title: 'Linked note', task_id: taskId })
		expect(crossResult.isError).toBe(true)

		const okServer = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(okServer, fakeDb, readWriteAgent, services)
		const ok = await getRegisteredTool(
			okServer,
			'create_note',
		)({ project_id: projectA, title: 'Linked note', task_id: taskId })
		expect(ok.isError).toBeUndefined()
		const payload = JSON.parse(readToolText(ok)) as { link?: { task_id: string } }
		expect(payload.link?.task_id).toBe(taskId)
		expect(recordedActivities.map((entry) => entry.action)).toEqual(['create_note', 'link_task_note'])
	})

	it('includes current_version on conflict and affected counts on delete previews', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const conflict = await getRegisteredTool(
			server,
			'unlink_task_note',
		)({
			link_id: linkId,
			expected_version: 9,
			dry_run: true,
		})
		expect(conflict.isError).toBe(true)
		expect(readToolText(conflict)).toContain('current_version')

		const deleteTaskPreview = await getRegisteredTool(
			server,
			'delete_task',
		)({ task_id: taskId, expected_version: 1, dry_run: true })
		expect(deleteTaskPreview.isError).toBeUndefined()
		const taskPreview = JSON.parse(readToolText(deleteTaskPreview)) as {
			preview: { affected_subtask_count: number; affected_link_count: number }
		}
		expect(taskPreview.preview.affected_subtask_count).toBe(1)
		expect(taskPreview.preview.affected_link_count).toBe(2)

		const deleteNotePreview = await getRegisteredTool(
			server,
			'delete_note',
		)({ note_id: noteId, expected_version: 1, dry_run: true })
		expect(deleteNotePreview.isError).toBeUndefined()
		const notePreview = JSON.parse(readToolText(deleteNotePreview)) as {
			preview: { affected_link_count: number }
		}
		expect(notePreview.preview.affected_link_count).toBe(3)
	})
})

describe('create_task batch subtasks (Plan 2)', () => {
	it('creates parent task and subtasks atomically with compact output and coalesced push notification', async () => {
		let createdIndex = 0
		const createdIds = [
			taskId,
			'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
			'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
		]
		const createdParentIds: Array<string | null> = []
		const dispatchedPushes: unknown[] = []
		const { services, recordedActivities } = makeFakeServices({
			createTask: async (_dbHandle, _userId, projectId, body) => {
				const id = createdIds[createdIndex] ?? `task-${createdIndex}`
				createdIndex += 1
				createdParentIds.push(body.parent_id ?? null)
				return {
					...makeTaskFixture(projectId, 1),
					id,
					parent_id: body.parent_id ?? null,
					title: body.title,
					description: body.description ?? '',
					status: body.status ?? 'todo',
					color: body.color ?? null,
				}
			},
		})
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services, undefined, {
			dispatchAgentSummary: (_userId, summary) => {
				dispatchedPushes.push(summary)
			},
		})

		const result = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Parent deliverable',
			subtasks: [
				{ title: 'Step 1', description: 'First step details', status: 'todo' },
				{ title: 'Step 2', status: 'doing', color: 'amber' },
			],
		})
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(readToolText(result)) as {
			task: { id: string; title: string }
			subtasks: Array<Record<string, unknown>>
		}
		expect(payload.task.id).toBe(taskId)
		expect(payload.subtasks).toEqual([
			{ id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', version: 1, title: 'Step 1' },
			{ id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', version: 1, title: 'Step 2' },
		])
		expect(createdParentIds).toEqual([null, taskId, taskId])
		expect(recordedActivities).toHaveLength(3)
		expect(recordedActivities.map((entry) => entry.action)).toEqual([
			'create_task',
			'create_task',
			'create_task',
		])
		expect(dispatchedPushes).toHaveLength(1)
		expect((dispatchedPushes[0] as { count: number }).count).toBe(3)
	})

	it('returns full subtask objects when verbose is true', async () => {
		let createdIndex = 0
		const { services } = makeFakeServices({
			createTask: async (_dbHandle, _userId, projectId, body) => {
				const id = createdIndex === 0 ? taskId : 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
				createdIndex += 1
				return {
					...makeTaskFixture(projectId, 1),
					id,
					parent_id: body.parent_id ?? null,
					title: body.title,
					description: body.description ?? '',
					status: body.status ?? 'todo',
				}
			},
		})
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const result = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Parent',
			verbose: true,
			subtasks: [{ title: 'Verbose child', description: 'Full body' }],
		})
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(readToolText(result)) as {
			subtasks: Array<Record<string, unknown>>
		}
		expect(payload.subtasks[0]?.description).toBe('Full body')
		expect(payload.subtasks[0]?.parent_id).toBe(taskId)
	})

	it('rejects combining parent_id and non-empty subtasks in both dry_run and execute paths', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const dryRun = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			parent_id: parentTaskId,
			title: 'Child task',
			subtasks: [{ title: 'Nested child' }],
			dry_run: true,
		})
		expect(dryRun.isError).toBe(true)
		expect(readToolText(dryRun)).toContain('Subtasks cannot have nested subtasks')

		const execute = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			parent_id: parentTaskId,
			title: 'Child task',
			subtasks: [{ title: 'Nested child' }],
		})
		expect(execute.isError).toBe(true)
		expect(readToolText(execute)).toContain('Subtasks cannot have nested subtasks')
	})

	it('rejects idempotency_key reuse when subtasks differ', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const first = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Batch parent',
			subtasks: [{ title: 'A' }],
			idempotency_key: 'batch-idem-1',
		})
		expect(first.isError).toBeUndefined()

		const mismatch = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Batch parent',
			subtasks: [{ title: 'B' }],
			idempotency_key: 'batch-idem-1',
		})
		expect(mismatch.isError).toBe(true)
	})

	it('reports subtask_count on dry_run without calling createTask and omits subtasks key when empty', async () => {
		let createCalls = 0
		const { services } = makeFakeServices({
			createTask: async (_dbHandle, _userId, projectId, body) => {
				createCalls += 1
				return {
					...makeTaskFixture(projectId, 1),
					title: body.title,
				}
			},
		})
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const dryRun = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Dry run parent',
			subtasks: [{ title: 'Sub 1' }, { title: 'Sub 2', status: 'doing' }],
			dry_run: true,
		})
		expect(dryRun.isError).toBeUndefined()
		expect(createCalls).toBe(0)
		const previewPayload = JSON.parse(readToolText(dryRun)) as {
			preview: { subtask_count: number; subtasks: Array<{ title: string; status: string }> }
		}
		expect(previewPayload.preview.subtask_count).toBe(2)
		expect(previewPayload.preview.subtasks).toHaveLength(2)

		const emptyResult = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'No subtasks',
			subtasks: [],
		})
		expect(emptyResult.isError).toBeUndefined()
		const emptyPayload = JSON.parse(readToolText(emptyResult)) as Record<string, unknown>
		expect('subtasks' in emptyPayload).toBe(false)
	})

	it('enforces max 20 subtasks in CreateTaskInputSchema', () => {
		const valid20 = CreateTaskInputSchema.safeParse({
			project_id: projectA,
			title: 'Valid batch',
			subtasks: Array.from({ length: MAX_BATCH_CREATE_SUBTASKS }, (_unused, index) => ({
				title: `Subtask ${index + 1}`,
			})),
		})
		expect(valid20.success).toBe(true)

		const invalid21 = CreateTaskInputSchema.safeParse({
			project_id: projectA,
			title: 'Too many subtasks',
			subtasks: Array.from({ length: MAX_BATCH_CREATE_SUBTASKS + 1 }, (_unused, index) => ({
				title: `Subtask ${index + 1}`,
			})),
		})
		expect(invalid21.success).toBe(false)
	})

	it('rolls back without dispatching push when a subtask creation throws mid-batch', async () => {
		let callCount = 0
		const dispatchedPushes: unknown[] = []
		const originalConsoleError = console.error
		console.error = () => {}
		try {
			const { services } = makeFakeServices({
				createTask: async (_dbHandle, _userId, projectId, body) => {
					callCount += 1
					if (callCount === 3) {
						throw new Error('Subtask insert failed')
					}
					return {
						...makeTaskFixture(projectId, 1),
						id: callCount === 1 ? taskId : 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
						parent_id: body.parent_id ?? null,
						title: body.title,
					}
				},
			})
			const server = new McpServer({ name: 'not-api', version: '0.1.0' })
			registerWriteTools(server, fakeDb, readWriteAgent, services, undefined, {
				dispatchAgentSummary: (_userId, summary) => {
					dispatchedPushes.push(summary)
				},
			})

			const failed = await getRegisteredTool(
				server,
				'create_task',
			)({
				project_id: projectA,
				title: 'Rollback parent',
				subtasks: [{ title: 'Sub 1' }, { title: 'Sub 2 boom' }],
			})
			expect(failed.isError).toBe(true)
			expect(dispatchedPushes).toHaveLength(0)
		} finally {
			console.error = originalConsoleError
		}
	})

	it('returns Not found for out-of-scope project before nested subtask check', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const result = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectB,
			parent_id: parentTaskId,
			title: 'Foreign nested attempt',
			subtasks: [{ title: 'Nested child' }],
		})
		expect(result.isError).toBe(true)
		expect(readToolText(result)).toBe('Not found')
	})

	it('normalizes omitted vs empty subtasks and includes verbose in idempotency hash', async () => {
		const { services } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const omitted = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Idem task',
			idempotency_key: 'idem-norm-key',
		})
		expect(omitted.isError).toBeUndefined()
		const omittedPayload = JSON.parse(readToolText(omitted)) as Record<string, unknown>
		expect('subtasks' in omittedPayload).toBe(false)

		const emptyReplay = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Idem task',
			subtasks: [],
			idempotency_key: 'idem-norm-key',
		})
		expect(emptyReplay.isError).toBeUndefined()

		const verboseMismatch = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Idem task',
			verbose: true,
			idempotency_key: 'idem-norm-key',
		})
		expect(verboseMismatch.isError).toBe(true)
	})

	it('bounds description stored in create_task afterSnapshot', async () => {
		const { services, recordedActivities } = makeFakeServices()
		const server = new McpServer({ name: 'not-api', version: '0.1.0' })
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const hugeDescription = 'x'.repeat(2000)
		const created = await getRegisteredTool(
			server,
			'create_task',
		)({
			project_id: projectA,
			title: 'Bounded snapshot task',
			description: hugeDescription,
		})
		expect(created.isError).toBeUndefined()
		const snapshot = recordedActivities[0]?.afterSnapshot as Record<string, unknown> | undefined
		expect(snapshot?.description).toBeUndefined()
		expect(snapshot?.description_length).toBe(2000)
		const preview = snapshot?.description_preview
		expect(typeof preview === 'string' ? preview.length : 0).toBe(240)
	})
})
