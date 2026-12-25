import { z } from 'zod'

export const ProjectSchema = z.object({
	id: z.uuid(),
	name: z.string(),
	icon: z.string().nullable(),
	is_inbox: z.boolean(),
	pinned_at: z.iso.datetime().nullable(),
	archived_at: z.iso.datetime().nullable(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const CreateProjectBodySchema = z.object({
	name: z.string().min(1).max(120),
	icon: z.string().min(1).max(32).nullable().optional(),
})

export type Project = z.infer<typeof ProjectSchema>
export type CreateProjectBody = z.infer<typeof CreateProjectBodySchema>
