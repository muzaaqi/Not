import { WEB_STRINGS } from './strings'

type SessionUserLike =
	| {
			name?: string | null
			email?: string | null
	  }
	| null
	| undefined

export function getUserDisplayName(user: SessionUserLike): string {
	const trimmedName = user?.name?.trim()
	if (trimmedName) {
		return trimmedName
	}
	const trimmedEmail = user?.email?.trim()
	if (trimmedEmail) {
		return trimmedEmail
	}
	return WEB_STRINGS.sidebar.userFallback
}

export function getUserInitial(displayName: string): string {
	return displayName.trim().charAt(0).toUpperCase() || 'A'
}
