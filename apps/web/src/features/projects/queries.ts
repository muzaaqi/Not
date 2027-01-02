import { toast } from '@not/ui/components/sonner'
import { queryOptions, useMutation, useQueryClient } from '@tanstack/react-query'
import type { CardColorValue } from '../../components/card-color-picker'
import {
	ApiError,
	getApiClient,
	isVersionConflictError,
	unwrapApiResponse,
	type WebProject,
} from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'
import { isValidUuid } from '../../lib/validation'

export function isValidProjectId(projectId: string): boolean {
	return isValidUuid(projectId)
}

export function sortProjectsForSidebar(projects: readonly WebProject[]): WebProject[] {
	return [...projects].sort((first, second) => {
		if (first.is_inbox !== second.is_inbox) {
			return first.is_inbox ? -1 : 1
		}
		const firstPinned = first.pinned_at !== null
		const secondPinned = second.pinned_at !== null
		if (firstPinned !== secondPinned) {
			return firstPinned ? -1 : 1
		}
		return first.name.localeCompare(second.name)
	})
}

export function projectsListQueryOptions(options?: { includeArchived?: boolean }) {
	const includeArchived = options?.includeArchived ?? false
	return queryOptions({
		queryKey: queryKeys.projects.list({ includeArchived }),
		queryFn: async (): Promise<WebProject[]> => {
			const response = await getApiClient().projects.get({
				query: {
					limit: 100,
					...(includeArchived ? { include_archived: 'true' } : {}),
				},
			})
			const data = unwrapApiResponse(response)
			return sortProjectsForSidebar(data.items)
		},
	})
}

export function projectDetailQueryOptions(projectId: string) {
	return queryOptions({
		queryKey: queryKeys.projects.detail(projectId),
		queryFn: async (): Promise<WebProject> => {
			if (!isValidProjectId(projectId)) {
				throw new ApiError(404, WEB_STRINGS.project.notFoundTitle)
			}
			const response = await getApiClient().projects({ projectId }).get()
			return unwrapApiResponse(response)
		},
	})
}

export function useCreateProjectMutation() {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { name: string; icon?: string | null; color?: CardColorValue }) => {
			const response = await getApiClient().projects.post(input)
			return unwrapApiResponse(response)
		},
		onSuccess: (created) => {
			queryClient.setQueryData(queryKeys.projects.detail(created.id), created)
			void queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
			toast.success(WEB_STRINGS.projectsManage.created)
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.projectsManage.createError)
		},
	})
}

export function useUpdateProjectMutation() {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			projectId: string
			expected_version: number
			name?: string
			icon?: string | null
			color?: CardColorValue
			pinned?: boolean
			archived?: boolean
			suppressConflictToast?: boolean
		}) => {
			const { projectId, suppressConflictToast: _suppress, ...body } = input
			const response = await getApiClient().projects({ projectId }).patch(body)
			return unwrapApiResponse(response)
		},
		onSuccess: (updated) => {
			queryClient.setQueryData(queryKeys.projects.detail(updated.id), updated)
			void queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
		},
		onError: (error, variables) => {
			if (isVersionConflictError(error)) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
				if (!variables.suppressConflictToast) {
					toast.error(WEB_STRINGS.projectsManage.conflictTitle)
					void queryClient.invalidateQueries({
						queryKey: queryKeys.projects.detail(variables.projectId),
					})
				}
				return
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.projectsManage.updateError)
		},
	})
}

export function useDeleteProjectMutation() {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: { projectId: string; expected_version: number }) => {
			const response = await getApiClient()
				.projects({ projectId: input.projectId })
				.delete(undefined, { query: { expected_version: input.expected_version } })
			return unwrapApiResponse(response)
		},
		onSuccess: (_data, variables) => {
			queryClient.removeQueries({ queryKey: queryKeys.projects.detail(variables.projectId) })
			void queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
			void queryClient.invalidateQueries({ queryKey: queryKeys.tasks.active })
			void queryClient.invalidateQueries({ queryKey: queryKeys.notes.recent })
			toast.success(WEB_STRINGS.projectsManage.deleted)
		},
		onError: (error, variables) => {
			if (error instanceof ApiError && error.status === 409) {
				void queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
				void queryClient.invalidateQueries({
					queryKey: queryKeys.projects.detail(variables.projectId),
				})
				toast.error(WEB_STRINGS.projectsManage.conflictTitle)
				return
			}
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.projectsManage.deleteError)
		},
	})
}
