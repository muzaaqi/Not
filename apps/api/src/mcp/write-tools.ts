import type { McpServer } from '@modelcontextprotocol/server'
import { z } from 'zod'
import type { Db } from '../db/client'
import {
	type ActorContext,
	assertActorPermissions,
	assertActorProjectScope,
	PERMISSIONS,
	type PermissionRequirement,
} from '../middleware/auth'
import { computeRequestHash, McpIdempotencyService } from '../modules/agent-activity/idempotency-service'
import { AgentActivityService } from '../modules/agent-activity/service'
import { LinksService } from '../modules/links/service'
import { MAX_NOTE_BODY_CHARS, NOTE_BODY_PREVIEW_LENGTH, type Note } from '../modules/notes/model'
import { buildAppendedMarkdown, NotesService } from '../modules/notes/service'
import { ProjectsService } from '../modules/projects/service'
import { type Task, TaskStatusSchema } from '../modules/tasks/model'
import { TasksService } from '../modules/tasks/service'
import { NullableCardColorInputSchema } from '../utils/card-color'
import {
	ConflictError,
	HttpError,
	MAX_EXPECTED_VERSION,
	MAX_PG_INT,
	versionConflictError,
} from '../utils/errors'
import type { AgentPushSummary, PushDispatcher, TaskStatusValue } from '../utils/fcm'
import {
	createRealtimeEvent,
	type RealtimeEvent,
	type RealtimeEventAction,
	type RealtimePublisher,
	resolveRealtimeEventType,
	safePublishRealtime,
} from '../utils/realtime'
import { registerNoteAndLinkWriteTools } from './note-link-write-tools'
import { registerProjectWriteTools } from './project-write-tools'
import { registerExtraTaskWriteTools } from './task-write-tools'
import { truncateUtf16Safe } from './tools'

export { computeRequestHash }

export const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()

export const MAX_BATCH_CREATE_SUBTASKS = 20

const CreateSubtaskInputSchema = z.object({
	title: z.string().trim().min(1).max(200),
	description: z.string().trim().max(10_000).optional(),
	status: TaskStatusSchema.optional(),
	color: NullableCardColorInputSchema,
})

export const CreateTaskInputSchema = z.object({
	project_id: z.uuid(),
	title: z.string().trim().min(1).max(200),
	description: z.string().trim().max(10_000).optional(),
	status: TaskStatusSchema.optional(),
	color: NullableCardColorInputSchema,
	parent_id: z.uuid().nullable().optional(),
	subtasks: z.array(CreateSubtaskInputSchema).max(MAX_BATCH_CREATE_SUBTASKS).optional(),
	verbose: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const UpdateTaskInputSchema = z.object({
	task_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	title: z.string().trim().min(1).max(200).optional(),
	description: z.string().max(10_000).optional(),
	status: TaskStatusSchema.optional(),
	color: NullableCardColorInputSchema,
	position: z.number().int().min(0).max(MAX_PG_INT).optional(),
	verbose: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const CreateNoteInputSchema = z.object({
	project_id: z.uuid(),
	title: z.string().trim().min(1).max(200),
	body_markdown: z.string().max(MAX_NOTE_BODY_CHARS).optional(),
	color: NullableCardColorInputSchema,
	pinned: z.boolean().optional(),
	is_context: z.boolean().optional(),
	task_id: z.uuid().optional(),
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

const TASK_DESCRIPTION_PREVIEW_LENGTH = 240

export type McpWriteServices = {
	withTransaction: <Result>(db: Db, work: (transaction: Db) => Promise<Result>) => Promise<Result>
	getProject: typeof ProjectsService.getById
	createProject: typeof ProjectsService.create
	updateProject: typeof ProjectsService.update
	removeProject: typeof ProjectsService.remove
	createTask: typeof TasksService.create
	getTask: typeof TasksService.getById
	updateTask: typeof TasksService.update
	moveTask: typeof TasksService.move
	duplicateTask: typeof TasksService.duplicate
	duplicateTaskWithCount: typeof TasksService.duplicateWithCount
	countTaskDeleteImpact: typeof TasksService.countDeleteImpact
	countNoteDeleteImpact: typeof NotesService.countDeleteImpact
	countProjectDeleteImpact: typeof ProjectsService.countDeleteImpact
	getProjectContextNote: typeof NotesService.getProjectContextNote
	reorderTasks: typeof TasksService.reorder
	removeTask: typeof TasksService.remove
	createNote: typeof NotesService.create
	getNote: typeof NotesService.getById
	updateNote: typeof NotesService.update
	moveNote: typeof NotesService.move
	appendNote: typeof NotesService.append
	getNoteRevision: typeof NotesService.getRevisionById
	restoreNoteRevision: typeof NotesService.restoreRevision
	removeNote: typeof NotesService.remove
	getLink: typeof LinksService.getById
	createLink: typeof LinksService.create
	removeLink: typeof LinksService.remove
	recordActivity: typeof AgentActivityService.record
	claimIdempotency: typeof McpIdempotencyService.claim
	completeIdempotency: typeof McpIdempotencyService.complete
}

const defaultMcpWriteServices: McpWriteServices = {
	withTransaction: (db, work) => db.transaction(work),
	getProject: ProjectsService.getById,
	createProject: ProjectsService.create,
	updateProject: ProjectsService.update,
	removeProject: ProjectsService.remove,
	createTask: TasksService.create,
	getTask: TasksService.getById,
	updateTask: TasksService.update,
	moveTask: TasksService.move,
	duplicateTask: TasksService.duplicate,
	duplicateTaskWithCount: TasksService.duplicateWithCount,
	countTaskDeleteImpact: TasksService.countDeleteImpact,
	countNoteDeleteImpact: NotesService.countDeleteImpact,
	countProjectDeleteImpact: ProjectsService.countDeleteImpact,
	getProjectContextNote: NotesService.getProjectContextNote,
	reorderTasks: TasksService.reorder,
	removeTask: TasksService.remove,
	createNote: NotesService.create,
	getNote: NotesService.getById,
	updateNote: NotesService.update,
	moveNote: NotesService.move,
	appendNote: NotesService.append,
	getNoteRevision: NotesService.getRevisionById,
	restoreNoteRevision: NotesService.restoreRevision,
	removeNote: NotesService.remove,
	getLink: LinksService.getById,
	createLink: LinksService.create,
	removeLink: LinksService.remove,
	recordActivity: AgentActivityService.record,
	claimIdempotency: McpIdempotencyService.claim,
	completeIdempotency: McpIdempotencyService.complete,
}

export function assertUnarchivedProject(project: { archived_at: string | null }): void {
	if (project.archived_at !== null) {
		throw new ConflictError('Archived project is read-only; unarchive it first')
	}
}

export function toBoundedNoteOutput(note: Note) {
	return {
		id: note.id,
		project_id: note.project_id,
		title: note.title,
		body_preview: truncateUtf16Safe(note.body_markdown, NOTE_BODY_PREVIEW_LENGTH),
		body_length: note.body_markdown.length,
		color: note.color,
		pinned_at: note.pinned_at,
		is_context: note.is_context,
		version: note.version,
		updated_at: note.updated_at,
	}
}

export function toBoundedTaskOutput(task: Task) {
	return {
		id: task.id,
		project_id: task.project_id,
		parent_id: task.parent_id,
		title: task.title,
		status: task.status,
		description_preview: truncateUtf16Safe(task.description, TASK_DESCRIPTION_PREVIEW_LENGTH),
		description_length: task.description.length,
		color: task.color,
		position: task.position,
		version: task.version,
		updated_at: task.updated_at,
	}
}

export function toCompactSubtaskOutput(task: Task) {
	return {
		id: task.id,
		version: task.version,
		title: task.title,
	}
}

function toToolSuccessResult(payload: unknown) {
	return {
		content: [{ type: 'text' as const, text: JSON.stringify(payload) }],
	}
}

function toToolErrorResult(error: unknown) {
	if (error instanceof HttpError) {
		const isMaskedNotFound = error.status === 404 || error.message === 'API key is not scoped to this project'
		const message = isMaskedNotFound ? 'Not found' : error.message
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
	execute: (transaction: Db) => Promise<Record<string, unknown>>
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
	const requestHash = params.idempotencyKey ? await computeRequestHash(params.requestPayload) : null

	return params.services.withTransaction(params.db, async (transaction) => {
		if (params.idempotencyKey && requestHash) {
			const claim = await params.services.claimIdempotency(transaction, {
				userId: params.actor.userId,
				apiKeyId,
				toolName: params.toolName,
				idempotencyKey: params.idempotencyKey,
				requestHash,
			})
			if (claim.status === 'replay') {
				return claim.responseJson
			}
		}

		const responseJson = await params.execute(transaction)
		if (params.idempotencyKey && requestHash) {
			await params.services.completeIdempotency(transaction, {
				userId: params.actor.userId,
				apiKeyId,
				toolName: params.toolName,
				idempotencyKey: params.idempotencyKey,
				requestHash,
				responseJson,
			})
		}
		return responseJson
	})
}

export async function runWriteTool(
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

function mapActivityToRealtimeEvent(input: Parameters<typeof AgentActivityService.record>[1]): {
	type: ReturnType<typeof resolveRealtimeEventType>
	action: RealtimeEventAction
} {
	const type = resolveRealtimeEventType(input.entityType)
	const action: RealtimeEventAction =
		input.action.startsWith('delete_') || input.action === 'unlink_task_note'
			? 'deleted'
			: input.action.startsWith('move_')
				? 'moved'
				: input.action === 'reorder_tasks'
					? 'reordered'
					: input.action.startsWith('create_') ||
							input.action === 'duplicate_task' ||
							input.action === 'link_task_note'
						? 'created'
						: 'updated'
	return { type, action }
}

function safeDispatchPush(
	dispatcher: PushDispatcher | undefined,
	userId: string,
	summary: AgentPushSummary,
): void {
	if (!dispatcher) return
	try {
		const outcome = dispatcher.dispatchAgentSummary(userId, summary)
		if (outcome && typeof outcome.then === 'function') {
			outcome.catch((error: unknown) => {
				console.error('[FCM Dispatch Error]:', error instanceof Error ? error.message : 'unknown error')
			})
		}
	} catch (error) {
		console.error('[FCM Dispatch Error]:', error instanceof Error ? error.message : 'unknown error')
	}
}

function readTaskStatus(snapshot: Record<string, unknown> | null | undefined): TaskStatusValue | undefined {
	const value = snapshot?.status
	if (value === 'todo' || value === 'doing' || value === 'done') {
		return value
	}
	return undefined
}

function extractProjectName(input: Parameters<typeof AgentActivityService.record>[1]): string {
	const afterName = input.afterSnapshot?.name
	if (typeof afterName === 'string' && afterName.trim().length > 0) {
		return afterName.trim()
	}
	const beforeName = input.beforeSnapshot?.name
	if (typeof beforeName === 'string' && beforeName.trim().length > 0) {
		return beforeName.trim()
	}
	return 'Not'
}

export function registerWriteTools(
	server: McpServer,
	db: Db,
	actor: ActorContext,
	baseServices: McpWriteServices = defaultMcpWriteServices,
	realtimePublisher?: RealtimePublisher,
	pushDispatcher?: PushDispatcher,
): void {
	const pendingEventsByTransaction = new WeakMap<object, RealtimeEvent[]>()
	const pendingPushByTransaction = new WeakMap<object, Map<string, AgentPushSummary>>()
	const shouldInterceptWrites = Boolean(realtimePublisher || pushDispatcher)
	const actorLabel = actor.label?.trim() || 'Agent'
	const services: McpWriteServices = shouldInterceptWrites
		? {
				...baseServices,
				withTransaction: async (targetDb, work) => {
					const pendingEvents: RealtimeEvent[] = []
					const pendingPushes = new Map<string, AgentPushSummary>()
					const result = await baseServices.withTransaction(targetDb, async (transaction) => {
						pendingEventsByTransaction.set(transaction as object, pendingEvents)
						pendingPushByTransaction.set(transaction as object, pendingPushes)
						try {
							return await work(transaction)
						} finally {
							pendingEventsByTransaction.delete(transaction as object)
							pendingPushByTransaction.delete(transaction as object)
						}
					})
					for (const event of pendingEvents) {
						safePublishRealtime(realtimePublisher, actor.userId, event)
					}
					if (pushDispatcher && pendingPushes.size > 0) {
						for (const summary of pendingPushes.values()) {
							let projectName = summary.projectName
							if (projectName === 'Not' && summary.entityType !== 'project.changed') {
								try {
									const project = await baseServices.getProject(db, actor.userId, summary.projectId)
									projectName = project.name
								} catch {
									projectName = 'Not'
								}
							}
							safeDispatchPush(pushDispatcher, actor.userId, { ...summary, projectName })
						}
					}
					return result
				},
				recordActivity: async (transaction, input) => {
					const recorded = await baseServices.recordActivity(transaction, input)
					const { type, action } = mapActivityToRealtimeEvent(input)
					const rawVersion = input.afterSnapshot?.version
					const version =
						typeof rawVersion === 'number' && Number.isInteger(rawVersion) ? rawVersion : undefined
					const event = createRealtimeEvent({
						type,
						action,
						projectId: input.projectId,
						entityId: input.entityId,
						version,
					})
					const pendingEvents = pendingEventsByTransaction.get(transaction as object)
					if (pendingEvents) {
						pendingEvents.push(event)
					} else {
						safePublishRealtime(realtimePublisher, actor.userId, event)
					}
					if (pushDispatcher) {
						const statusBefore = readTaskStatus(input.beforeSnapshot)
						const statusAfter = readTaskStatus(input.afterSnapshot)
						const changedStatus =
							input.action === 'update_task' && statusAfter && statusBefore !== statusAfter
								? statusAfter
								: undefined
						const summaryKey = `${input.projectId}:${type}:${input.action}`
						const summary: AgentPushSummary = {
							projectId: input.projectId,
							projectName: extractProjectName(input),
							entityType: type,
							action,
							toolAction: input.action,
							entityId: input.entityId,
							count: 1,
							actorLabel,
							statusAfter: changedStatus,
						}
						const pushMap = pendingPushByTransaction.get(transaction as object)
						if (pushMap) {
							const existing = pushMap.get(summaryKey)
							if (existing) {
								existing.count += 1
								existing.entityId = input.entityId
								if (existing.statusAfter !== changedStatus) {
									existing.statusAfter = undefined
								}
							} else {
								pushMap.set(summaryKey, summary)
							}
						} else {
							safeDispatchPush(pushDispatcher, actor.userId, summary)
						}
					}
					return recorded
				},
			}
		: baseServices
	registerProjectWriteTools(server, db, actor, services)
	registerExtraTaskWriteTools(server, db, actor, services)
	registerNoteAndLinkWriteTools(server, db, actor, services)
	server.registerTool(
		'create_task',
		{
			description:
				'Create a task or subtask in a project. Title max 200 chars, description max 10000 chars. Optionally pass subtasks (max 20) on a top-level task to create parent and subtasks atomically in one transaction with compact { id, version, title } subtask responses. Returns { task, subtasks? } or { dry_run, valid, preview }. Supports dry_run, verbose, and idempotency_key. Requires scope: tasks:write.',
			inputSchema: CreateTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const requestedSubtasks = args.subtasks ?? []
				if (args.parent_id && requestedSubtasks.length > 0) {
					throw new ConflictError('Subtasks cannot have nested subtasks')
				}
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
						color: args.color,
						parent_id: args.parent_id,
						subtasks: args.subtasks,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						assertUnarchivedProject(project)
						if (args.parent_id) {
							const parent = await services.getTask(db, actor.userId, args.parent_id)
							assertActorProjectScope(actor, parent.project_id)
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
							color: args.color ?? null,
							parent_id: args.parent_id ?? null,
							subtask_count: requestedSubtasks.length,
							...(requestedSubtasks.length > 0
								? {
										subtasks: requestedSubtasks.map((subtask) => ({
											title: subtask.title,
											status: subtask.status ?? 'todo',
											color: subtask.color ?? null,
										})),
									}
								: {}),
						}
					},
					execute: async (transaction) => {
						const task = await services.createTask(
							transaction,
							actor.userId,
							args.project_id,
							{
								title: args.title,
								description: args.description,
								status: args.status,
								color: args.color,
								parent_id: args.parent_id,
							},
							actor,
						)
						await services.recordActivity(transaction, {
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
								color: task.color,
								position: task.position,
								version: task.version,
							},
						})
						const createdSubtasks: Task[] = []
						for (const subtaskInput of requestedSubtasks) {
							const createdSubtask = await services.createTask(
								transaction,
								actor.userId,
								args.project_id,
								{
									title: subtaskInput.title,
									description: subtaskInput.description,
									status: subtaskInput.status,
									color: subtaskInput.color,
									parent_id: task.id,
								},
								actor,
							)
							await services.recordActivity(transaction, {
								userId: actor.userId,
								apiKeyId: actor.apiKeyId,
								apiKeyLabel: actor.label,
								projectId: createdSubtask.project_id,
								entityType: 'task',
								entityId: createdSubtask.id,
								action: 'create_task',
								beforeSnapshot: null,
								afterSnapshot: {
									parent_id: task.id,
									title: createdSubtask.title,
									description: createdSubtask.description,
									status: createdSubtask.status,
									color: createdSubtask.color,
									position: createdSubtask.position,
									version: createdSubtask.version,
								},
							})
							createdSubtasks.push(createdSubtask)
						}
						return {
							task: args.verbose ? task : toBoundedTaskOutput(task),
							...(createdSubtasks.length > 0
								? {
										subtasks: createdSubtasks.map((subtask) =>
											args.verbose ? subtask : toCompactSubtaskOutput(subtask),
										),
									}
								: {}),
						}
					},
				})
			}),
	)

	server.registerTool(
		'update_task',
		{
			description:
				'Update a task using optimistic concurrency (expected_version). Title max 200 chars, description max 10000 chars. Returns { task } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: UpdateTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				if (
					args.title === undefined &&
					args.description === undefined &&
					args.status === undefined &&
					args.color === undefined &&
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
						color: args.color,
						position: args.position,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						const project = await services.getProject(db, actor.userId, existing.project_id)
						assertUnarchivedProject(project)
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						return {
							action: 'update_task',
							task_id: existing.id,
							current_version: existing.version,
							changes: {
								...(args.title !== undefined ? { title: args.title } : {}),
								...(args.description !== undefined ? { description: args.description } : {}),
								...(args.status !== undefined ? { status: args.status } : {}),
								...(args.color !== undefined ? { color: args.color } : {}),
								...(args.position !== undefined ? { position: args.position } : {}),
							},
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							title: existing.title,
							description: existing.description,
							status: existing.status,
							color: existing.color,
							position: existing.position,
						}
						const updated = await services.updateTask(
							transaction,
							actor.userId,
							args.task_id,
							{
								expected_version: args.expected_version,
								title: args.title,
								description: args.description,
								status: args.status,
								color: args.color,
								position: args.position,
							},
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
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
								color: updated.color,
								position: updated.position,
								version: updated.version,
							},
						})
						return { task: args.verbose ? updated : toBoundedTaskOutput(updated) }
					},
				})
			}),
	)

	server.registerTool(
		'create_note',
		{
			description:
				'Create a Markdown note in a project. Title max 200 chars, body max 200000 chars. Optionally set is_context: true to mark it as the single project context note, or pass task_id to link it atomically (requires tasks:write as well). Returns bounded { note, link? } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: notes:write (plus tasks:write when task_id is set).',
			inputSchema: CreateNoteInputSchema,
		},
		(args) =>
			runWriteTool(
				actor,
				args.task_id ? [...PERMISSIONS.notesWrite, ...PERMISSIONS.tasksWrite] : PERMISSIONS.notesWrite,
				async () => {
					const project = await services.getProject(db, actor.userId, args.project_id)
					assertActorProjectScope(actor, project.id)
					if (args.task_id) {
						const targetTask = await services.getTask(db, actor.userId, args.task_id)
						assertActorProjectScope(actor, targetTask.project_id)
						if (targetTask.project_id !== args.project_id) {
							throw new ConflictError('Task and note must belong to the same project')
						}
					}
					return executeIdempotentWrite({
						db,
						actor,
						toolName: 'create_note',
						idempotencyKey: args.idempotency_key,
						requestPayload: {
							project_id: args.project_id,
							title: args.title,
							body_markdown: args.body_markdown,
							color: args.color,
							pinned: args.pinned,
							is_context: args.is_context,
							task_id: args.task_id,
						},
						dryRun: args.dry_run,
						services,
						validateDryRun: async () => {
							assertUnarchivedProject(project)
							return {
								action: 'create_note',
								project_id: args.project_id,
								title: args.title,
								color: args.color ?? null,
								is_context: args.is_context ?? false,
								task_id: args.task_id ?? null,
							}
						},
						execute: async (transaction) => {
							const previousContextNote = args.is_context
								? await services.getProjectContextNote(transaction, actor.userId, args.project_id)
								: null
							const note = await services.createNote(
								transaction,
								args.project_id,
								{
									title: args.title,
									body_markdown: args.body_markdown,
									color: args.color,
									pinned: args.pinned,
									is_context: args.is_context,
								},
								actor,
							)
							await services.recordActivity(transaction, {
								userId: actor.userId,
								apiKeyId: actor.apiKeyId,
								apiKeyLabel: actor.label,
								projectId: note.project_id,
								entityType: 'note',
								entityId: note.id,
								action: 'create_note',
								beforeSnapshot: previousContextNote
									? { previous_context_note_id: previousContextNote.id }
									: null,
								afterSnapshot: {
									title: note.title,
									color: note.color,
									is_context: note.is_context,
									version: note.version,
								},
							})
							if (args.task_id) {
								const link = await services.createLink(
									transaction,
									{ task_id: args.task_id, note_id: note.id },
									actor,
								)
								await services.recordActivity(transaction, {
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
										version: link.version,
									},
								})
								return { note: toBoundedNoteOutput(note), link }
							}
							return { note: toBoundedNoteOutput(note) }
						},
					})
				},
			),
	)

	server.registerTool(
		'append_to_note',
		{
			description:
				'Append Markdown content (max 100000 chars) to an existing note while recording a revision snapshot. Returns bounded { note: { id, project_id, title, body_preview (max 240 chars), body_length, pinned_at, version, updated_at } } or { dry_run, valid, preview }. Supports expected_version, dry_run, and idempotency_key. Requires scope: notes:write.',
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
						assertUnarchivedProject(project)
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						buildAppendedMarkdown(existing.body_markdown, args.content, args.separator)
						return {
							action: 'append_to_note',
							note_id: existing.id,
							current_version: existing.version,
							append_length: args.content.length,
						}
					},
					execute: async (transaction) => {
						const { note, before } = await services.appendNote(
							transaction,
							actor.userId,
							args.note_id,
							{
								expected_version: args.expected_version,
								content: args.content,
								separator: args.separator,
							},
							actor,
						)
						await services.recordActivity(transaction, {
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
								version: note.version,
							},
						})
						return { note: toBoundedNoteOutput(note) }
					},
				})
			}),
	)

	server.registerTool(
		'link_task_note',
		{
			description:
				'Link a task and a note inside the same project. Returns { link } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scopes: tasks:write, notes:write.',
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
						assertUnarchivedProject(project)
						return {
							action: 'link_task_note',
							project_id: task.project_id,
							task_id: task.id,
							note_id: note.id,
						}
					},
					execute: async (transaction) => {
						const link = await services.createLink(
							transaction,
							{ task_id: args.task_id, note_id: args.note_id },
							actor,
						)
						await services.recordActivity(transaction, {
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
								version: link.version,
							},
						})
						return { link }
					},
				})
			}),
	)
}
