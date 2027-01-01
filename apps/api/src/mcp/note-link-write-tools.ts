import type { McpServer } from '@modelcontextprotocol/server'
import { z } from 'zod'
import type { Db } from '../db/client'
import { type ActorContext, assertActorProjectScope, PERMISSIONS } from '../middleware/auth'
import { MAX_NOTE_BODY_CHARS } from '../modules/notes/model'
import { NullableCardColorInputSchema } from '../utils/card-color'
import { ConflictError, MAX_EXPECTED_VERSION, versionConflictError } from '../utils/errors'
import {
	assertUnarchivedProject,
	executeIdempotentWrite,
	type McpWriteServices,
	runWriteTool,
	toBoundedNoteOutput,
} from './write-tools'

const IdempotencyKeySchema = z.string().trim().min(1).max(128).optional()

const UpdateNoteInputSchema = z.object({
	note_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	title: z.string().trim().min(1).max(200).optional(),
	body_markdown: z.string().max(MAX_NOTE_BODY_CHARS).optional(),
	color: NullableCardColorInputSchema,
	pinned: z.boolean().optional(),
	is_context: z.boolean().optional(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const MoveNoteInputSchema = z.object({
	note_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	target_project_id: z.uuid(),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const RestoreNoteRevisionInputSchema = z.object({
	note_id: z.uuid(),
	revision_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const DeleteNoteInputSchema = z.object({
	note_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

const UnlinkTaskNoteInputSchema = z.object({
	link_id: z.uuid(),
	expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
	idempotency_key: IdempotencyKeySchema,
	dry_run: z.boolean().optional(),
})

export function registerNoteAndLinkWriteTools(
	server: McpServer,
	db: Db,
	actor: ActorContext,
	services: McpWriteServices,
): void {
	server.registerTool(
		'update_note',
		{
			description:
				'Update a note using optimistic concurrency (expected_version). Title max 200 chars, body max 200000 chars. Returns bounded { note } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: notes:write.',
			inputSchema: UpdateNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				if (
					args.title === undefined &&
					args.body_markdown === undefined &&
					args.color === undefined &&
					args.pinned === undefined &&
					args.is_context === undefined
				) {
					throw new ConflictError('At least one field must be provided for update')
				}
				const existing = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'update_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						note_id: args.note_id,
						expected_version: args.expected_version,
						title: args.title,
						body_markdown: args.body_markdown,
						color: args.color,
						pinned: args.pinned,
						is_context: args.is_context,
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
							action: 'update_note',
							note_id: existing.id,
							current_version: existing.version,
							changes: {
								...(args.title !== undefined ? { title: args.title } : {}),
								...(args.body_markdown !== undefined ? { body_length: args.body_markdown.length } : {}),
								...(args.color !== undefined ? { color: args.color } : {}),
								...(args.pinned !== undefined ? { pinned: args.pinned } : {}),
								...(args.is_context !== undefined ? { is_context: args.is_context } : {}),
							},
						}
					},
					execute: async (transaction) => {
						const previousContextNote =
							args.is_context === true
								? await services.getProjectContextNote(transaction, actor.userId, existing.project_id)
								: null
						const beforeSnapshot = {
							title: existing.title,
							body_markdown: existing.body_markdown,
							color: existing.color,
							pinned_at: existing.pinned_at,
							is_context: existing.is_context,
							...(previousContextNote && previousContextNote.id !== existing.id
								? { previous_context_note_id: previousContextNote.id }
								: {}),
						}
						const updated = await services.updateNote(
							transaction,
							actor.userId,
							args.note_id,
							{
								expected_version: args.expected_version,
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
							projectId: updated.project_id,
							entityType: 'note',
							entityId: updated.id,
							action: 'update_note',
							beforeSnapshot,
							afterSnapshot: {
								title: updated.title,
								color: updated.color,
								pinned_at: updated.pinned_at,
								is_context: updated.is_context,
								version: updated.version,
							},
						})
						return { note: toBoundedNoteOutput(updated) }
					},
				})
			}),
	)

	server.registerTool(
		'move_note',
		{
			description:
				'Move a note to another project using optimistic concurrency (expected_version). Soft-deletes existing links. Returns bounded { note } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: notes:write.',
			inputSchema: MoveNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				const existing = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, existing.project_id)
				assertActorProjectScope(actor, args.target_project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'move_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						note_id: args.note_id,
						expected_version: args.expected_version,
						target_project_id: args.target_project_id,
					},
					dryRun: args.dry_run,
					services,
					validateDryRun: async () => {
						if (args.target_project_id === existing.project_id) {
							throw new ConflictError('Note is already in the target project')
						}
						const sourceProject = await services.getProject(db, actor.userId, existing.project_id)
						assertUnarchivedProject(sourceProject)
						const targetProject = await services.getProject(db, actor.userId, args.target_project_id)
						assertUnarchivedProject(targetProject)
						if (existing.version !== args.expected_version) {
							throw versionConflictError(existing.version)
						}
						return {
							action: 'move_note',
							note_id: existing.id,
							source_project_id: existing.project_id,
							target_project_id: args.target_project_id,
							current_version: existing.version,
						}
					},
					execute: async (transaction) => {
						const moved = await services.moveNote(
							transaction,
							actor.userId,
							args.note_id,
							{
								expected_version: args.expected_version,
								target_project_id: args.target_project_id,
							},
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: moved.project_id,
							entityType: 'note',
							entityId: moved.id,
							action: 'move_note',
							beforeSnapshot: {
								project_id: existing.project_id,
							},
							afterSnapshot: {
								project_id: moved.project_id,
								version: moved.version,
							},
						})
						return { note: toBoundedNoteOutput(moved) }
					},
				})
			}),
	)

	server.registerTool(
		'restore_note_revision',
		{
			description:
				'Restore a note to a previous revision snapshot using optimistic concurrency (expected_version). Returns bounded { note } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: notes:write.',
			inputSchema: RestoreNoteRevisionInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				const existing = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'restore_note_revision',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						note_id: args.note_id,
						revision_id: args.revision_id,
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
						const revision = await services.getNoteRevision(db, actor.userId, args.note_id, args.revision_id)
						return {
							action: 'restore_note_revision',
							note_id: existing.id,
							revision_id: revision.id,
							revision_number: revision.revision_number,
							current_version: existing.version,
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							title: existing.title,
							body_markdown: existing.body_markdown,
						}
						const restored = await services.restoreNoteRevision(
							transaction,
							actor.userId,
							args.note_id,
							args.revision_id,
							args.expected_version,
							actor,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: restored.project_id,
							entityType: 'note',
							entityId: restored.id,
							action: 'restore_note_revision',
							beforeSnapshot,
							afterSnapshot: {
								title: restored.title,
								restored_revision_id: args.revision_id,
								version: restored.version,
							},
						})
						return { note: toBoundedNoteOutput(restored) }
					},
				})
			}),
	)

	server.registerTool(
		'delete_note',
		{
			description:
				'Soft-delete a note using optimistic concurrency (expected_version). Never hard deletes. Returns { deleted } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scope: notes:write.',
			inputSchema: DeleteNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.notesWrite, async () => {
				const existing = await services.getNote(db, actor.userId, args.note_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'delete_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						note_id: args.note_id,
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
						const impact = await services.countNoteDeleteImpact(
							db,
							actor.userId,
							existing.id,
							actor.allowedProjectIds,
						)
						return {
							action: 'delete_note',
							note_id: existing.id,
							title: existing.title,
							current_version: existing.version,
							affected_link_count: impact.affectedLinkCount,
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							title: existing.title,
							color: existing.color,
							pinned_at: existing.pinned_at,
							is_context: existing.is_context,
						}
						const impact = await services.countNoteDeleteImpact(
							transaction,
							actor.userId,
							existing.id,
							actor.allowedProjectIds,
						)
						const deleted = await services.removeNote(
							transaction,
							actor.userId,
							args.note_id,
							args.expected_version,
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: existing.project_id,
							entityType: 'note',
							entityId: existing.id,
							action: 'delete_note',
							beforeSnapshot,
							afterSnapshot: {
								deleted_at: deleted.deleted_at,
								version: deleted.version,
							},
						})
						return { deleted, affected_link_count: impact.affectedLinkCount }
					},
				})
			}),
	)

	server.registerTool(
		'unlink_task_note',
		{
			description:
				'Soft-delete a link between a task and a note using optimistic concurrency (expected_version). Never hard deletes. Returns { deleted } or { dry_run, valid, preview }. Supports dry_run and idempotency_key. Requires scopes: tasks:write, notes:write.',
			inputSchema: UnlinkTaskNoteInputSchema,
		},
		(args) =>
			runWriteTool(actor, PERMISSIONS.linksWrite, async () => {
				const existing = await services.getLink(db, actor.userId, args.link_id)
				assertActorProjectScope(actor, existing.project_id)
				return executeIdempotentWrite({
					db,
					actor,
					toolName: 'unlink_task_note',
					idempotencyKey: args.idempotency_key,
					requestPayload: {
						link_id: args.link_id,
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
						return {
							action: 'unlink_task_note',
							link_id: existing.id,
							task_id: existing.task_id,
							note_id: existing.note_id,
							current_version: existing.version,
						}
					},
					execute: async (transaction) => {
						const beforeSnapshot = {
							task_id: existing.task_id,
							note_id: existing.note_id,
							version: existing.version,
						}
						const deleted = await services.removeLink(
							transaction,
							actor.userId,
							args.link_id,
							args.expected_version,
							actor.allowedProjectIds,
						)
						await services.recordActivity(transaction, {
							userId: actor.userId,
							apiKeyId: actor.apiKeyId,
							apiKeyLabel: actor.label,
							projectId: existing.project_id,
							entityType: 'link',
							entityId: existing.id,
							action: 'unlink_task_note',
							beforeSnapshot,
							afterSnapshot: {
								deleted_at: deleted.deleted_at,
								version: deleted.version,
							},
						})
						return { deleted }
					},
				})
			}),
	)
}
