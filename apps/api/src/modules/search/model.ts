import { z } from 'zod'
import { TaskStatusSchema } from '../tasks/model'

export { ErrorResponseSchema } from '../../utils/errors'

export const SearchTypeSchema = z.enum(['all', 'tasks', 'notes'])

export const SearchQuerySchema = z.object({
	q: z.string().trim().min(1).max(120),
	type: SearchTypeSchema.default('all'),
	project_id: z.uuid().optional(),
	limit: z.coerce.number().int().min(1).max(50).default(20),
})

export const TaskSearchResultSchema = z.object({
	entity_type: z.literal('task'),
	id: z.uuid(),
	project_id: z.uuid(),
	project_name: z.string(),
	project_icon: z.string().nullable(),
	title: z.string(),
	description_preview: z.string(),
	status: TaskStatusSchema,
	version: z.number().int(),
	updated_at: z.iso.datetime(),
	rank: z.number(),
})

export const NoteSearchResultSchema = z.object({
	entity_type: z.literal('note'),
	id: z.uuid(),
	project_id: z.uuid(),
	project_name: z.string(),
	project_icon: z.string().nullable(),
	title: z.string(),
	body_preview: z.string(),
	pinned_at: z.iso.datetime().nullable(),
	version: z.number().int(),
	updated_at: z.iso.datetime(),
	rank: z.number(),
})

export const SearchResultItemSchema = z.discriminatedUnion('entity_type', [
	TaskSearchResultSchema,
	NoteSearchResultSchema,
])

export const SearchResponseSchema = z.object({
	items: z.array(SearchResultItemSchema),
})

export type SearchType = z.infer<typeof SearchTypeSchema>
export type SearchQuery = z.infer<typeof SearchQuerySchema>
export type TaskSearchResult = z.infer<typeof TaskSearchResultSchema>
export type NoteSearchResult = z.infer<typeof NoteSearchResultSchema>
export type SearchResultItem = z.infer<typeof SearchResultItemSchema>
export type SearchResponse = z.infer<typeof SearchResponseSchema>
