import { toast } from '@not/ui/components/sonner'
import { queryOptions, useMutation, useQueryClient } from '@tanstack/react-query'
import { ApiError, getApiClient, type NotApiClient, unwrapApiResponse } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'

type AgentKeysResponse = NonNullable<Awaited<ReturnType<NotApiClient['agent-keys']['get']>>['data']>
export type AgentKeySummary = AgentKeysResponse['items'][number]
export type AgentKeyScope = AgentKeySummary['scope']

export function agentKeysQueryOptions() {
	return queryOptions({
		queryKey: queryKeys.agentKeys.all,
		queryFn: async (): Promise<AgentKeySummary[]> => {
			const response = await getApiClient()['agent-keys'].get()
			return unwrapApiResponse(response).items
		},
	})
}

export function useCreateAgentKeyMutation() {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (input: {
			name: string
			scope: AgentKeyScope
			project_ids?: string[] | null
			expires_in_days: number
		}) => {
			const response = await getApiClient()['agent-keys'].post(input)
			return unwrapApiResponse(response)
		},
		onSuccess: () => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.agentKeys.all })
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.agentKeys.createError)
		},
	})
}

export function useRevokeAgentKeyMutation() {
	const queryClient = useQueryClient()
	return useMutation({
		mutationFn: async (keyId: string) => {
			const response = await getApiClient()['agent-keys']({ keyId }).delete()
			return unwrapApiResponse(response)
		},
		onSuccess: () => {
			void queryClient.invalidateQueries({ queryKey: queryKeys.agentKeys.all })
			toast.success(WEB_STRINGS.agentKeys.revoked)
		},
		onError: (error) => {
			toast.error(error instanceof ApiError ? error.message : WEB_STRINGS.agentKeys.revokeError)
		},
	})
}
