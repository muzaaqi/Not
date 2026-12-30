import { z } from 'zod'
import { CardColorSchema, NullableCardColorInputSchema } from '../../utils/card-color'
import {
	DeletedRecordSchema,
	ExpectedVersionQuerySchema,
	MAX_EXPECTED_VERSION,
	MAX_PG_INT,
} from '../../utils/errors'
import { PaginationQuerySchema, paginatedResponseSchema } from '../../utils/pagination'

export { ErrorResponseSchema } from '../../utils/errors'

const TaskTitleSchema = z.string().trim().min(1).max(200)
const TaskDescriptionSchema = z.string().trim().max(10_000)
const ExpectedVersionSchema = z.number().int().min(1).max(MAX_EXPECTED_VERSION)
const PositionSchema = z.number().int().min(0).max(MAX_PG_INT)

export const TaskStatusSchema = z.enum(['todo', 'doing', 'done'])

export const TaskSchema = z.object({
	id: z.uuid(),
	project_id: z.uuid(),
	parent_id: z.uuid().nullable(),
	title: z.string(),
	status: TaskStatusSchema,
	description: z.string(),
	color: CardColorSchema.nullable(),
	position: z.number().int(),
	created_by: z.enum(['human', 'agent']),
	created_by_label: z.string().nullable(),
	created_at: z.iso.datetime(),
	updated_at: z.iso.datetime(),
	version: z.number().int(),
})

export const ActiveTaskSchema = TaskSchema.extend({
	project_name: z.string(),
	project_icon: z.string().nullable(),
})

export const PaginatedTasksSchema = paginatedResponseSchema(TaskSchema)
export const PaginatedActiveTasksSchema = paginatedResponseSchema(ActiveTaskSchema)

export const ProjectTasksParamsSchema = z.object({
	projectId: z.uuid(),
})

export const TaskParamsSchema = z.object({
	taskId: z.uuid(),
})

export const ListTasksQuerySchema = z.object({
	status: TaskStatusSchema.optional(),
	parent_id: z.uuid().optional(),
	include_subtasks: z.enum(['true', 'false']).optional(),
	...PaginationQuerySchema.shape,
})

export const ListActiveTasksQuerySchema = PaginationQuerySchema

export const CreateTaskBodySchema = z.object({
	title: TaskTitleSchema,
	description: TaskDescriptionSchema.optional(),
	status: TaskStatusSchema.optional(),
	color: NullableCardColorInputSchema,
	parent_id: z.uuid().nullable().optional(),
	position: PositionSchema.optional(),
})

export const UpdateTaskBodySchema = z
	.object({
		expected_version: ExpectedVersionSchema,
		title: TaskTitleSchema.optional(),
		description: z.string().max(10_000).optional(),
		status: TaskStatusSchema.optional(),
		color: NullableCardColorInputSchema,
		position: PositionSchema.optional(),
	})
	.refine(
		(payload) =>
			payload.title !== undefined ||
			payload.description !== undefined ||
			payload.status !== undefined ||
			payload.color !== undefined ||
			payload.position !== undefined,
		{ message: 'At least one field must be provided for update' },
	)

export const MoveTaskBodySchema = z.object({
	expected_version: ExpectedVersionSchema,
	target_project_id: z.uuid(),
	status: TaskStatusSchema.optional(),
	position: PositionSchema.optional(),
})

export const ReorderTasksBodySchema = z
	.object({
		status: TaskStatusSchema,
		parent_id: z.uuid().nullable().optional(),
		items: z
			.array(
				z.object({
					id: z.uuid(),
					expected_version: ExpectedVersionSchema,
				}),
			)
			.min(1)
			.max(200),
	})
	.refine((payload) => new Set(payload.items.map((item) => item.id)).size === payload.items.length, {
		message: 'Reorder items must not contain duplicate task IDs',
	})

export const DeleteTaskQuerySchema = ExpectedVersionQuerySchema

export const DeletedTaskSchema = DeletedRecordSchema

export type TaskStatus = z.infer<typeof TaskStatusSchema>
export type Task = z.infer<typeof TaskSchema>
export type ActiveTask = z.infer<typeof ActiveTaskSchema>
export type PaginatedTasks = z.infer<typeof PaginatedTasksSchema>
export type PaginatedActiveTasks = z.infer<typeof PaginatedActiveTasksSchema>
export type ListTasksQuery = z.infer<typeof ListTasksQuerySchema>
export type ListActiveTasksQuery = z.infer<typeof ListActiveTasksQuerySchema>
export type CreateTaskBody = z.infer<typeof CreateTaskBodySchema>
export type UpdateTaskBody = z.infer<typeof UpdateTaskBodySchema>
export type MoveTaskBody = z.infer<typeof MoveTaskBodySchema>
export type ReorderTasksBody = z.infer<typeof ReorderTasksBodySchema>
export type DeleteTaskQuery = z.infer<typeof DeleteTaskQuerySchema>
export type DeletedTask = z.infer<typeof DeletedTaskSchema>
