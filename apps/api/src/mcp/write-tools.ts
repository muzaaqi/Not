import type { McpServer } from '@modelcontextprotocol/server'
import { and, eq, gt, sql } from 'drizzle-orm'
import { z } from 'zod'
import type { Db } from '../db/client'
import { mcpIdempotencyKeys } from '../db/schema'
import {
	type ActorContext,
	assertActorPermissions,
	assertActorProjectScope,
	PERMISSIONS,
	type PermissionRequirement,
} from '../middleware/auth'
import { AgentActivityService } from '../modules/agent-activity/service'
import { LinksService } from '../modules/links/service'
import { MAX_NOTE_BODY_CHARS } from '../modules/notes/model'
import { buildAppendedMarkdown, NotesService } from '../modules/notes/service'
import { ProjectsService } from '../modules/projects/service'
import { TaskStatusSchema } from '../modules/tasks/model'
import { TasksService } from '../modules/tasks/service'
import {
	ConflictError,
	HttpError,
	MAX_EXPECTED_VERSION,
	MAX_PG_INT,
} from '../utils/errors'

const IDEMPOTENCY_TTL_MS = 24 * 60 * 60 * 1000
const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()

const CreateTaskInputSchema = z.object({
	project_id: z.uuid(),
	title: z.string().trim().min(1).max(200),
	description: z.string().trim().max(10_000).optional(),
	status: TaskStatusSchema.optional(),
	parent_id: z.uuid().nullable().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const UpdateTaskInputSchema = z.object({
	task_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	title: z.string().trim().min(1).max(200).optional(),
	description: z.string().max(10_000).optional(),
	status: TaskStatusSchema.optional(),
	position: z.number().int().min(0).max(MAX_PG_INT).optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const CreateNoteInputSchema = z.object({
	project_id: z.uuid(),
	title: z.string().trim().min(1).max(200),
	body_markdown: z.string().max(MAX_NOTE_BODY_CHARS).optional(),
	pinned: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const AppendToNoteInputSchema = z.object({
	note_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	content: z.string().min(1).max(100_000),
	separator: z.string().max(16).optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const LinkTaskNoteInputSchema = z.object({
	task_id: z.uuid(),
	note_id: z.uuid(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

export type IdempotencyLookupParams = {
	userId: string
	apiKeyId: string
	toolName: string
	idempotencyKey: string
}

export type IdempotencySaveParams = IdempotencyLookupParams & {
	requestHash: string
	responseJson: Record<string, unknown>
}

export type McpWriteServices = {
	getProject: typeof ProjectsService.getById
	createTask: typeof TasksService.create
	getTask: typeof TasksService.getById
	updateTask: typeof TasksService.update
	createNote: typeof NotesService.create
	getNote: typeof NotesService.getById
	appendNote: typeof NotesService.append
	createLink: typeof LinksService.create
	recordActivity: typeof AgentActivityService.record
	findIdempotency: (
		db: Db,
		params: IdempotencyLookupParams,
	) => Promise<{ requestHash: string; responseJson: Record<string, unknown> } | null>
	saveIdempotency: (db: Db, params: IdempotencySaveParams) => Promise<void>
}

const defaultMcpWriteServices: McpWriteServices = {
	getProject: ProjectsService.getById,
	createTask: TasksService.create,
	getTask: TasksService.getById,
	updateTask: TasksService.update,
	createNote: NotesService.create,
	getNote: NotesService.getById,
	appendNote: NotesService.append,
	createLink: LinksService.create,
	recordActivity: AgentActivityService.record,
	findIdempotency: async (db, params) => {
		const [row] = await db
			.select({
				requestHash: mcpIdempotencyKeys.requestHash,
				responseJson: mcpIdempotencyKeys.responseJson,
			})
			.from(mcpIdempotencyKeys)
			.where(
				and(
					eq(mcpIdempotencyKeys.userId, params.userId),
					eq(mcpIdempotencyKeys.apiKeyId, params.apiKeyId),
					eq(mcpIdempotencyKeys.toolName, params.toolName),
					eq(mcpIdempotencyKeys.idempotencyKey, params.idempotencyKey),
					gt(mcpIdempotencyKeys.expiresAt, new Date()),
				),
			)
			.limit(1)
		return row ?? null
	},
	saveIdempotency: async (db, params) => {
		const now = new Date()
		await db
			.insert(mcpIdempotencyKeys)
			.values({
				userId: params.userId,
				apiKeyId: params.apiKeyId,
				toolName: params.toolName,
				idempotencyKey: params.idempotencyKey,
				requestHash: params.requestHash,
				responseJson: params.responseJson,
				createdAt: now,
				expiresAt: new Date(now.getTime() + IDEMPOTENCY_TTL_MS),
			})
			.onConflictDoUpdate({
				target: [
					mcpIdempotencyKeys.userId,
					mcpIdempotencyKeys.apiKeyId,
					mcpIdempotencyKeys.toolName,
					mcpIdempotencyKeys.idempotencyKey,
				],
				set: {
					requestHash: params.requestHash,
					responseJson: params.responseJson,
					createdAt: now,
					expiresAt: new Date(now.getTime() + IDEMPOTENCY_TTL_MS),
				},
				setWhere: sql`${mcpIdempotencyKeys.expiresAt} <= ${now}`,
			})
	},
}

function stableStringify(value: unknown): string {
	if (Array.isArray(value)) {
		return `[${value.map(stableStringify).join(',')}]`
	}
	if (value !== null && typeof value === 'object') {
		const entries = Object.entries(value as Record<string, unknown>)
			.filter(([, entryValue]) => entryValue !== undefined)
			.sort(([left], [right]) => (left < right ? -1 : left > right ? 1 : 0))
		return `{${entries.map(([key, entryValue]) => `${JSON.stringify(key)}:${stableStringify(entryValue)}`).join(',')}}`
	}
	return JSON.stringify(value)
}

export async function computeRequestHash(payload: unknown): Promise<string> {
	const encoded = new TextEncoder().encode(stableStringify(payload))
	const digest = await crypto.subtle.digest('SHA-256', encoded)
	return Array.from(new Uint8Array(digest))
		.map((byte) => byte.toString(16).padStart(2, '0'))
		.join('')
}

function toToolSuccessResult(payload: unknown) {
	return {
		content: [{ type: 'text' as const, text: JSON.stringify(payload) }],
	}
}

function toToolErrorResult(error: unknown) {
	if (error instanceof HttpError) {
		const message = error.status === 404 ? 'Not found' : error.message
		return {
			isError: true as const,
			content: [{ type: 'text' as const, text: message }],
		}
	}
	console.error(
		'[MCP Write Tool Unhandled Exception]:',
		error instanceof Error ? error.stack || error.message : error,
	)
	return {
		isError: true as const,
		content: [{ type: 'text' as const, text: 'Internal error' }],
	}
}

export async function executeIdempotentWrite(params: {
	db: Db
	actor: ActorContext
	toolName: string
	idempotencyKey?: string
	requestPayload: Record<string, unknown>
	dryRun?: boolean
	validateDryRun: () => Promise<Record<string, unknown>>
	execute: () => Promise<Record<string, unknown>>
	services: McpWriteServices
}): Promise<Record<string, unknown>> {
	if (params.dryRun) {
		const preview = await params.validateDryRun()
		return {
			dry_run: true,
			valid: true,
			preview,
		}
	}

	const apiKeyId = params.actor.apiKeyId ?? params.actor.userId
	const requestHash = params.idempotencyKey
		? await computeRequestHash(params.requestPayload)
		: null

	if (params.idempotencyKey && requestHash) {
		const cached = await params.services.findIdempotency(params.db, {
			userId: params.actor.userId,
			apiKeyId,
			toolName: params.toolName,
			idempotencyKey: params.idempotencyKey,
		})
		if (cached) {
			if (cached.requestHash !== requestHash) {
				throw new ConflictError('Idempotency key was already used with different arguments')
			}
			return cached.responseJson
		}
	}

	const responseJson = await params.execute()
	if (params.idempotencyKey && requestHash) {
		await params.services.saveIdempotency(params.db, {
			userId: params.actor.userId,
			apiKeyId,
			toolName: params.toolName,
			idempotencyKey: params.idempotencyKey,
			requestHash,
			responseJson,
		})
	}
	return responseJson
}

async function runWriteTool(
	actor: ActorContext,
	required: PermissionRequirement[],
	work: () => Promise<unknown>,
) {
	try {
		assertActorPermissions(actor, required)
		const payload = await work()
		return toToolSuccessResult(payload)
	} catch (error) {
		return toToolErrorResult(error)
	}
}

export function registerWriteTools(
	server: McpServer,
	db: Db,
	actor: ActorContext,
	services: McpWriteServices = defaultMcpWriteServices,
): void {
	server.registerTool(
		'create_task',
		{
			description:
				'Create a task or subtask in a project. Supports dry_run validation and idempotency_key. Requires scope: tasks:write.',
			inputSchema: CreateTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const project = await services.getProject(db, actor.userId, args.project_id)
				assertActorProjectScope(actor, project.id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'create_task',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						project_id: args.project_id,
						title: args.title,
						description: args.description,
						status: args.status,
						parent_id: args.parent_id,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (project.archived_at !== null) {
							throw new ConflictError('Archived project is read-only; unarchive it first')
						}
						if (args.parent_id) {
							const parent = await services.getTask(db, actor.userId, args.parent_id)
							if (parent.project_id !== args.project_id) {
								throw new ConflictError('Parent task must belong to the same project')
							}
							if (parent.parent_id !== null) {
								throw new ConflictError('Subtasks cannot have nested subtasks')
							}
						}
						return {
							action: 'create_task',
							project_id: args.project_id,
							title: args.title,
							status: args.status ?? 'todo',
							parent_id: args.parent_id ?? null,
						}
					},
					execute: async () => {
						const task = await services.createTask(
							db,
							actor.userId,
							args.project_id,
							{
								title: args.title,
								description: args.description,
								status: args.status,
								parent_id: args.parent_id,
							},
							actor,
						)
						await services.recordActivity(db, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: task.project_id,
							entityType: 'task',
							entityId: task.id,
							action: 'create_task',
							beforeSnapshot: null,
							afterSnapshot: {
								title: task.title,
								description: task.description,
								status: task.status,
								position: task.position,
							},
						})
						return { task }
					},
				})
			}),
	)

	server.registerTool(
		'update_task',
		{
			description:
				'Update a task using optimistic concurrency (expected_version). Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: UpdateTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				if (
					args.title === undefined &&
					args.description === undefined &&
					args.status === undefined &&
					args.position === undefined
				) {
					throw new ConflictError('At least one field must be provided for update')
				}
				const existing = await services.getTask(db, actor.userId, args.task_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'update_task',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						task_id: args.task_id,
						expected_version: args.expected_version,
						title: args.title,
						description: args.description,
						status: args.status,
						position: args.position,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						const project = await services.getProject(db, actor.userId, existing.project_id)
						if (project.archived_at !== null) {
							throw new ConflictError('Archived project is read-only; unarchive it first')
						}
						if (existing.version !== args.expected_version) {
							throw new ConflictError('Version conflict')
						}
						return {
							action: 'update_task',
							task_id: existing.id,
							current_version: existing.version,
							changes: {
								...(args.title !== undefined ? { title: args.title } : {}),
								...(args.description !== undefined ? { description: args.description } : {}),
								...(args.status !== undefined ? { status: args.status } : {}),
								...(args.position !== undefined ? { position: args.position } : {}),
							},
						}
					},
					execute: async () => {
						const beforeSnapshot = {
							title: existing.title,
							description: existing.description,
							status: existing.status,
							position: existing.position,
						}
						const updated = await services.updateTask(db, actor.userId, args.task_id, {
							expected_version: args.expected_version,
							title: args.title,
							description: args.description,
							status: args.status,
							position: args.position,
						})
						await services.recordActivity(db, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: updated.project_id,
							entityType: 'task',
							entityId: updated.id,
							action: 'update_task',
							beforeSnapshot,
							afterSnapshot: {
								title: updated.title,
								description: updated.description,
								status: updated.status,
								position: updated.position,
							},
						})
						return { task: updated }
					},
				})
			}),
	)

	server.registerTool(
		'create_note',
		{
			description:
				'Create a Markdown note in a project. Supports dry_run and idempotency_key. Requires scope: notes:write.',
			inputSchema: CreateNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				const project = await services.getProject(db, actor.userId, args.project_id)
				assertActorProjectScope(actor, project.id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'create_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						project_id: args.project_id,
						title: args.title,
						body_markdown: args.body_markdown,
						pinned: args.pinned,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (project.archived_at !== null) {
							throw new ConflictError('Archived project is read-only; unarchive it first')
						}
						return {
							action: 'create_note',
							project_id: args.project_id,
							title: args.title,
						}
					},
					execute: async () => {
						const note = await services.createNote(
							db,
							args.project_id,
							{
								title: args.title,
								body_markdown: args.body_markdown,
								pinned: args.pinned,
							},
							actor,
						)
						await services.recordActivity(db, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: note.project_id,
							entityType: 'note',
							entityId: note.id,
							action: 'create_note',
							beforeSnapshot: null,
							afterSnapshot: {
								title: note.title,
							},
						})
						return { note }
					},
				})
			}),
	)

	server.registerTool(
		'append_to_note',
		{
			description:
				'Append Markdown content to an existing note while recording a revision snapshot. Supports expected_version, dry_run, and idempotency_key. Requires scope: notes:write.',
			inputSchema: AppendToNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				const existing = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'append_to_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						note_id: args.note_id,
						expected_version: args.expected_version,
						content: args.content,
						separator: args.separator,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						const project = await services.getProject(db, actor.userId, existing.project_id)
						if (project.archived_at !== null) {
							throw new ConflictError('Archived project is read-only; unarchive it first')
						}
						if (existing.version !== args.expected_version) {
							throw new ConflictError('Version conflict')
						}
						buildAppendedMarkdown(existing.body_markdown, args.content, args.separator)
						return {
							action: 'append_to_note',
							note_id: existing.id,
							current_version: existing.version,
							append_length: args.content.length,
						}
					},
					execute: async () => {
						const { note, before } = await services.appendNote(
							db,
							actor.userId,
							args.note_id,
							{
								expected_version: args.expected_version,
								content: args.content,
								separator: args.separator,
							},
							actor,
						)
						await services.recordActivity(db, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: note.project_id,
							entityType: 'note',
							entityId: note.id,
							action: 'append_to_note',
							beforeSnapshot: before,
							afterSnapshot: {
								title: note.title,
								appended_length: args.content.length,
							},
						})
						return { note }
					},
				})
			}),
	)

	server.registerTool(
		'link_task_note',
		{
			description:
				'Link a task and a note inside the same project. Supports dry_run and idempotency_key. Requires scopes: tasks:write, notes:write.',
			inputSchema: LinkTaskNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.linksWrite, async () => {
				const task = await services.getTask(db, actor.userId, args.task_id)
				const note = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, task.project_id)
				assertActorProjectScope(actor, note.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'link_task_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						task_id: args.task_id,
						note_id: args.note_id,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (task.project_id !== note.project_id) {
							throw new ConflictError('Task and note must belong to the same project')
						}
						const project = await services.getProject(db, actor.userId, task.project_id)
						if (project.archived_at !== null) {
							throw new ConflictError('Archived project is read-only; unarchive it first')
						}
						return {
							action: 'link_task_note',
							project_id: task.project_id,
							task_id: task.id,
							note_id: note.id,
						}
					},
					execute: async () => {
						const link = await services.createLink(
							db,
							{ task_id: args.task_id, note_id: args.note_id },
							actor,
						)
						await services.recordActivity(db, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: link.project_id,
							entityType: 'link',
							entityId: link.id,
							action: 'link_task_note',
							beforeSnapshot: null,
							afterSnapshot: {
								task_id: link.task_id,
								note_id: link.note_id,
							},
						})
						return { link }
					},
				})
			}),
	)
}
