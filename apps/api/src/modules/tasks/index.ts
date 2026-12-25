import { Elysia } from 'elysia'
import { z } from 'zod'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import {
	CreateTaskBodySchema,
	DeletedTaskSchema,
	DeleteTaskQuerySchema,
	ErrorResponseSchema,
	ListActiveTasksQuerySchema,
	ListTasksQuerySchema,
	MoveTaskBodySchema,
	PaginatedActiveTasksSchema,
	PaginatedTasksSchema,
	ProjectTasksParamsSchema,
	ReorderTasksBodySchema,
	TaskParamsSchema,
	TaskSchema,
	UpdateTaskBodySchema,
} from './model'
import { TasksService } from './service'

const TASKS_READ = [{ resource: 'tasks' as const, action: 'read' as const }]
const TASKS_WRITE = [{ resource: 'tasks' as const, action: 'write' as const }]

export const tasksModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia()
		.get(
			'/projects/:projectId/tasks',
			{
				params: ProjectTasksParamsSchema,
				query: ListTasksQuerySchema,
				response: {
					200: PaginatedTasksSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, query, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) =>
						TasksService.list(db, actor.userId, params.projectId, {
							status: query.status,
							parentId: query.parent_id,
							includeSubtasks: query.include_subtasks === 'true',
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: TASKS_READ },
				),
		)
		.get(
			'/tasks/active',
			{
				query: ListActiveTasksQuerySchema,
				response: {
					200: PaginatedActiveTasksSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ query, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) =>
						TasksService.listActive(db, actor.userId, {
							cursor: query.cursor,
							limit: query.limit,
						}),
					{ permissions: TASKS_READ },
				),
		)
		.post(
			'/projects/:projectId/tasks',
			{
				params: ProjectTasksParamsSchema,
				body: CreateTaskBodySchema,
				response: {
					201: TaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request, set }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const task = await TasksService.create(db, actor.userId, params.projectId, body, actor)
						set.status = 201
						return task
					},
					{ permissions: TASKS_WRITE },
				),
		)
		.post(
			'/projects/:projectId/tasks/reorder',
			{
				params: ProjectTasksParamsSchema,
				body: ReorderTasksBodySchema,
				response: {
					200: z.array(TaskSchema),
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => TasksService.reorder(db, actor.userId, params.projectId, body),
					{ permissions: TASKS_WRITE },
				),
		)
		.get(
			'/tasks/:taskId',
			{
				params: TaskParamsSchema,
				response: {
					200: TaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => TasksService.getById(db, actor.userId, params.taskId),
					{ permissions: TASKS_READ },
				),
		)
		.patch(
			'/tasks/:taskId',
			{
				params: TaskParamsSchema,
				body: UpdateTaskBodySchema,
				response: {
					200: TaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => TasksService.update(db, actor.userId, params.taskId, body),
					{ permissions: TASKS_WRITE },
				),
		)
		.delete(
			'/tasks/:taskId',
			{
				params: TaskParamsSchema,
				query: DeleteTaskQuerySchema,
				response: {
					200: DeletedTaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, query, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => TasksService.remove(db, actor.userId, params.taskId, query.expected_version),
					{ permissions: TASKS_WRITE },
				),
		)
		.post(
			'/tasks/:taskId/move',
			{
				params: TaskParamsSchema,
				body: MoveTaskBodySchema,
				response: {
					200: TaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => TasksService.move(db, actor.userId, params.taskId, body),
					{ permissions: TASKS_WRITE },
				),
		)
		.post(
			'/tasks/:taskId/duplicate',
			{
				params: TaskParamsSchema,
				response: {
					201: TaskSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, request, set }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const task = await TasksService.duplicate(db, actor.userId, params.taskId, actor)
						set.status = 201
						return task
					},
					{ permissions: TASKS_WRITE },
				),
		)
