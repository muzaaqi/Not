import { toast } from '@not/ui/components/sonner'
import { useQueryClient } from '@tanstack/react-query'
import { useNavigate } from '@tanstack/react-router'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export function useSignOut() {
	const navigate = useNavigate()
	const queryClient = useQueryClient()
	const authClient = getAuthClient()

	return async function signOut(): Promise<void> {
		try {
			const result = await authClient.signOut()
			const errorStatus =
				result && typeof result === 'object' && 'error' in result && result.error
					? (result.error as { status?: number }).status
					: undefined

			if (result && typeof result === 'object' && 'error' in result && result.error) {
				if (errorStatus === 401) {
					queryClient.clear()
					void navigate({ to: '/login', search: {} })
					return
				}
				toast.error(WEB_STRINGS.errors.signOutFailed)
				return
			}

			queryClient.clear()
			void navigate({ to: '/login', search: {} })
		} catch {
			toast.error(WEB_STRINGS.errors.signOutFailed)
		}
	}
}
