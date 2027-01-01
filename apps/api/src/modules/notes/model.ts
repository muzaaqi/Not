import { z } from 'zod'
import { CardColorSchema, NullableCardColorInputSchema } from '../../utils/card-color'
import { DeletedRecordSchema, ExpectedVersionQuerySchema, MAX_EXPECTED_VERSION } from '../../utils/errors'
import { PaginationQuerySchema, paginatedResponseSchema } from '../../utils/pagination'

export { ErrorResponseSchema } from '../../utils/errors'

export const NOTE_BODY_PREVIEW_LENGTH = 240
export const MAX_NOTE_BODY_CHARS = 200_000

const NoteTitleSchema = z.string().trim().min(1).max(200)
const NoteBodyMarkdownSchema = z.string().max(MAX_NOTE_BODY_CHARS)
const ExpectedVersionSchema = z.number().int().min(1).max(MAX_EXPECTED_VERSION)

export const NoteSchema = z.object({
	id: z.uuid(),
	project_id: z.uuid(),
	title: z.string(),
	body_markdown: z.string(),
	color: CardColorSchema.nullable(),
	pinned_at: z.iso.datetime().nullable(),
	is_context: z.boolean(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const NoteSummarySchema = z.object({
	id: z.uuid(),
	project_id: z.uuid(),
	title: z.string(),
	body_preview: z.string(),
	color: CardColorSchema.nullable(),
	pinned_at: z.iso.datetime().nullable(),
	is_context: z.boolean(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const PaginatedNoteSummariesSchema = paginatedResponseSchema(NoteSummarySchema)

export const ProjectNotesParamsSchema = z.object({
	projectId: z.uuid(),
})

export const NoteParamsSchema = z.object({
	noteId: z.uuid(),
})

export const ListGlobalNotesQuerySchema = z.object({
	include_archived_projects: z.enum(['true', 'false']).optional(),
	...PaginationQuerySchema.shape,
})

export const ListProjectNotesQuerySchema = PaginationQuerySchema

export const CreateNoteBodySchema = z.object({
	title: NoteTitleSchema,
	body_markdown: NoteBodyMarkdownSchema.optional(),
	color: NullableCardColorInputSchema,
	pinned: z.boolean().optional(),
	is_context: z.boolean().optional(),
})

export const UpdateNoteBodySchema = z
	.object({
		expected_version: ExpectedVersionSchema,
		title: NoteTitleSchema.optional(),
		body_markdown: NoteBodyMarkdownSchema.optional(),
		color: NullableCardColorInputSchema,
		pinned: z.boolean().optional(),
		is_context: z.boolean().optional(),
	})
	.refine(
		(payload) =>
			payload.title !== undefined ||
			payload.body_markdown !== undefined ||
			payload.color !== undefined ||
			payload.pinned !== undefined ||
			payload.is_context !== undefined,
		{ message: 'At least one field must be provided for update' },
	)

export const MoveNoteBodySchema = z.object({
	expected_version: ExpectedVersionSchema,
	target_project_id: z.uuid(),
})

export const AppendNoteBodySchema = z.object({
	expected_version: ExpectedVersionSchema,
	content: z.string().min(1).max(100_000),
	separator: z.string().max(16).optional(),
})

export const DeleteNoteQuerySchema = ExpectedVersionQuerySchema

export const DeletedNoteSchema = DeletedRecordSchema

export const NoteRevisionSummarySchema = z.object({
	id: z.uuid(),
	note_id: z.uuid(),
	revision_number: z.number().int(),
	title: z.string(),
	body_preview: z.string(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
})

export const NoteRevisionSchema = z.object({
	id: z.uuid(),
	note_id: z.uuid(),
	revision_number: z.number().int(),
	title: z.string(),
	body_markdown: z.string(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
})

export const ListNoteRevisionsQuerySchema = PaginationQuerySchema

export const PaginatedNoteRevisionsSchema = paginatedResponseSchema(NoteRevisionSummarySchema)

export const ListNoteRevisionsResponseSchema = PaginatedNoteRevisionsSchema

export const NoteRevisionParamsSchema = z.object({
	noteId: z.uuid(),
	revisionId: z.uuid(),
})

export const RestoreNoteRevisionBodySchema = z.object({
	expected_version: ExpectedVersionSchema,
})

export type Note = z.infer<typeof NoteSchema>
export type NoteSummary = z.infer<typeof NoteSummarySchema>
export type PaginatedNoteSummaries = z.infer<typeof PaginatedNoteSummariesSchema>
export type ListGlobalNotesQuery = z.infer<typeof ListGlobalNotesQuerySchema>
export type ListProjectNotesQuery = z.infer<typeof ListProjectNotesQuerySchema>
export type CreateNoteBody = z.infer<typeof CreateNoteBodySchema>
export type UpdateNoteBody = z.infer<typeof UpdateNoteBodySchema>
export type MoveNoteBody = z.infer<typeof MoveNoteBodySchema>
export type AppendNoteBody = z.infer<typeof AppendNoteBodySchema>
export type DeleteNoteQuery = z.infer<typeof DeleteNoteQuerySchema>
export type DeletedNote = z.infer<typeof DeletedNoteSchema>
export type NoteRevisionSummary = z.infer<typeof NoteRevisionSummarySchema>
export type NoteRevision = z.infer<typeof NoteRevisionSchema>
export type ListNoteRevisionsQuery = z.infer<typeof ListNoteRevisionsQuerySchema>
export type ListNoteRevisionsResponse = z.infer<typeof ListNoteRevisionsResponseSchema>
export type PaginatedNoteRevisions = z.infer<typeof PaginatedNoteRevisionsSchema>
export type RestoreNoteRevisionBody = z.infer<typeof RestoreNoteRevisionBodySchema>
