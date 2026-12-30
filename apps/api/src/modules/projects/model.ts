import { z } from 'zod'
import { CardColorSchema, NullableCardColorInputSchema } from '../../utils/card-color'
import { DeletedRecordSchema, ExpectedVersionQuerySchema, MAX_EXPECTED_VERSION } from '../../utils/errors'
import { PaginationQuerySchema, paginatedResponseSchema } from '../../utils/pagination'

export { ErrorResponseSchema } from '../../utils/errors'

const ProjectNameSchema = z.string().trim().min(1).max(120)
const ProjectIconSchema = z.string().trim().min(1).max(32).nullable().optional()

export const ProjectSchema = z.object({
	id: z.uuid(),
	name: z.string(),
	icon: z.string().nullable(),
	color: CardColorSchema.nullable(),
	is_inbox: z.boolean(),
	pinned_at: z.iso.datetime().nullable(),
	archived_at: z.iso.datetime().nullable(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const PaginatedProjectsSchema = paginatedResponseSchema(ProjectSchema)

export const ProjectParamsSchema = z.object({
	projectId: z.uuid(),
})

export const ListProjectsQuerySchema = z.object({
	include_archived: z.enum(['true', 'false']).optional(),
	...PaginationQuerySchema.shape,
})

export const CreateProjectBodySchema = z.object({
	name: ProjectNameSchema,
	icon: ProjectIconSchema,
	color: NullableCardColorInputSchema,
})

export const UpdateProjectBodySchema = z
	.object({
		expected_version: z.number().int().min(1).max(MAX_EXPECTED_VERSION),
		name: ProjectNameSchema.optional(),
		icon: ProjectIconSchema,
		color: NullableCardColorInputSchema,
		pinned: z.boolean().optional(),
		archived: z.boolean().optional(),
	})
	.refine(
		(payload) =>
			payload.name !== undefined ||
			payload.icon !== undefined ||
			payload.color !== undefined ||
			payload.pinned !== undefined ||
			payload.archived !== undefined,
		{ message: 'At least one field must be provided for update' },
	)

export const DeleteProjectQuerySchema = ExpectedVersionQuerySchema

export const DeletedProjectSchema = DeletedRecordSchema

export type Project = z.infer<typeof ProjectSchema>
export type PaginatedProjects = z.infer<typeof PaginatedProjectsSchema>
export type ListProjectsQuery = z.infer<typeof ListProjectsQuerySchema>
export type CreateProjectBody = z.infer<typeof CreateProjectBodySchema>
export type UpdateProjectBody = z.infer<typeof UpdateProjectBodySchema>
export type DeleteProjectQuery = z.infer<typeof DeleteProjectQuerySchema>
export type DeletedProject = z.infer<typeof DeletedProjectSchema>
