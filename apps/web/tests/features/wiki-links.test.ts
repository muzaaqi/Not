import { describe, expect, it } from 'bun:test'
import {
	isSafeLinkHref,
	parseNoteLinkHref,
	transformWikiLinksToMarkdown,
} from '../../src/features/notes/wiki-links'

describe('wiki-links helpers', () => {
	it('allows only safe link protocols and rejects javascript/data/vbscript URLs', () => {
		expect(isSafeLinkHref('https://example.com')).toBe(true)
		expect(isSafeLinkHref('http://localhost:3000/app')).toBe(true)
		expect(isSafeLinkHref('mailto:pilot@example.com')).toBe(true)
		expect(isSafeLinkHref('#section-1')).toBe(true)
		expect(isSafeLinkHref('/app/active')).toBe(true)

		expect(isSafeLinkHref('javascript:alert(1)')).toBe(false)
		expect(isSafeLinkHref('data:text/html,<script>alert(1)</script>')).toBe(false)
		expect(isSafeLinkHref('vbscript:msgbox(1)')).toBe(false)
		expect(isSafeLinkHref(undefined)).toBe(false)
	})

	it('resolves wiki links case-insensitively outside code blocks and inline code', () => {
		const noteId = '33333333-3333-4333-8333-333333333333'
		const notes = [{ id: noteId, title: 'Project Context' }]
		const markdown = [
			'See [[project context]] and [[Missing Note]].',
			'Keep `[[project context]]` literal.',
			'```md',
			'[[project context]]',
			'```',
		].join('\n')

		const transformed = transformWikiLinksToMarkdown(markdown, notes)
		expect(transformed).toContain(`[project context](not-note://${noteId})`)
		expect(transformed).toContain('[Missing Note](not-note://missing)')
		expect(transformed).toContain('`[[project context]]`')
		expect(transformed).toContain('```md\n[[project context]]\n```')
	})

	it('extracts valid UUIDs from not-note links only', () => {
		const noteId = '33333333-3333-4333-8333-333333333333'
		expect(parseNoteLinkHref(`not-note://${noteId}`)).toBe(noteId)
		expect(parseNoteLinkHref('not-note://missing')).toBeNull()
		expect(parseNoteLinkHref('https://example.com')).toBeNull()
		expect(parseNoteLinkHref(undefined)).toBeNull()
	})
})
