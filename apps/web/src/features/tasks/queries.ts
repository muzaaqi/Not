import { toast } from '@not/ui/components/sonner'
import { queryOptions, useMutation, useQueryClient } from '@tanstack/react-query'
import type { CardColorValue } from '../../components/card-color-picker'
import {
	ApiError,
	getApiClient,
	isVersionConflictError,
	type NotApiClient,
	unwrapApiResponse,
} from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'

type ProjectTasksResponse = NonNullable<
	Awaited<ReturnType<ReturnType<NotApiClient['projects']>['tasks']['get']>>['data']
>
export type WebTask = ProjectTasksResponse['items'][number]
export type WebTaskStatus = WebTask['status']

const PROJECT_TASKS_PAGE_LIMIT = 100
const MAX_PROJECT_TASK_PAGES = 5

export function projectTasksQueryOptions(projectId: string) {
	return queryOptions({
		queryKey: queryKeys.tasks.byProject(projectId),
		queryFn: async (): Promise<WebTask[]> => {
			const collected: WebTask[] = []
			let cursor: string | undefined
			for (let pageIndex = 0; pageIndex < MAX_PROJECT_TASK_PAGES; pageIndex += 1) {
				const response = await getApiClient()
					.projects({ projectId })
					.tasks.get({
						query: {
							include_subtasks: 'true',
							limit: PROJECT_TASKS_PAGE_LIMIT,
							...(cursor ? { cursor } : {}),
						},
					})
				const page = unwrapApiResponse(response)
				collected.push(...page.items)
				if (!page.next_cursor) {
					break
				}
				cursor = page.next_cursor
			}
			return collected
		},
	})
}

export function taskDetailQueryOptions(taskId: string) {
	return queryOptions({
		queryKey: queryKeys.tasks.detail(taskId),
		queryFn: async (): Promise<WebTask> => {
			const response = await getApiClient().tasks({ taskId }).get()
			return unwrapApiResponse(response)
		},
	})
}

export function taskNotesQueryOptions(taskId: string) {
	return queryOptions({
		queryKey: queryKeys.tasks.notes(taskId),
		queryFn: async () => {
			const response = await getApiClient()
				.tasks({ taskId })
				.notes.get({ query: { limit: 100 } })
			return unwrapApiResponse(response).items
		},
	})
}

export function useCreateTaskMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			title: string
			status?: WebTaskStatus
			parent_id?: string | null
			description?: string
			color?: CardColorValue
		}) => {
			const response = await getApiClient().projects({ projectId }).tasks.post(input)
			return unwrapApiResponse(response)
		},
		onSuccess: () => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.board.createError)
		},
	})
}

export function useUpdateTaskMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			taskId: string
			expected_version: number
			title?: string
			description?: string
			status?: WebTaskStatus
			color?: CardColorValue
			position?: number
			suppressConflictToast?: boolean
			optimisticTasks?: WebTask[]
		}) => {
			const { taskId, suppressConflictToast: _suppress, optimisticTasks: _optimistic, ...body } = input
			const response = await getApiClient().tasks({ taskId }).patch(body)
			return unwrapApiResponse(response)
		},
		onMutate: async (input) => {
			if (!input.optimisticTasks) {
				return { previous: undefined }
			}
			await queryClient.cancelQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			const previous = queryClient.getQueryData<WebTask[]>(queryKeys.tasks.byProject(projectId))
			queryClient.setQueryData(queryKeys.tasks.byProject(projectId), input.optimisticTasks)
			return { previous }
		},
		onSuccess: (updated) => {
			queryClient.setQueryData(queryKeys.tasks.detail(updated.id), updated)
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
		},
		onError: (error, variables, context) => {
			if (context?.previous) {
				queryClient.setQueryData(queryKeys.tasks.byProject(projectId), context.previous)
			}
			if (isVersionConflictError(error)) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
				if (!variables.suppressConflictToast) {
					toast.error(WEB_STRINGS.taskDetail.conflictTitle)
					void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.detail(variables.taskId) })
				}
				return
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.taskDetail.saveError)
		},
	})
}

export function useReorderTasksMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			status: WebTaskStatus
			parent_id: null
			items: Array<{ id: string; expected_version: number }>
			optimisticTasks: WebTask[]
		}) => {
			const response = await getApiClient().projects({ projectId }).tasks.reorder.post({
				status: input.status,
				parent_id: input.parent_id,
				items: input.items,
			})
			return unwrapApiResponse(response)
		},
		onMutate: async (input) => {
			await queryClient.cancelQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			const previous = queryClient.getQueryData<WebTask[]>(queryKeys.tasks.byProject(projectId))
			queryClient.setQueryData(queryKeys.tasks.byProject(projectId), input.optimisticTasks)
			return { previous }
		},
		onError: (error, _input, context) => {
			if (context?.previous) {
				queryClient.setQueryData(queryKeys.tasks.byProject(projectId), context.previous)
			}
			if (isVersionConflictError(error)) {
				toast.error(WEB_STRINGS.board.reorderConflict)
				void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
				return
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.board.reorderError)
		},
		onSettled: () => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
		},
	})
}

export function useDuplicateTaskMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (taskId: string) => {
			const response = await getApiClient().tasks({ taskId }).duplicate.post()
			return unwrapApiResponse(response)
		},
		onSuccess: () => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.board.duplicateError)
		},
	})
}

export function useDeleteTaskMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { taskId: string; expected_version: number }) => {
			const response = await getApiClient()
				.tasks({ taskId: input.taskId })
				.delete(undefined, { query: { expected_version: input.expected_version } })
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			queryClient.removeQueries({ queryKey: queryKeys.tasks.detail(variables.taskId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
		},
		onError: (error, variables) => {
			if (error instanceof ApiError && error.status === 409) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
				void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.detail(variables.taskId) })
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.board.deleteError)
		},
	})
}

export function useCreateNoteFromTaskMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { taskId: string; title: string; body_markdown?: string }) => {
			const response = await getApiClient().tasks({ taskId: input.taskId }).notes.post({
				title: input.title,
				body_markdown: input.body_markdown,
			})
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.notes(variables.taskId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.notes.createError)
		},
	})
}

export function useLinkTaskNoteMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { task_id: string; note_id: string }) => {
			const response = await getApiClient().links.post(input)
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.notes(variables.task_id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.tasks(variables.note_id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.taskDetail.linkError)
		},
	})
}

export function useUnlinkTaskNoteMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			link_id: string
			expected_version: number
			task_id: string
			note_id: string
		}) => {
			const response = await getApiClient()
				.links({ linkId: input.link_id })
				.delete(undefined, { query: { expected_version: input.expected_version } })
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.notes(variables.task_id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.tasks(variables.note_id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
		},
		onError: (error, variables) => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.notes(variables.task_id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.tasks(variables.note_id) })
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.taskDetail.unlinkError)
		},
	})
}
