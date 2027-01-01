import type { ActorPermissions } from '../middleware/auth'

export const OAUTH_SCOPES = {
	read: 'not:read',
	write: 'not:write',
} as const

export const RESOURCE_OAUTH_SCOPES = [OAUTH_SCOPES.read, OAUTH_SCOPES.write] as const

export const ALL_OAUTH_SCOPES = ['openid', 'profile', 'offline_access', ...RESOURCE_OAUTH_SCOPES]

export function permissionsFromScopes(scopes: string[]): ActorPermissions {
	const scopeSet = new Set(scopes)
	if (scopeSet.has(OAUTH_SCOPES.write)) {
		return {
			projects: ['read', 'write'],
			tasks: ['read', 'write'],
			notes: ['read', 'write'],
		}
	}
	if (scopeSet.has(OAUTH_SCOPES.read)) {
		return {
			projects: ['read'],
			tasks: ['read'],
			notes: ['read'],
		}
	}
	return {}
}
