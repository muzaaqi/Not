import { z } from 'zod'
import { MAX_EXPECTED_VERSION } from '../../utils/errors'

export { ErrorResponseSchema } from '../../utils/errors'

const ProjectNameSchema = z.string().trim().min(1).max(120)
const ProjectIconSchema = z.string().trim().min(1).max(32).nullable().optional()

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

export const ProjectParamsSchema = z.object({
	projectId: z.uuid(),
})

export const ListProjectsQuerySchema = z.object({
	include_archived: z.enum(['true', 'false']).optional(),
})

export const CreateProjectBodySchema = z.object({
	name: ProjectNameSchema,
	icon: ProjectIconSchema,
})

export const UpdateProjectBodySchema = z
	.object({
		expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
		name: ProjectNameSchema.optional(),
		icon: ProjectIconSchema,
		pinned: z.boolean().optional(),
		archived: z.boolean().optional(),
	})
	.refine(
		(payload) =>
			payload.name !== undefined ||
			payload.icon !== undefined ||
			payload.pinned !== undefined ||
			payload.archived !== undefined,
		{ message: 'At least one field must be provided for update' },
	)

export const DeleteProjectQuerySchema = z.object({
	expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION),
})

export const DeletedProjectSchema = z.object({
	id: z.uuid(),
	deleted_at: z.iso.datetime(),
	version: z.number().int(),
})

export type Project = z.infer<typeof ProjectSchema>
export type ListProjectsQuery = z.infer<typeof ListProjectsQuerySchema>
export type CreateProjectBody = z.infer<typeof CreateProjectBodySchema>
export type UpdateProjectBody = z.infer<typeof UpdateProjectBodySchema>
export type DeleteProjectQuery = z.infer<typeof DeleteProjectQuerySchema>
export type DeletedProject = z.infer<typeof DeletedProjectSchema>
