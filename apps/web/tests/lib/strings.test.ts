import { describe, expect, it } from 'bun:test'
import { WEB_STRINGS } from '../../src/lib/strings'

const BANNED_BUZZWORDS = [
	/\bai powered\b/i,
	/\bnext generation\b/i,
	/\brevolutionary\b/i,
	/\bseamless\b/i,
	/\bcutting edge\b/i,
	/\bunlock\b/i,
	/\belevate\b/i,
	/\bempower\b/i,
	/\beffortless\b/i,
]

const GENERIC_CTAS = [/\bget started\b/i, /\blearn more\b/i, /\btry now\b/i, /\bexplore\b/i, /\bdiscover\b/i]

function collectStrings(value: unknown, path = 'WEB_STRINGS'): Array<{ path: string; text: string }> {
	if (typeof value === 'string') {
		return [{ path, text: value }]
	}
	if (Array.isArray(value)) {
		return value.flatMap((item, index) => collectStrings(item, `${path}[${index}]`))
	}
	if (typeof value === 'object' && value !== null) {
		return Object.entries(value).flatMap(([key, entry]) => collectStrings(entry, `${path}.${key}`))
	}
	return []
}

describe('WEB_STRINGS antislop copy hygiene', () => {
	const entries = collectStrings(WEB_STRINGS)

	it('contains no em dashes, double hyphens, or ampersands', () => {
		for (const entry of entries) {
			expect(entry.text, entry.path).not.toContain('—')
			expect(entry.text, entry.path).not.toContain('--')
			expect(entry.text, entry.path).not.toContain('&')
		}
	})

	it('contains no banned buzzwords or generic CTAs', () => {
		for (const entry of entries) {
			for (const pattern of BANNED_BUZZWORDS) {
				expect(pattern.test(entry.text), `${entry.path}: ${entry.text}`).toBe(false)
			}
			for (const pattern of GENERIC_CTAS) {
				expect(pattern.test(entry.text), `${entry.path}: ${entry.text}`).toBe(false)
			}
		}
	})
})
