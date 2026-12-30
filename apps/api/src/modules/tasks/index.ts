import { Elysia } from 'elysia'
import { z } from 'zod'
import type { DbProvider } from '../../db/client'
import {
	type AuthProviderOptions,
	assertActorProjectScope,
	PERMISSIONS,
	withAuthenticatedDb,
} from '../../middleware/auth'
import { createRealtimeEvent, safePublishRealtime } from '../../utils/realtime'
import { assertProjectMember } from '../projects/access'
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
					async (db, actor) => {
						await assertProjectMember(db, actor.userId, params.projectId, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						return TasksService.list(db, actor.userId, params.projectId, {
							status: query.status,
							parentId: query.parent_id,
							includeSubtasks: query.include_subtasks === 'true',
							cursor: query.cursor,
							limit: query.limit,
						})
					},
					{ permissions: PERMISSIONS.tasksRead },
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
							allowedProjectIds: actor.allowedProjectIds,
						}),
					{ permissions: PERMISSIONS.tasksRead },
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
						await assertProjectMember(db, actor.userId, params.projectId, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						const task = await TasksService.create(db, actor.userId, params.projectId, body, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'created',
								projectId: task.project_id,
								entityId: task.id,
								version: task.version,
							}),
						)
						set.status = 201
						return task
					},
					{ permissions: PERMISSIONS.tasksWrite },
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
					async (db, actor) => {
						await assertProjectMember(db, actor.userId, params.projectId, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						const reordered = await TasksService.reorder(
							db,
							actor.userId,
							params.projectId,
							body,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'reordered',
								projectId: params.projectId,
								entityId: params.projectId,
							}),
						)
						return reordered
					},
					{ permissions: PERMISSIONS.tasksWrite },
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
					async (db, actor) => {
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						return TasksService.getById(db, actor.userId, params.taskId)
					},
					{ permissions: PERMISSIONS.tasksRead },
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
					async (db, actor) => {
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						const updated = await TasksService.update(
							db,
							actor.userId,
							params.taskId,
							body,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'updated',
								projectId: updated.project_id,
								entityId: updated.id,
								version: updated.version,
							}),
						)
						return updated
					},
					{ permissions: PERMISSIONS.tasksWrite },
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
					async (db, actor) => {
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						const deleted = await TasksService.remove(
							db,
							actor.userId,
							params.taskId,
							query.expected_version,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'deleted',
								projectId: task.projectId,
								entityId: deleted.id,
								version: deleted.version,
							}),
						)
						return deleted
					},
					{ permissions: PERMISSIONS.tasksWrite },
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
					async (db, actor) => {
						const task = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, task.projectId)
						await assertProjectMember(db, actor.userId, body.target_project_id, {
							allowedProjectIds: actor.allowedProjectIds,
						})
						const moved = await TasksService.move(
							db,
							actor.userId,
							params.taskId,
							body,
							actor.allowedProjectIds,
						)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'moved',
								projectId: moved.project_id,
								entityId: moved.id,
								version: moved.version,
							}),
						)
						return moved
					},
					{ permissions: PERMISSIONS.tasksWrite },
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
						const existing = await TasksService.getMemberTask(db, actor.userId, params.taskId)
						assertActorProjectScope(actor, existing.projectId)
						const task = await TasksService.duplicate(db, actor.userId, params.taskId, actor)
						safePublishRealtime(
							options.realtimePublisher,
							actor.userId,
							createRealtimeEvent({
								type: 'task.changed',
								action: 'created',
								projectId: task.project_id,
								entityId: task.id,
								version: task.version,
							}),
						)
						set.status = 201
						return task
					},
					{ permissions: PERMISSIONS.tasksWrite },
				),
		)
