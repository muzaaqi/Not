import { z } from 'zod'

/** Wire format of a project. JSON is snake_case (AGENTS.md rule 5). */
export const ProjectSchema = z.object({
	id: z.uuid(),
	name: z.string(),
	icon: z.string().nullable(),
	is_inbox: z.boolean(),
	archived_at: z.iso.datetime().nullable(),
	created_by: z.enum(['human', 'agent']),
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
