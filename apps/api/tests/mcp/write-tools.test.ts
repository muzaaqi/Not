import { describe, expect, it } from 'bun:test'
import { McpServer } from '@modelcontextprotocol/server'
import type { Db } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import {
	computeRequestHash,
	executeIdempotentWrite,
	type McpWriteServices,
	registerWriteTools,
} from '../../src/mcp/write-tools'
import { baseRow } from '../helpers'

const projectA = '11111111-1111-4111-8111-111111111111'
const projectB = '22222222-2222-4222-8222-222222222222'
const taskId = '33333333-3333-4333-8333-333333333333'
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

function makeTaskFixture(projectId = projectA, version = 1) {
	return {
		id: taskId,
		project_id: projectId,
		parent_id: null,
		title: 'Draft PRD',
		status: 'todo' as const,
		description: 'Initial',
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
} {
	const recordedActivities: Array<Record<string, unknown>> = []
	const idempotencyStore = new Map<
		string,
		{ requestHash: string; responseJson: Record<string, unknown> }
	>()

	const services: McpWriteServices = {
		getProject: async (_db, _userId, pid) => ({
			...baseRow,
			id: pid,
			is_inbox: false,
			pinned_at: null,
			archived_at: null,
			created_by: 'human',
			created_by_label: null,
			created_at: baseRow.createdAt.toISOString(),
			updated_at: baseRow.updatedAt.toISOString(),
		}),
		createTask: async (_db, _userId, pid, body) => ({
			...makeTaskFixture(pid, 1),
			title: body.title,
			description: body.description ?? '',
			status: body.status ?? 'todo',
		}),
		getTask: async (_db, _userId, id) => ({ ...makeTaskFixture(projectA, 1), id }),
		updateTask: async (_db, _userId, id, body) => ({
			...makeTaskFixture(projectA, body.expected_version + 1),
			id,
			...(body.title ? { title: body.title } : {}),
			...(body.status ? { status: body.status } : {}),
		}),
		createNote: async (_db, pid, body) => ({
			...makeNoteFixture(pid, body.body_markdown ?? '', 1),
			title: body.title,
		}),
		getNote: async (_db, _userId, id) => ({ ...makeNoteFixture(projectA, '# Hello', 1), id }),
		appendNote: async (_db, _userId, id, body) => ({
			note: {
				...makeNoteFixture(projectA, `# Hello\n\n${body.content}`, body.expected_version + 1),
				id,
			},
			before: { title: 'Spec note', body_markdown: '# Hello' },
		}),
		createLink: async (_db, body) => ({
			id: linkId,
			project_id: projectA,
			task_id: body.task_id,
			note_id: body.note_id,
			created_by: 'agent',
			created_by_label: 'claude-rw',
			created_at: baseRow.createdAt.toISOString(),
			updated_at: baseRow.updatedAt.toISOString(),
			version: 1,
		}),
		recordActivity: async (_db, input) => {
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
		findIdempotency: async (_db, params) => {
			const key = `${params.userId}:${params.apiKeyId}:${params.toolName}:${params.idempotencyKey}`
			return idempotencyStore.get(key) ?? null
		},
		saveIdempotency: async (_db, params) => {
			const key = `${params.userId}:${params.apiKeyId}:${params.toolName}:${params.idempotencyKey}`
			idempotencyStore.set(key, {
				requestHash: params.requestHash,
				responseJson: params.responseJson,
			})
		},
		...overrides,
	}

	return { services, recordedActivities, idempotencyStore }
}

describe('computeRequestHash', () => {
	it('produces deterministic SHA-256 hex digest independent of object key order', async () => {
		const a = await computeRequestHash({ b: 2, a: 1 })
		const b = await computeRequestHash({ a: 1, b: 2 })
		const c = await computeRequestHash({ a: 1, b: 3 })
		expect(a).toBe(b)
		expect(a).not.toBe(c)
		expect(a).toHaveLength(64)
	})
})

describe('executeIdempotentWrite', () => {
	it('replays cached result for identical payload and throws ConflictError for mismatched payload', async () => {
		const { services } = makeFakeServices()
		let executions = 0

		const first = await executeIdempotentWrite({
			db: fakeDb,
			actor: readWriteAgent,
			toolName: 'create_task',
			idempotencyKey: 'idem-1',
			requestPayload: { project_id: projectA, title: 'One' },
			dryRun: false,
			validateDryRun: async () => ({ preview: true }),
			execute: async () => {
				executions += 1
				return { id: taskId, title: 'One' }
			},
			services,
		})
		expect(first).toEqual({ id: taskId, title: 'One' })
		expect(executions).toBe(1)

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
})

describe('registerWriteTools', () => {
	it('registers exactly the 5 write tools with zero delete tools', () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services } = makeFakeServices()
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const registeredTools = (server as unknown as { _registeredTools: Record<string, unknown> })
			._registeredTools
		expect(Object.keys(registeredTools).sort()).toEqual([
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

		const registeredTools = (
			server as unknown as {
				_registeredTools: Record<
					string,
					{ handler: (args: Record<string, unknown>) => Promise<{ isError?: boolean; content: Array<{ text: string }> }> }
				>
			}
		)._registeredTools

		const res = await registeredTools.create_task!.handler({
			project_id: projectA,
			title: 'Blocked',
		})
		expect(res.isError).toBe(true)
		expect(res.content[0]?.text).toBe('Forbidden')
		expect(recordedActivities).toHaveLength(0)
	})

	it('enforces project scope and records agent activity for create_task', async () => {
		const server = new McpServer({ name: 'test', version: '0.1.0' })
		const { services, recordedActivities } = makeFakeServices()
		registerWriteTools(server, fakeDb, readWriteAgent, services)

		const registeredTools = (
			server as unknown as {
				_registeredTools: Record<
					string,
					{ handler: (args: Record<string, unknown>) => Promise<{ isError?: boolean; content: Array<{ text: string }> }> }
				>
			}
		)._registeredTools

		const denied = await registeredTools.create_task!.handler({
			project_id: projectB,
			title: 'Out of scope',
		})
		expect(denied.isError).toBe(true)
		expect(denied.content[0]?.text).toContain('not scoped to this project')

		const allowed = await registeredTools.create_task!.handler({
			project_id: projectA,
			title: 'In scope',
		})
		expect(allowed.isError).toBeUndefined()
		expect(recordedActivities).toHaveLength(1)
		expect(recordedActivities[0]?.action).toBe('create_task')
	})
})
