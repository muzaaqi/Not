import { z } from 'zod'
import { CursorTimestampSchema, PaginationQuerySchema, paginatedResponseSchema } from '../../utils/pagination'

export { ErrorResponseSchema } from '../../utils/errors'

export const AgentActivityActionSchema = z.enum([
	'create_project',
	'update_project',
	'delete_project',
	'create_task',
	'update_task',
	'move_task',
	'duplicate_task',
	'reorder_tasks',
	'delete_task',
	'create_note',
	'update_note',
	'append_to_note',
	'move_note',
	'restore_note_revision',
	'delete_note',
	'link_task_note',
	'unlink_task_note',
])

export const AgentActivityEntitySchema = z.enum(['project', 'task', 'note', 'link'])

export const AgentActivitySchema = z.object({
	id: z.uuid(),
	api_key_id: z.string().nullable(),
	api_key_label: z.string().nullable(),
	project_id: z.uuid(),
	entity_type: AgentActivityEntitySchema,
	entity_id: z.uuid(),
	action: AgentActivityActionSchema,
	before_snapshot: z.record(z.string(), z.unknown()).nullable(),
	after_snapshot: z.record(z.string(), z.unknown()).nullable(),
	reverted_at: z.iso.datetime().nullable(),
	created_at: z.iso.datetime(),
})

export const PaginatedAgentActivitySchema = paginatedResponseSchema(AgentActivitySchema)

export const ListAgentActivityQuerySchema = z.object({
	project_id: z.uuid().optional(),
	...PaginationQuerySchema.shape,
})

export const AgentActivityParamsSchema = z.object({
	activityId: z.uuid(),
})

export const ActivityCursorSchema = z.object({
	created_at: CursorTimestampSchema,
	id: z.uuid(),
})

export type AgentActivityAction = z.infer<typeof AgentActivityActionSchema>
export type AgentActivityEntity = z.infer<typeof AgentActivityEntitySchema>
export type AgentActivity = z.infer<typeof AgentActivitySchema>
export type PaginatedAgentActivity = z.infer<typeof PaginatedAgentActivitySchema>
export type ListAgentActivityQuery = z.infer<typeof ListAgentActivityQuerySchema>
