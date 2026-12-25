import { z } from 'zod'
import { MAX_EXPECTED_VERSION } from '../../utils/errors'
import { CreateNoteBodySchema, NoteSchema } from '../notes/model'

export { ErrorResponseSchema } from '../../utils/errors'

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

export const CreateNoteFromTaskBodySchema = CreateNoteBodySchema

export const NoteFromTaskResultSchema = z.object({
	note: NoteSchema,
	link: TaskNoteLinkSchema,
})

export const LinkParamsSchema = z.object({
	linkId: z.uuid(),
})

export const DeleteLinkQuerySchema = z.object({
	expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION),
})

export const DeletedLinkSchema = z.object({
	id: z.uuid(),
	deleted_at: z.iso.datetime(),
	version: z.number().int(),
})

export type TaskNoteLink = z.infer<typeof TaskNoteLinkSchema>
export type CreateLinkBody = z.infer<typeof CreateLinkBodySchema>
export type CreateNoteFromTaskBody = z.infer<typeof CreateNoteFromTaskBodySchema>
export type NoteFromTaskResult = z.infer<typeof NoteFromTaskResultSchema>
export type DeleteLinkQuery = z.infer<typeof DeleteLinkQuerySchema>
export type DeletedLink = z.infer<typeof DeletedLinkSchema>
