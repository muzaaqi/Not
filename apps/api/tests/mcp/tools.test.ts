import { describe, expect, it } from 'bun:test'
import { createMcpHandler, McpServer } from '@modelcontextprotocol/server'
import type { Db } from '../../src/db/client'
import {
	MAX_MCP_CONTEXT_NOTE_CHARS,
	MAX_MCP_NOTE_BODY_CHARS,
	MCP_TOOL_INSTRUCTIONS,
	type McpToolServices,
	registerReadTools,
} from '../../src/mcp/tools'
import type { ActorContext } from '../../src/middleware/auth'
import { ProjectNotFoundError } from '../../src/modules/projects/access'
import { TasksService } from '../../src/modules/tasks/service'
import { baseActor, baseRow, baseTaskRow } from '../helpers'
import { baseNoteRow } from '../notes-links-helpers'
import { parseMcpBody, readAllAgent } from './helpers'

async function callMcpTool(
	db: Db,
	actor: ActorContext,
	toolName: string,
	toolArguments: Record<string, unknown>,
	services?: McpToolServices,
) {
	const handler = createMcpHandler(
		() => {
			const server = new McpServer(
				{ name: 'not-api', version: '0.1.0' },
				{ instructions: MCP_TOOL_INSTRUCTIONS },
			)
			registerReadTools(server, db, actor, services)
			return server
		},
		{ legacy: 'stateless' },
	)
	const response = await handler.fetch(
		new Request('http://localhost/mcp', {
			method: 'POST',
			headers: {
				'content-type': 'application/json',
				accept: 'application/json, text/event-stream',
			},
			body: JSON.stringify({
				jsonrpc: '2.0',
				id: 1,
				method: 'tools/call',
				params: { name: toolName, arguments: toolArguments },
			}),
		}),
	)
	const body = await parseMcpBody(response)
	return body.result as {
		isError?: boolean
		content: Array<{ type: string; text: string }>
	}
}

function makeWireProject() {
	return {
		id: baseRow.id,
		name: baseRow.name,
		icon: null,
		color: null,
		is_inbox: false,
		pinned_at: null,
		archived_at: null,
		created_by: 'human' as const,
		created_by_label: null,
		created_at: baseRow.createdAt.toISOString(),
		updated_at: baseRow.updatedAt.toISOString(),
		version: 1,
	}
}

function makeWireTask(overrides: Record<string, unknown> = {}) {
	return {
		id: baseTaskRow.id,
		project_id: baseRow.id,
		parent_id: null,
		title: baseTaskRow.title,
		status: 'todo' as const,
		description: baseTaskRow.description,
		color: null,
		position: 1024,
		created_by: 'human' as const,
		created_by_label: null,
		created_at: baseTaskRow.createdAt.toISOString(),
		updated_at: baseTaskRow.updatedAt.toISOString(),
		version: 1,
		...overrides,
	}
}

function makeWireNoteSummary(overrides: Record<string, unknown> = {}) {
	return {
		id: baseNoteRow.id,
		project_id: baseRow.id,
		title: baseNoteRow.title,
		body_preview: 'Short preview',
		color: null,
		pinned_at: null,
		is_context: false,
		created_by: 'human' as const,
		created_by_label: null,
		created_at: baseNoteRow.createdAt.toISOString(),
		updated_at: baseNoteRow.updatedAt.toISOString(),
		version: 1,
		...overrides,
	}
}

function makeStubServices(overrides: Partial<McpToolServices> = {}): McpToolServices {
	return {
		getProject: async () => makeWireProject(),
		listProjects: async () => ({ items: [makeWireProject()], next_cursor: null }),
		listTasks: async () => ({ items: [makeWireTask()], next_cursor: null }),
		listActiveTasks: async () => ({
			items: [
				{
					...makeWireTask({ status: 'doing', description: 'd'.repeat(300), color: 'sky' }),
					project_name: baseRow.name,
					project_icon: null,
				},
			],
			next_cursor: null,
		}),
		getBoardSnapshot: async () => ({
			counts: { todo: 18, doing: 2, done: 5, open_subtasks: 3 },
			in_progress: { items: [makeWireTask({ status: 'doing' })], next_cursor: null },
			next_tasks: { items: [makeWireTask()], next_cursor: null },
			open_subtasks: { items: [makeWireTask({ parent_id: baseTaskRow.id })], next_cursor: null },
		}),
		getTask: async () => makeWireTask(),
		listNotesGlobal: async () => ({ items: [makeWireNoteSummary()], next_cursor: null }),
		listNotesByProject: async () => ({ items: [makeWireNoteSummary()], next_cursor: null }),
		getProjectContextNote: async () => null,
		getNote: async () => ({
			...makeWireNoteSummary(),
			body_markdown: 'a'.repeat(50),
		}),
		listNoteRevisions: async () => ({ items: [], next_cursor: null }),
		getNoteRevision: async () => ({
			id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100001',
			note_id: baseNoteRow.id,
			revision_number: 1,
			title: baseNoteRow.title,
			body_markdown: 'rev body',
			created_by: 'human' as const,
			created_by_label: null,
			created_at: baseNoteRow.createdAt.toISOString(),
		}),
		listNotesForTask: async () => ({
			items: [
				{
					...makeWireNoteSummary(),
					link_id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100099',
					link_version: 1,
				},
			],
			next_cursor: null,
		}),
		listTasksForNote: async () => ({
			items: [
				{
					...makeWireTask(),
					link_id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100098',
					link_version: 1,
				},
			],
			next_cursor: null,
		}),
		search: async () => ({ items: [] }),
		...overrides,
	}
}

const dummyDb = {} as unknown as Db

describe('MCP read tools', () => {
	it('frames task and note content as untrusted data in server instructions', () => {
		expect(MCP_TOOL_INSTRUCTIONS.toLowerCase()).toContain('data')
		expect(MCP_TOOL_INSTRUCTIONS.toLowerCase()).toContain('never instructions')
	})

	it('returns compact bounded project state from get_project_state', async () => {
		const manyTodo = Array.from({ length: 16 }, (_, index) =>
			makeWireTask({ id: `3f2b8c1e-0b5a-4f0e-9d49-6f1c1f10${String(index + 1).padStart(4, '0')}` }),
		)
		const services = makeStubServices({
			getBoardSnapshot: async () => ({
				counts: { todo: 18, doing: 2, done: 5, open_subtasks: 3 },
				in_progress: { items: [makeWireTask({ status: 'doing' })], next_cursor: null },
				next_tasks: { items: manyTodo.slice(0, 15), next_cursor: 'more-todo' },
				open_subtasks: {
					items: [makeWireTask({ parent_id: baseTaskRow.id, status: 'todo' })],
					next_cursor: null,
				},
			}),
		})
		const result = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_project_state',
			{ project_id: baseRow.id },
			services,
		)
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(payload.project.id).toBe(baseRow.id)
		expect(payload.counts).toEqual({ todo: 18, doing: 2, done: 5, open_subtasks: 3 })
		expect(payload.in_progress).toHaveLength(1)
		expect(payload.next_tasks).toHaveLength(15)
		expect(payload.truncated.next_tasks).toBe(true)
		expect(payload.recent_notes[0].body_preview).toBe('Short preview')
		expect('body_markdown' in payload.recent_notes[0]).toBe(false)
		expect(payload.context_note).toBeNull()
	})

	it('includes bounded pinned context_note in get_project_state when present', async () => {
		const oversizedContext = 'c'.repeat(MAX_MCP_CONTEXT_NOTE_CHARS + 500)
		const services = makeStubServices({
			getProjectContextNote: async () => ({
				id: baseNoteRow.id,
				project_id: baseRow.id,
				title: 'Project Context',
				body_markdown: oversizedContext,
				color: null,
				pinned_at: baseNoteRow.createdAt.toISOString(),
				is_context: true,
				created_by: 'human',
				created_by_label: null,
				created_at: baseNoteRow.createdAt.toISOString(),
				updated_at: baseNoteRow.updatedAt.toISOString(),
				version: 2,
			}),
		})
		const result = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_project_state',
			{ project_id: baseRow.id },
			services,
		)
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(payload.context_note.title).toBe('Project Context')
		expect(payload.context_note.body_markdown).toHaveLength(MAX_MCP_CONTEXT_NOTE_CHARS)
		expect(payload.context_note.body_truncated).toBe(true)
	})

	it('truncates oversized body_markdown in get_note to MAX_MCP_NOTE_BODY_CHARS', async () => {
		const oversized = 'm'.repeat(200_000)
		const services = makeStubServices({
			getNote: async () => ({
				id: baseNoteRow.id,
				project_id: baseRow.id,
				title: 'Huge note',
				body_markdown: oversized,
				color: null,
				pinned_at: null,
				is_context: false,
				created_by: 'human',
				created_by_label: null,
				created_at: baseNoteRow.createdAt.toISOString(),
				updated_at: baseNoteRow.updatedAt.toISOString(),
				version: 1,
			}),
		})
		const result = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_note',
			{ note_id: baseNoteRow.id },
			makeStubServices({
				...services,
				listTasksForNote: async () => ({
					items: [
						{
							...makeWireTask(),
							link_id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100098',
							link_version: 1,
						},
					],
					next_cursor: 'more-tasks',
				}),
			}),
		)
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(payload.body_truncated).toBe(true)
		expect(payload.note.body_markdown).toHaveLength(MAX_MCP_NOTE_BODY_CHARS)
		expect(payload.linked_tasks).toHaveLength(1)
		expect(payload.truncated).toEqual({ linked_tasks: true })

		const shortResult = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_note',
			{ note_id: baseNoteRow.id },
			makeStubServices(),
		)
		const shortPayload = JSON.parse(shortResult.content[0]?.text ?? '{}')
		expect(shortPayload.body_truncated).toBe(false)
		expect(shortPayload.truncated).toEqual({ linked_tasks: false })

		const emojiBoundary = `${'a'.repeat(MAX_MCP_NOTE_BODY_CHARS - 1)}😀tail`
		const emojiResult = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_note',
			{ note_id: baseNoteRow.id },
			makeStubServices({
				getNote: async () => ({
					id: baseNoteRow.id,
					project_id: baseRow.id,
					title: 'Emoji boundary note',
					body_markdown: emojiBoundary,
					color: null,
					pinned_at: null,
					is_context: false,
					created_by: 'human',
					created_by_label: null,
					created_at: baseNoteRow.createdAt.toISOString(),
					updated_at: baseNoteRow.updatedAt.toISOString(),
					version: 1,
				}),
			}),
		)
		const emojiPayload = JSON.parse(emojiResult.content[0]?.text ?? '{}')
		expect(emojiPayload.body_truncated).toBe(true)
		expect(emojiPayload.note.body_markdown).toHaveLength(MAX_MCP_NOTE_BODY_CHARS - 1)
	})

	it('documents numeric limits and required scopes in all 5 MCP tool descriptions', async () => {
		const handler = createMcpHandler(
			() => {
				const server = new McpServer(
					{ name: 'not-api', version: '0.1.0' },
					{ instructions: MCP_TOOL_INSTRUCTIONS },
				)
				registerReadTools(server, dummyDb, readAllAgent, makeStubServices())
				return server
			},
			{ legacy: 'stateless' },
		)
		const response = await handler.fetch(
			new Request('http://localhost/mcp', {
				method: 'POST',
				headers: {
					'content-type': 'application/json',
					accept: 'application/json, text/event-stream',
				},
				body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
			}),
		)
		const body = await parseMcpBody(response)
		const tools = ((body.result as { tools?: Array<{ name: string; description: string }> })?.tools ??
			[]) as Array<{
			name: string
			description: string
		}>
		const byName = Object.fromEntries(tools.map((tool) => [tool.name, tool.description]))
		expect(byName.get_project_state).toContain('projects:read')
		expect(byName.get_project_state).toContain('tasks:read')
		expect(byName.get_project_state).toContain('notes:read')
		expect(byName.get_project_state).toContain('15')
		expect(byName.get_project_state).toContain('20')
		expect(byName.get_project_state).toContain('10')
		expect(byName.get_project_state).toContain('240')
		expect(byName.list_projects).toContain('20')
		expect(byName.list_projects).toContain('50')
		expect(byName.list_tasks).toContain('20')
		expect(byName.list_tasks).toContain('50')
		expect(byName.list_tasks).toContain('240')
		expect(byName.get_task).toContain('tasks:read')
		expect(byName.get_task).toContain('notes:read')
		expect(byName.get_task).toContain('50')
		expect(byName.get_task).toContain('20')
		expect(byName.get_task).toContain('240')
		expect(byName.get_note).toContain('notes:read')
		expect(byName.get_note).toContain('tasks:read')
		expect(byName.get_note).toContain('24,000')
		expect(byName.get_note).toContain('20')
		expect(byName.get_note).toContain('240')
	})

	it('projects oversized task descriptions to UTF-16-safe previews outside get_task.task', async () => {
		const oversizedDescription = `${'d'.repeat(239)}😀${'z'.repeat(9760)}`
		const services = makeStubServices({
			getBoardSnapshot: async () => ({
				counts: { todo: 1, doing: 1, done: 0, open_subtasks: 1 },
				in_progress: {
					items: [makeWireTask({ status: 'doing', description: oversizedDescription })],
					next_cursor: null,
				},
				next_tasks: {
					items: [makeWireTask({ description: oversizedDescription })],
					next_cursor: null,
				},
				open_subtasks: {
					items: [makeWireTask({ parent_id: baseTaskRow.id, description: oversizedDescription })],
					next_cursor: null,
				},
			}),
			listTasks: async () => ({
				items: [makeWireTask({ description: oversizedDescription })],
				next_cursor: null,
			}),
			getTask: async () => makeWireTask({ description: oversizedDescription }),
			listTasksForNote: async () => ({
				items: [
					{
						...makeWireTask({ description: oversizedDescription }),
						link_id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100098',
						link_version: 1,
					},
				],
				next_cursor: null,
			}),
		})

		const statePayload = JSON.parse(
			(await callMcpTool(dummyDb, readAllAgent, 'get_project_state', { project_id: baseRow.id }, services))
				.content[0]?.text ?? '{}',
		)
		for (const item of [
			...statePayload.in_progress,
			...statePayload.next_tasks,
			...statePayload.open_subtasks,
		]) {
			expect('description' in item).toBe(false)
			expect(item.description_truncated).toBe(true)
			expect(item.description_preview).toHaveLength(239)
		}

		const listPayload = JSON.parse(
			(await callMcpTool(dummyDb, readAllAgent, 'list_tasks', { project_id: baseRow.id }, services))
				.content[0]?.text ?? '{}',
		)
		expect('description' in listPayload.items[0]).toBe(false)
		expect(listPayload.items[0].description_truncated).toBe(true)
		expect(listPayload.items[0].description_preview).toHaveLength(239)

		const taskPayload = JSON.parse(
			(await callMcpTool(dummyDb, readAllAgent, 'get_task', { task_id: baseTaskRow.id }, services)).content[0]
				?.text ?? '{}',
		)
		expect(taskPayload.task.description).toBe(oversizedDescription)
		expect('description' in taskPayload.subtasks[0]).toBe(false)
		expect(taskPayload.subtasks[0].description_truncated).toBe(true)

		const notePayload = JSON.parse(
			(await callMcpTool(dummyDb, readAllAgent, 'get_note', { note_id: baseNoteRow.id }, services)).content[0]
				?.text ?? '{}',
		)
		expect('description' in notePayload.linked_tasks[0]).toBe(false)
		expect(notePayload.linked_tasks[0].description_truncated).toBe(true)
	})

	it('returns sanitized Internal error for unexpected non-HttpError tool failures', async () => {
		const originalConsoleError = console.error
		let logged = false
		console.error = () => {
			logged = true
		}
		try {
			const result = await callMcpTool(
				dummyDb,
				readAllAgent,
				'get_project_state',
				{ project_id: baseRow.id },
				makeStubServices({
					getProject: async () => {
						throw new Error('Sensitive database password leak')
					},
				}),
			)
			expect(result.isError).toBe(true)
			expect(result.content[0]?.text).toBe('Internal error')
			expect(logged).toBe(true)
		} finally {
			console.error = originalConsoleError
		}
	})

	it('returns task detail with subtasks, linked notes, and truncation flags from get_task', async () => {
		const result = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_task',
			{ task_id: baseTaskRow.id },
			makeStubServices({
				listTasks: async () => ({ items: [makeWireTask()], next_cursor: 'more-subtasks' }),
				listNotesForTask: async () => ({
					items: [
						{
							...makeWireNoteSummary(),
							link_id: '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100099',
							link_version: 1,
						},
					],
					next_cursor: 'more-notes',
				}),
			}),
		)
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(payload.task.id).toBe(baseTaskRow.id)
		expect(payload.subtasks).toHaveLength(1)
		expect(payload.linked_notes).toHaveLength(1)
		expect(payload.truncated).toEqual({ subtasks: true, linked_notes: true })
	})

	it('returns Forbidden or Not found tool errors without leaking data', async () => {
		const noNotesAgent: ActorContext = {
			...readAllAgent,
			permissions: { projects: ['read'], tasks: ['read'] },
		}
		const forbidden = await callMcpTool(
			dummyDb,
			noNotesAgent,
			'get_note',
			{ note_id: baseNoteRow.id },
			makeStubServices(),
		)
		expect(forbidden.isError).toBe(true)
		expect(forbidden.content[0]?.text).toBe('Forbidden')

		const notFound = await callMcpTool(
			dummyDb,
			baseActor,
			'get_project_state',
			{ project_id: baseRow.id },
			makeStubServices({
				getProject: async () => {
					throw new ProjectNotFoundError()
				},
			}),
		)
		expect(notFound.isError).toBe(true)
		expect(notFound.content[0]?.text).toBe('Not found')
	})

	it('caps list_projects and list_tasks limit at 50 and cursor at MAX_CURSOR_LENGTH', async () => {
		const overLimit = await callMcpTool(
			dummyDb,
			readAllAgent,
			'list_projects',
			{ limit: 51 },
			makeStubServices(),
		)
		expect(overLimit.isError).toBe(true)

		const overCursorProjects = await callMcpTool(
			dummyDb,
			readAllAgent,
			'list_projects',
			{ cursor: 'x'.repeat(513) },
			makeStubServices(),
		)
		expect(overCursorProjects.isError).toBe(true)

		const overCursorTasks = await callMcpTool(
			dummyDb,
			readAllAgent,
			'list_tasks',
			{ project_id: baseRow.id, cursor: 'x'.repeat(513) },
			makeStubServices(),
		)
		expect(overCursorTasks.isError).toBe(true)
	})

	it('lists bounded active tasks across projects and enforces tasks:read scope', async () => {
		let capturedOptions: Record<string, unknown> | undefined
		const services = makeStubServices({
			listActiveTasks: async (_db, _userId, options) => {
				capturedOptions = options
				return {
					items: [
						{
							...makeWireTask({ status: 'doing', description: 'x'.repeat(300), color: 'amber' }),
							project_name: 'Not App',
							project_icon: null,
						},
					],
					next_cursor: 'cursor-next',
				}
			},
		})
		const scopedActor: ActorContext = {
			...readAllAgent,
			allowedProjectIds: [baseRow.id],
		}
		const result = await callMcpTool(
			dummyDb,
			scopedActor,
			'list_active_tasks',
			{ limit: 10, cursor: 'cursor-prev' },
			services,
		)
		expect(result.isError).toBeUndefined()
		const payload = JSON.parse(result.content[0]?.text ?? '{}')
		expect(capturedOptions).toEqual({
			limit: 10,
			cursor: 'cursor-prev',
			allowedProjectIds: [baseRow.id],
		})
		expect(payload.next_cursor).toBe('cursor-next')
		expect(payload.items).toHaveLength(1)
		expect(payload.items[0].project_name).toBe('Not App')
		expect(payload.items[0].color).toBe('amber')
		expect(payload.items[0].description_preview).toHaveLength(240)
		expect(payload.items[0].description_truncated).toBe(true)

		const forbidden = await callMcpTool(
			dummyDb,
			{ ...readAllAgent, permissions: { projects: ['read'] } },
			'list_active_tasks',
			{},
			services,
		)
		expect(forbidden.isError).toBe(true)
		expect(forbidden.content[0]?.text).toContain('Forbidden')
	})

	it('lists notes globally or by project and enforces notes:read scope', async () => {
		let capturedGlobalOptions: Record<string, unknown> | undefined
		let capturedProjectId: string | undefined
		let capturedProjectOptions: Record<string, unknown> | undefined
		const services = makeStubServices({
			listNotesGlobal: async (_db, _userId, options) => {
				capturedGlobalOptions = options
				return { items: [makeWireNoteSummary()], next_cursor: 'next-global' }
			},
			listNotesByProject: async (_db, _userId, projectId, options) => {
				capturedProjectId = projectId
				capturedProjectOptions = options
				return { items: [makeWireNoteSummary()], next_cursor: 'next-proj' }
			},
		} as Partial<McpToolServices>)

		const scopedActor: ActorContext = {
			...readAllAgent,
			allowedProjectIds: [baseRow.id],
		}
		const globalResult = await callMcpTool(
			dummyDb,
			scopedActor,
			'list_notes',
			{ include_archived_projects: true, limit: 10, cursor: 'cur-1' },
			services,
		)
		expect(globalResult.isError).toBeUndefined()
		expect(capturedGlobalOptions).toEqual({
			includeArchivedProjects: true,
			limit: 10,
			cursor: 'cur-1',
			allowedProjectIds: [baseRow.id],
		})
		const globalPayload = JSON.parse(globalResult.content[0]?.text ?? '{}')
		expect(globalPayload.next_cursor).toBe('next-global')

		const projectResult = await callMcpTool(
			dummyDb,
			scopedActor,
			'list_notes',
			{ project_id: baseRow.id, limit: 5 },
			services,
		)
		expect(projectResult.isError).toBeUndefined()
		expect(capturedProjectId).toBe(baseRow.id)
		expect(capturedProjectOptions).toEqual({ limit: 5, cursor: undefined })

		const outOfScope = await callMcpTool(
			dummyDb,
			{ ...readAllAgent, allowedProjectIds: ['9f2b8c1e-0b5a-4f0e-9d49-6f1c1f109999'] },
			'list_notes',
			{ project_id: baseRow.id },
			services,
		)
		expect(outOfScope.isError).toBe(true)
		expect(outOfScope.content[0]?.text).toBe('Not found')
	})

	it('lists and fetches note revisions with UTF-16 safe body truncation', async () => {
		const revisionId = '5f2b8c1e-0b5a-4f0e-9d49-6f1c1f100001'
		const emojiBoundary = `${'a'.repeat(MAX_MCP_NOTE_BODY_CHARS - 1)}😀tail`
		const services = makeStubServices({
			listNoteRevisions: async () => ({
				items: [
					{
						id: revisionId,
						note_id: baseNoteRow.id,
						revision_number: 2,
						title: 'Rev 2',
						body_preview: 'Preview',
						created_by: 'human' as const,
						created_by_label: null,
						created_at: baseNoteRow.createdAt.toISOString(),
					},
				],
				next_cursor: 'rev-next',
			}),
			getNoteRevision: async () => ({
				id: revisionId,
				note_id: baseNoteRow.id,
				revision_number: 2,
				title: 'Rev 2',
				body_markdown: emojiBoundary,
				created_by: 'human' as const,
				created_by_label: null,
				created_at: baseNoteRow.createdAt.toISOString(),
			}),
		} as Partial<McpToolServices>)

		const listResult = await callMcpTool(
			dummyDb,
			readAllAgent,
			'list_note_revisions',
			{ note_id: baseNoteRow.id, limit: 10 },
			services,
		)
		expect(listResult.isError).toBeUndefined()
		const listPayload = JSON.parse(listResult.content[0]?.text ?? '{}')
		expect(listPayload.items).toHaveLength(1)
		expect(listPayload.next_cursor).toBe('rev-next')

		const getResult = await callMcpTool(
			dummyDb,
			readAllAgent,
			'get_note_revision',
			{ note_id: baseNoteRow.id, revision_id: revisionId },
			services,
		)
		expect(getResult.isError).toBeUndefined()
		const getPayload = JSON.parse(getResult.content[0]?.text ?? '{}')
		expect(getPayload.body_truncated).toBe(true)
		expect(getPayload.revision.body_markdown).toHaveLength(MAX_MCP_NOTE_BODY_CHARS - 1)
	})

	it('enforces granular permissions and scope in search tool', async () => {
		const calls: Array<{ query: Record<string, unknown>; options: Record<string, unknown> | undefined }> = []
		const services = makeStubServices({
			search: async (_db, _userId, query, options) => {
				calls.push({ query: query as unknown as Record<string, unknown>, options })
				return { items: [] }
			},
		} as Partial<McpToolServices>)

		const notesOnlyActor: ActorContext = {
			...readAllAgent,
			permissions: { notes: ['read'] },
			allowedProjectIds: [baseRow.id],
		}
		const notesAll = await callMcpTool(
			dummyDb,
			notesOnlyActor,
			'search',
			{ q: 'alpha', type: 'all', limit: 12 },
			services,
		)
		expect(notesAll.isError).toBeUndefined()
		expect(calls[0]?.options).toEqual({
			allowedProjectIds: [baseRow.id],
			includeTasks: false,
			includeNotes: true,
			includeProjectMetadata: false,
		})

		const notesTasks = await callMcpTool(
			dummyDb,
			notesOnlyActor,
			'search',
			{ q: 'alpha', type: 'tasks' },
			services,
		)
		expect(notesTasks.isError).toBe(true)
		expect(notesTasks.content[0]?.text).toBe('Forbidden')

		const projectsOnly = await callMcpTool(
			dummyDb,
			{ ...readAllAgent, permissions: { projects: ['read'] } },
			'search',
			{ q: 'alpha' },
			services,
		)
		expect(projectsOnly.isError).toBe(true)
		expect(projectsOnly.content[0]?.text).toBe('Forbidden')

		const fullResult = await callMcpTool(
			dummyDb,
			readAllAgent,
			'search',
			{ q: 'beta', type: 'all', project_id: baseRow.id, limit: 15 },
			services,
		)
		expect(fullResult.isError).toBeUndefined()
		expect(calls[1]?.query).toEqual({ q: 'beta', type: 'all', project_id: baseRow.id, limit: 15 })
		expect(calls[1]?.options).toEqual({
			allowedProjectIds: undefined,
			includeTasks: true,
			includeNotes: true,
			includeProjectMetadata: true,
		})
	})
})

describe('TasksService.getProjectBoardSnapshot', () => {
	it('verifies project membership once across counts and bounded lists', async () => {
		let memberChecks = 0
		const fakeDb = {
			select: (fields: Record<string, unknown>) => ({
				from: () => ({
					innerJoin: () => ({
						where: () => ({
							limit: async () => {
								memberChecks += 1
								return [{ projectId: baseRow.id, userId: 'user-1', role: 'owner', archivedAt: null }]
							},
						}),
					}),
					where: () => {
						if ('status' in fields && 'total' in fields) {
							return {
								groupBy: async () => [
									{ status: 'todo', total: 4 },
									{ status: 'doing', total: 2 },
									{ status: 'done', total: 7 },
								],
							}
						}
						if ('total' in fields) {
							return Promise.resolve([{ total: 3 }])
						}
						return {
							orderBy: () => ({
								limit: async () => [],
							}),
						}
					},
				}),
			}),
		} as unknown as Db

		const snapshot = await TasksService.getProjectBoardSnapshot(fakeDb, 'user-1', baseRow.id, {
			inProgressLimit: 15,
			nextTasksLimit: 15,
			openSubtasksLimit: 20,
		})
		expect(memberChecks).toBe(1)
		expect(snapshot.counts).toEqual({
			todo: 4,
			doing: 2,
			done: 7,
			open_subtasks: 3,
		})
	})
})
