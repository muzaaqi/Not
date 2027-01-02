import { queryOptions } from '@tanstack/react-query'
import { ApiError, getApiClient, unwrapApiResponse, type WebProject } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function isValidProjectId(projectId: string): boolean {
	return UUID_PATTERN.test(projectId)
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

export function projectsListQueryOptions() {
	return queryOptions({
		queryKey: queryKeys.projects.list({ includeArchived: false }),
		queryFn: async (): Promise<WebProject[]> => {
			const response = await getApiClient().projects.get({ query: {} })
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
