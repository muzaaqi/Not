import { z } from 'zod'
import { DeletedRecordSchema, ExpectedVersionQuerySchema } from '../../utils/errors'
import { paginatedResponseSchema } from '../../utils/pagination'
import { NoteSchema, NoteSummarySchema } from '../notes/model'
import { TaskSchema } from '../tasks/model'

export { ErrorResponseSchema } from '../../utils/errors'

export const LinkedNoteSummarySchema = NoteSummarySchema.extend({
	link_id: z.uuid(),
	link_version: z.number().int(),
})

export const PaginatedLinkedNoteSummariesSchema = paginatedResponseSchema(LinkedNoteSummarySchema)

export const LinkedTaskSchema = TaskSchema.extend({
	link_id: z.uuid(),
	link_version: z.number().int(),
})

export const PaginatedLinkedTasksSchema = paginatedResponseSchema(LinkedTaskSchema)

export const TaskNoteLinkSchema = z.object({
	id: z.uuid(),
	project_id: z.uuid(),
	task_id: z.uuid(),
	note_id: z.uuid(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const CreateLinkBodySchema = z.object({
	task_id: z.uuid(),
	note_id: z.uuid(),
})

export const NoteFromTaskResultSchema = z.object({
	note: NoteSchema,
	link: TaskNoteLinkSchema,
})

export const LinkParamsSchema = z.object({
	linkId: z.uuid(),
})

export const DeleteLinkQuerySchema = ExpectedVersionQuerySchema

export const DeletedLinkSchema = DeletedRecordSchema

export type TaskNoteLink = z.infer<typeof TaskNoteLinkSchema>
export type CreateLinkBody = z.infer<typeof CreateLinkBodySchema>
export type NoteFromTaskResult = z.infer<typeof NoteFromTaskResultSchema>
export type DeleteLinkQuery = z.infer<typeof DeleteLinkQuerySchema>
export type DeletedLink = z.infer<typeof DeletedLinkSchema>
export type LinkedNoteSummary = z.infer<typeof LinkedNoteSummarySchema>
export type PaginatedLinkedNoteSummaries = z.infer<typeof PaginatedLinkedNoteSummariesSchema>
export type LinkedTask = z.infer<typeof LinkedTaskSchema>
export type PaginatedLinkedTasks = z.infer<typeof PaginatedLinkedTasksSchema>
