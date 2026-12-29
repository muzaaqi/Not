import { z } from 'zod'

export { ErrorResponseSchema } from '../../utils/errors'

export const TrashEntityTypeSchema = z.enum(['project', 'task', 'note'])
export const TrashFilterTypeSchema = z.enum(['all', 'project', 'task', 'note'])

export const TrashItemSchema = z.object({
	entity_type: TrashEntityTypeSchema,
	id: z.uuid(),
	project_id: z.uuid(),
	project_name: z.string(),
	title: z.string(),
	deleted_at: z.iso.datetime(),
	version: z.number().int(),
})

export const ListTrashQuerySchema = z.object({
	type: TrashFilterTypeSchema.default('all'),
	limit: z.coerce.number().int().min(1).max(100).default(30),
})

export const ListTrashResponseSchema = z.object({
	items: z.array(TrashItemSchema),
})

export const TrashParamsSchema = z.object({
	entityType: TrashEntityTypeSchema,
	entityId: z.uuid(),
})

export const RestoreTrashResponseSchema = z.object({
	restored: z.literal(true),
	entity_type: TrashEntityTypeSchema,
	id: z.uuid(),
	version: z.number().int(),
})

export type TrashEntityType = z.infer<typeof TrashEntityTypeSchema>
export type TrashItem = z.infer<typeof TrashItemSchema>
export type ListTrashQuery = z.infer<typeof ListTrashQuerySchema>
export type ListTrashResponse = z.infer<typeof ListTrashResponseSchema>
export type RestoreTrashResponse = z.infer<typeof RestoreTrashResponseSchema>
