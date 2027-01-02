import { useQueryClient } from '@tanstack/react-query'
import { useNavigate } from '@tanstack/react-router'
import { getAuthClient } from '../lib/auth-client'

export function useSignOut() {
	const navigate = useNavigate()
	const queryClient = useQueryClient()
	const authClient = getAuthClient()

	return async function signOut(): Promise<void> {
		await authClient.signOut({
			fetchOptions: {
				onSuccess: () => {
					queryClient.clear()
					void navigate({ to: '/login', search: {} })
				},
			},
		})
	}
}
