import { z } from 'zod'
import { MAX_EXPECTED_VERSION } from '../../utils/errors'

export { ErrorResponseSchema } from '../../utils/errors'

const NoteTitleSchema = z.string().trim().min(1).max(200)
const NoteBodyMarkdownSchema = z.string().max(200_000)
const ExpectedVersionSchema = z.number().int().min(1).max(MAX_EXPECTED_VERSION)

export const NoteSchema = z.object({
	id: z.uuid(),
	project_id: z.uuid(),
	title: z.string(),
	body_markdown: z.string(),
	pinned_at: z.iso.datetime().nullable(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const ProjectNotesParamsSchema = z.object({
	projectId: z.uuid(),
})

export const NoteParamsSchema = z.object({
	noteId: z.uuid(),
})

export const ListGlobalNotesQuerySchema = z.object({
	include_archived_projects: z.enum(['true', 'false']).optional(),
})

export const CreateNoteBodySchema = z.object({
	title: NoteTitleSchema,
	body_markdown: NoteBodyMarkdownSchema.optional(),
	pinned: z.boolean().optional(),
})

export const UpdateNoteBodySchema = z
	.object({
		expected_version: ExpectedVersionSchema,
		title: NoteTitleSchema.optional(),
		body_markdown: NoteBodyMarkdownSchema.optional(),
		pinned: z.boolean().optional(),
	})
	.refine(
		(payload) =>
			payload.title !== undefined || payload.body_markdown !== undefined || payload.pinned !== undefined,
		{ message: 'At least one field must be provided for update' },
	)

export const MoveNoteBodySchema = z.object({
	expected_version: ExpectedVersionSchema,
	target_project_id: z.uuid(),
})

export const DeleteNoteQuerySchema = z.object({
	expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION),
})

export const DeletedNoteSchema = z.object({
	id: z.uuid(),
	deleted_at: z.iso.datetime(),
	version: z.number().int(),
})

export type Note = z.infer<typeof NoteSchema>
export type ListGlobalNotesQuery = z.infer<typeof ListGlobalNotesQuerySchema>
export type CreateNoteBody = z.infer<typeof CreateNoteBodySchema>
export type UpdateNoteBody = z.infer<typeof UpdateNoteBodySchema>
export type MoveNoteBody = z.infer<typeof MoveNoteBodySchema>
export type DeleteNoteQuery = z.infer<typeof DeleteNoteQuerySchema>
export type DeletedNote = z.infer<typeof DeletedNoteSchema>
