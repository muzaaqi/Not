import { describe, expect, it } from 'bun:test'
import { getUserDisplayName, getUserInitial } from '../../src/lib/user-display'

describe('user-display helpers', () => {
	it('prefers trimmed user name, then email, then Account fallback', () => {
		expect(getUserDisplayName({ name: '  Pilot  ', email: 'pilot@example.com' })).toBe('Pilot')
		expect(getUserDisplayName({ name: '   ', email: 'pilot@example.com' })).toBe('pilot@example.com')
		expect(getUserDisplayName({ name: null, email: null })).toBe('Account')
		expect(getUserDisplayName(undefined)).toBe('Account')
	})

	it('extracts uppercase initial with A fallback for blank strings', () => {
		expect(getUserInitial('  pilot')).toBe('P')
		expect(getUserInitial('   ')).toBe('A')
	})
})
