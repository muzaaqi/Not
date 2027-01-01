import type { McpServer } from '@modelcontextprotocol/server'
import { z } from 'zod'
import type { Db } from '../db/client'
import { type ActorContext, assertActorProjectScope, PERMISSIONS } from '../middleware/auth'
import { NullableCardColorInputSchema } from '../utils/card-color'
import { ConflictError, ForbiddenError, MAX_EXPECTED_VERSION, versionConflictError } from '../utils/errors'
import {
	assertUnarchivedProject,
	executeIdempotentWrite,
	type McpWriteServices,
	runWriteTool,
} from './write-tools'

const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()

const ProjectNameSchema = z.string().trim().min(1).max(120)
const ProjectIconSchema = z.string().trim().min(1).max(32).nullable().optional()

const CreateProjectInputSchema = z.object({
	name: ProjectNameSchema,
	icon: ProjectIconSchema,
	color: NullableCardColorInputSchema,
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const UpdateProjectInputSchema = z.object({
	project_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	name: ProjectNameSchema.optional(),
	icon: ProjectIconSchema,
	color: NullableCardColorInputSchema,
	pinned: z.boolean().optional(),
	archived: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const DeleteProjectInputSchema = z.object({
	project_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

export function registerProjectWriteTools(
	server: McpServer,
	db: Db,
	actor: ActorContext,
	services: McpWriteServices,
): void {
	server.registerTool(
		'create_project',
		{
			description:
				'Create a project for the authenticated user. Rejected for project-scoped API keys. Returns { project } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: projects:write.',
			inputSchema: CreateProjectInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.projectsWrite, async () => {
				if (actor.allowedProjectIds !== undefined && actor.allowedProjectIds !== null) {
					throw new ForbiddenError('Project-scoped API keys cannot create projects')
				}
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'create_project',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						name: args.name,
						icon: args.icon,
						color: args.color,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => ({
						action: 'create_project',
						name: args.name,
						icon: args.icon ?? null,
						color: args.color ?? null,
					}),
					execute: async (transaction) => {
						const project = await services.createProject(
							transaction,
							{
								name: args.name,
								icon: args.icon,
								color: args.color,
							},
							actor,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: project.id,
							entityType: 'project',
							entityId: project.id,
							action: 'create_project',
							beforeSnapshot: null,
							afterSnapshot: {
								name: project.name,
								icon: project.icon,
								color: project.color,
								version: project.version,
							},
						})
						return { project }
					},
				})
			}),
	)

	server.registerTool(
		'update_project',
		{
			description:
				'Update a project using optimistic concurrency (expected_version). Cannot archive the General project. Returns { project } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: projects:write.',
			inputSchema: UpdateProjectInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.projectsWrite, async () => {
				if (
					args.name === undefined &&
					args.icon === undefined &&
					args.color === undefined &&
					args.pinned === undefined &&
					args.archived === undefined
				) {
					throw new ConflictError('At least one field must be provided for update')
				}
				const existing = await services.getProject(db, actor.userId, args.project_id)
				assertActorProjectScope(actor, existing.id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'update_project',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						project_id: args.project_id,
						expected_version: args.expected_version,
						name: args.name,
						icon: args.icon,
						color: args.color,
						pinned: args.pinned,
						archived: args.archived,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (existing.archived_at !== null && args.archived !== false) {
							assertUnarchivedProject(existing)
						}
						if (existing.is_inbox && args.archived === true) {
							throw new ConflictError('Cannot archive the General project')
						}
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						return {
							action: 'update_project',
							project_id: existing.id,
							current_version: existing.version,
							changes: {
								...(args.name !== undefined ? { name: args.name } : {}),
								...(args.icon !== undefined ? { icon: args.icon } : {}),
								...(args.color !== undefined ? { color: args.color } : {}),
								...(args.pinned !== undefined ? { pinned: args.pinned } : {}),
								...(args.archived !== undefined ? { archived: args.archived } : {}),
							},
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							name: existing.name,
							icon: existing.icon,
							color: existing.color,
							pinned_at: existing.pinned_at,
							archived_at: existing.archived_at,
						}
						const project = await services.updateProject(transaction, actor.userId, args.project_id, {
							expected_version: args.expected_version,
							name: args.name,
							icon: args.icon,
							color: args.color,
							pinned: args.pinned,
							archived: args.archived,
						})
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: project.id,
							entityType: 'project',
							entityId: project.id,
							action: 'update_project',
							beforeSnapshot,
							afterSnapshot: {
								name: project.name,
								icon: project.icon,
								color: project.color,
								pinned_at: project.pinned_at,
								archived_at: project.archived_at,
								version: project.version,
							},
						})
						return { project }
					},
				})
			}),
	)

	server.registerTool(
		'delete_project',
		{
			description:
				'Soft-delete a non-General project using optimistic concurrency (expected_version). Never hard deletes. Returns { deleted } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: projects:write.',
			inputSchema: DeleteProjectInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.projectsWrite, async () => {
				const existing = await services.getProject(db, actor.userId, args.project_id)
				assertActorProjectScope(actor, existing.id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'delete_project',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						project_id: args.project_id,
						expected_version: args.expected_version,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (existing.is_inbox) {
							throw new ConflictError('Cannot delete the General project')
						}
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						const impact = services.countProjectDeleteImpact
							? await services.countProjectDeleteImpact(db, existing.id)
							: { affectedTaskCount: 0, affectedNoteCount: 0 }
						return {
							action: 'delete_project',
							project_id: existing.id,
							name: existing.name,
							current_version: existing.version,
							affected_task_count: impact.affectedTaskCount,
							affected_note_count: impact.affectedNoteCount,
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							name: existing.name,
							icon: existing.icon,
							color: existing.color,
							pinned_at: existing.pinned_at,
							archived_at: existing.archived_at,
						}
						const impact = services.countProjectDeleteImpact
							? await services.countProjectDeleteImpact(transaction, existing.id)
							: { affectedTaskCount: 0, affectedNoteCount: 0 }
						const deleted = await services.removeProject(
							transaction,
							actor.userId,
							args.project_id,
							args.expected_version,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: existing.id,
							entityType: 'project',
							entityId: existing.id,
							action: 'delete_project',
							beforeSnapshot,
							afterSnapshot: {
								deleted_at: deleted.deleted_at,
								version: deleted.version,
							},
						})
						return {
							deleted,
							affected_task_count: impact.affectedTaskCount,
							affected_note_count: impact.affectedNoteCount,
						}
					},
				})
			}),
	)
}
