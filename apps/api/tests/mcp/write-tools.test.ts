import { describe, expect, it } from 'bun:test'
import { McpServer } from '@modelcontextprotocol/server'
import type { Db } from '../../src/db/client'
import {
	computeRequestHash,
	executeIdempotentWrite,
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
	it('registers exactly the 5 write tools with zero delete tools', () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services } = makeFakeServices()
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		expect(Object.keys(getRegisteredTools(server)).sort()).toEqual([
			'append_to_note',
			'create_note',
			'create_task',
			'link_task_note',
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
		expect(response.content[0]?.text).toContain('not scoped to this project')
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
})
