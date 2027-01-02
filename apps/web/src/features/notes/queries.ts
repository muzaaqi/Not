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

type ProjectNotesResponse = NonNullable<
	Awaited<ReturnType<ReturnType<NotApiClient['projects']>['notes']['get']>>['data']
>
export type WebNoteSummary = ProjectNotesResponse['items'][number]
export type WebNote = NonNullable<Awaited<ReturnType<ReturnType<NotApiClient['notes']>['get']>>['data']>

function sortNotesForList(notes: readonly WebNoteSummary[]): WebNoteSummary[] {
	return [...notes].sort((first, second) => {
		if (first.is_context !== second.is_context) {
			return first.is_context ? -1 : 1
		}
		const firstPinned = first.pinned_at !== null
		const secondPinned = second.pinned_at !== null
		if (firstPinned !== secondPinned) {
			return firstPinned ? -1 : 1
		}
		return second.updated_at.localeCompare(first.updated_at)
	})
}

export function projectNotesQueryOptions(projectId: string) {
	return queryOptions({
		queryKey: queryKeys.notes.byProject(projectId),
		queryFn: async (): Promise<WebNoteSummary[]> => {
			const response = await getApiClient()
				.projects({ projectId })
				.notes.get({ query: { limit: 100 } })
			return sortNotesForList(unwrapApiResponse(response).items)
		},
	})
}

export function noteDetailQueryOptions(noteId: string) {
	return queryOptions({
		queryKey: queryKeys.notes.detail(noteId),
		queryFn: async (): Promise<WebNote> => {
			const response = await getApiClient().notes({ noteId }).get()
			return unwrapApiResponse(response)
		},
	})
}

export function noteRevisionsQueryOptions(noteId: string) {
	return queryOptions({
		queryKey: queryKeys.notes.revisions(noteId),
		queryFn: async () => {
			const response = await getApiClient()
				.notes({ noteId })
				.revisions.get({ query: { limit: 50 } })
			return unwrapApiResponse(response).items
		},
	})
}

export function noteRevisionDetailQueryOptions(noteId: string, revisionId: string) {
	return queryOptions({
		queryKey: queryKeys.notes.revisionDetail(noteId, revisionId),
		queryFn: async () => {
			const response = await getApiClient().notes({ noteId }).revisions({ revisionId }).get()
			return unwrapApiResponse(response)
		},
	})
}

export function noteTasksQueryOptions(noteId: string) {
	return queryOptions({
		queryKey: queryKeys.notes.tasks(noteId),
		queryFn: async () => {
			const response = await getApiClient()
				.notes({ noteId })
				.tasks.get({ query: { limit: 100 } })
			return unwrapApiResponse(response).items
		},
	})
}

export function useCreateNoteMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			title: string
			body_markdown?: string
			color?: CardColorValue
			pinned?: boolean
			is_context?: boolean
		}) => {
			const response = await getApiClient().projects({ projectId }).notes.post(input)
			return unwrapApiResponse(response)
		},
		onSuccess: (created) => {
			queryClient.setQueryData(queryKeys.notes.detail(created.id), created)
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.notes.createError)
		},
	})
}

export function useUpdateNoteMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			noteId: string
			expected_version: number
			title?: string
			body_markdown?: string
			color?: CardColorValue
			pinned?: boolean
			is_context?: boolean
			suppressConflictToast?: boolean
		}) => {
			const { noteId, suppressConflictToast: _suppress, ...body } = input
			const response = await getApiClient().notes({ noteId }).patch(body)
			return unwrapApiResponse(response)
		},
		onSuccess: (updated, variables) => {
			queryClient.setQueryData(queryKeys.notes.detail(updated.id), updated)
			if (variables.is_context === true) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.all })
			} else {
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.revisions(updated.id) })
			}
		},
		onError: (error, variables) => {
			if (isVersionConflictError(error)) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
				if (!variables.suppressConflictToast) {
					toast.error(WEB_STRINGS.notes.conflictTitle)
					void queryClient.invalidateQueries({ queryKey: queryKeys.notes.detail(variables.noteId) })
				}
				return
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.notes.saveError)
		},
	})
}

export function useDeleteNoteMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { noteId: string; expected_version: number }) => {
			const response = await getApiClient()
				.notes({ noteId: input.noteId })
				.delete(undefined, { query: { expected_version: input.expected_version } })
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			queryClient.removeQueries({ queryKey: queryKeys.notes.detail(variables.noteId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
		},
		onError: (error, variables) => {
			if (error instanceof ApiError && error.status === 409) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
				void queryClient.invalidateQueries({ queryKey: queryKeys.notes.detail(variables.noteId) })
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.notes.deleteError)
		},
	})
}

export function useRestoreNoteRevisionMutation(projectId: string) {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { noteId: string; revisionId: string; expected_version: number }) => {
			const response = await getApiClient()
				.notes({ noteId: input.noteId })
				.revisions({ revisionId: input.revisionId })
				.restore.post({ expected_version: input.expected_version })
			return unwrapApiResponse(response)
		},
		onSuccess: (restored) => {
			queryClient.setQueryData(queryKeys.notes.detail(restored.id), restored)
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.byProject(projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.revisions(restored.id) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
			toast.success(WEB_STRINGS.notes.restoreSuccess)
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.notes.restoreError)
		},
	})
}
