import type { McpServer } from '@modelcontextprotocol/server'
import { z } from 'zod'
import type { Db } from '../db/client'
import { type ActorContext, assertActorProjectScope, PERMISSIONS } from '../middleware/auth'
import { TaskStatusSchema } from '../modules/tasks/model'
import { ConflictError, MAX_EXPECTED_VERSION, MAX_PG_INT, versionConflictError } from '../utils/errors'
import {
	assertUnarchivedProject,
	executeIdempotentWrite,
	type McpWriteServices,
	runWriteTool,
	toBoundedTaskOutput,
} from './write-tools'

const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()

const MoveTaskInputSchema = z.object({
	task_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	target_project_id: z.uuid(),
	status: TaskStatusSchema.optional(),
	position: z.number().int().min(0).max(MAX_PG_INT).optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const DuplicateTaskInputSchema = z.object({
	task_id: z.uuid(),
	status: TaskStatusSchema.default('todo'),
	verbose: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const ReorderTasksInputSchema = z
	.object({
		project_id: z.uuid(),
		status: TaskStatusSchema,
		parent_id: z.uuid().nullable().optional(),
		items: z
			.array(
				z.object({
					id: z.uuid(),
					expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
				}),
			)
			.min(1)
			.max(200),
		idempotency_key: IdempotencyKeySchema,
		dry_run: z.boolean().optional(),
	})
	.refine((payload) => new Set(payload.items.map((item) => item.id)).size === payload.items.length, {
		message: 'Reorder items must not contain duplicate task IDs',
	})

const DeleteTaskInputSchema = z.object({
	task_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

export function registerExtraTaskWriteTools(
	server: McpServer,
	db: Db,
	actor: ActorContext,
	services: McpWriteServices,
): void {
	server.registerTool(
		'move_task',
		{
			description:
				'Move a top-level task to another accessible unarchived project using optimistic concurrency (expected_version). Returns { task } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: MoveTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const existing = await services.getTask(db, actor.userId, args.task_id)
				assertActorProjectScope(actor, existing.project_id)
				assertActorProjectScope(actor, args.target_project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'move_task',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						task_id: args.task_id,
						expected_version: args.expected_version,
						target_project_id: args.target_project_id,
						status: args.status,
						position: args.position,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (existing.parent_id !== null) {
							throw new ConflictError('Subtasks cannot be moved independently')
						}
						if (existing.project_id === args.target_project_id) {
							throw new ConflictError('Task is already in the target project')
						}
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						const sourceProject = await services.getProject(db, actor.userId, existing.project_id)
						const targetProject = await services.getProject(db, actor.userId, args.target_project_id)
						assertUnarchivedProject(sourceProject)
						assertUnarchivedProject(targetProject)
						return {
							action: 'move_task',
							task_id: existing.id,
							source_project_id: existing.project_id,
							target_project_id: args.target_project_id,
							status: args.status ?? existing.status,
						}
					},
					execute: async (transaction) => {
						const moved = await services.moveTask(
							transaction,
							actor.userId,
							args.task_id,
							{
								expected_version: args.expected_version,
								target_project_id: args.target_project_id,
								status: args.status,
								position: args.position,
							},
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: moved.project_id,
							entityType: 'task',
							entityId: moved.id,
							action: 'move_task',
							beforeSnapshot: {
								project_id: existing.project_id,
								status: existing.status,
								position: existing.position,
							},
							afterSnapshot: {
								project_id: moved.project_id,
								status: moved.status,
								position: moved.position,
								version: moved.version,
							},
						})
						return { task: moved }
					},
				})
			}),
	)

	server.registerTool(
		'duplicate_task',
		{
			description:
				'Duplicate a task (and its active subtasks) within the same project preserving color. Returns { task } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: DuplicateTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const existing = await services.getTask(db, actor.userId, args.task_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'duplicate_task',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						task_id: args.task_id,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						const project = await services.getProject(db, actor.userId, existing.project_id)
						assertUnarchivedProject(project)
						return {
							action: 'duplicate_task',
							source_task_id: existing.id,
							project_id: existing.project_id,
							title: existing.title,
							color: existing.color,
						}
					},
					execute: async (transaction) => {
						const duplicatedResult = services.duplicateTaskWithCount
							? await services.duplicateTaskWithCount(transaction, actor.userId, args.task_id, actor, {
									status: args.status,
								})
							: {
									task: await services.duplicateTask(transaction, actor.userId, args.task_id, actor),
									copiedSubtaskCount: 0,
								}
						const duplicated = duplicatedResult.task
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: duplicated.project_id,
							entityType: 'task',
							entityId: duplicated.id,
							action: 'duplicate_task',
							beforeSnapshot: {
								source_task_id: existing.id,
							},
							afterSnapshot: {
								title: duplicated.title,
								status: duplicated.status,
								color: duplicated.color,
								copied_subtask_count: duplicatedResult.copiedSubtaskCount,
								version: duplicated.version,
							},
						})
						return {
							task: args.verbose ? duplicated : toBoundedTaskOutput(duplicated),
							copied_subtask_count: duplicatedResult.copiedSubtaskCount,
						}
					},
				})
			}),
	)

	server.registerTool(
		'reorder_tasks',
		{
			description:
				'Atomically reorder tasks (or subtasks under parent_id) within a single column status. Max 200 items with unique IDs. Returns { tasks } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: ReorderTasksInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const project = await services.getProject(db, actor.userId, args.project_id)
				assertActorProjectScope(actor, project.id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'reorder_tasks',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						project_id: args.project_id,
						status: args.status,
						parent_id: args.parent_id,
						items: args.items,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						assertUnarchivedProject(project)
						return {
							action: 'reorder_tasks',
							project_id: args.project_id,
							status: args.status,
							parent_id: args.parent_id ?? null,
							item_count: args.items.length,
						}
					},
					execute: async (transaction) => {
						const tasks = await services.reorderTasks(
							transaction,
							actor.userId,
							args.project_id,
							{
								status: args.status,
								parent_id: args.parent_id,
								items: args.items,
							},
							actor.allowedProjectIds,
						)
						const firstItemId = tasks[0]?.id ?? args.items[0]?.id
						if (firstItemId) {
							await services.recordActivity(transaction, {
								userId: actor.userId,
								apiKeyId: actor.apiKeyId,
								apiKeyLabel: actor.label,
								projectId: args.project_id,
								entityType: 'task',
								entityId: firstItemId,
								action: 'reorder_tasks',
								beforeSnapshot: {
									status: args.status,
									parent_id: args.parent_id ?? null,
									item_ids: args.items.map((item) => item.id),
								},
								afterSnapshot: {
									ordered_ids: tasks.map((task) => task.id),
									status: args.status,
								},
							})
						}
						return { tasks }
					},
				})
			}),
	)

	server.registerTool(
		'delete_task',
		{
			description:
				'Soft-delete a task (and its active subtasks) using optimistic concurrency (expected_version). Never hard deletes. Returns { deleted } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: tasks:write.',
			inputSchema: DeleteTaskInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.tasksWrite, async () => {
				const existing = await services.getTask(db, actor.userId, args.task_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'delete_task',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						task_id: args.task_id,
						expected_version: args.expected_version,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						const project = await services.getProject(db, actor.userId, existing.project_id)
						assertUnarchivedProject(project)
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						const impact = services.countTaskDeleteImpact
							? await services.countTaskDeleteImpact(db, existing.id)
							: { affectedSubtaskCount: 0, affectedLinkCount: 0 }
						return {
							action: 'delete_task',
							task_id: existing.id,
							project_id: existing.project_id,
							title: existing.title,
							current_version: existing.version,
							affected_subtask_count: impact.affectedSubtaskCount,
							affected_link_count: impact.affectedLinkCount,
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							title: existing.title,
							description: existing.description,
							status: existing.status,
							color: existing.color,
							position: existing.position,
							parent_id: existing.parent_id,
						}
						const impact = services.countTaskDeleteImpact
							? await services.countTaskDeleteImpact(transaction, existing.id)
							: { affectedSubtaskCount: 0, affectedLinkCount: 0 }
						const deleted = await services.removeTask(
							transaction,
							actor.userId,
							args.task_id,
							args.expected_version,
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: existing.project_id,
							entityType: 'task',
							entityId: existing.id,
							action: 'delete_task',
							beforeSnapshot,
							afterSnapshot: {
								deleted_at: deleted.deleted_at,
								version: deleted.version,
							},
						})
						return {
							deleted,
							affected_subtask_count: impact.affectedSubtaskCount,
							affected_link_count: impact.affectedLinkCount,
						}
					},
				})
			}),
	)
}
