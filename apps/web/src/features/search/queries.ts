import { queryOptions } from '@tanstack/react-query'
import { getApiClient, type NotApiClient, unwrapApiResponse } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'

type SearchResponse = NonNullable<Awaited<ReturnType<NotApiClient['search']['get']>>['data']>
export type SearchResultItem = SearchResponse['items'][number]
export type SearchFilterType = 'all' | 'tasks' | 'notes'

export function globalSearchQueryOptions(params: {
	query: string
	type: SearchFilterType
	projectId?: string
}) {
	const trimmedQuery = params.query.trim().slice(0, 120)
	return queryOptions({
		queryKey: queryKeys.search.query(trimmedQuery, params.type, params.projectId),
		queryFn: async (): Promise<SearchResultItem[]> => {
			if (!trimmedQuery) {
				return []
			}
			const response = await getApiClient().search.get({
				query: {
					q: trimmedQuery,
					type: params.type,
					...(params.projectId ? { project_id: params.projectId } : {}),
					limit: 20,
				},
			})
			return unwrapApiResponse(response).items
		},
		enabled: trimmedQuery.length > 0,
	})
}
