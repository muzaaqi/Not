import { describe, expect, it } from 'bun:test'
import { OAUTH_SCOPES, permissionsFromScopes } from '../../src/utils/oauth-scopes'

describe('oauth-scopes', () => {
	it('exports canonical not:read and not:write scope names', () => {
		expect(OAUTH_SCOPES).toEqual({
			read: 'not:read',
			write: 'not:write',
		})
	})

	it('maps not:read to read-only permissions across projects, tasks, and notes', () => {
		expect(permissionsFromScopes(['not:read'])).toEqual({
			projects: ['read'],
			tasks: ['read'],
			notes: ['read'],
		})
	})

	it('maps not:write to read and write permissions across projects, tasks, and notes', () => {
		expect(permissionsFromScopes(['not:write'])).toEqual({
			projects: ['read', 'write'],
			tasks: ['read', 'write'],
			notes: ['read', 'write'],
		})
	})

	it('ignores unknown scopes and returns an empty permission map when none match', () => {
		expect(permissionsFromScopes(['openid', 'profile', 'offline_access'])).toEqual({})
		expect(permissionsFromScopes([])).toEqual({})
	})
})
