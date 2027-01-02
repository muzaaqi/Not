import { queryOptions } from '@tanstack/react-query'
import { getApiClient, unwrapApiResponse, type WebProject } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'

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
			const response = await getApiClient().projects({ projectId }).get()
			return unwrapApiResponse(response)
		},
	})
}
