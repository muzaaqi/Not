import { queryOptions } from '@tanstack/react-query'
import { getApiClient, unwrapApiResponse } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'

export function activeTasksQueryOptions() {
	return queryOptions({
		queryKey: queryKeys.tasks.active,
		queryFn: async () => {
			const response = await getApiClient().tasks.active.get({ query: { limit: 100 } })
			return unwrapApiResponse(response)
		},
	})
}

export function recentNotesQueryOptions() {
	return queryOptions({
		queryKey: queryKeys.notes.recent,
		queryFn: async () => {
			const response = await getApiClient().notes.get({ query: { limit: 100 } })
			return unwrapApiResponse(response)
		},
	})
}
