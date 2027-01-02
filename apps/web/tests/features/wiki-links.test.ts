import { describe, expect, it } from 'bun:test'
import {
	isSafeLinkHref,
	MISSING_NOTE_LINK,
	parseNoteLinkHref,
	transformNoteUrl,
	transformWikiLinksToMarkdown,
} from '../../src/features/notes/wiki-links'

describe('wiki-links helpers', () => {
	it('allows only safe link protocols and rejects javascript/data/vbscript and backslash paths', () => {
		expect(isSafeLinkHref('https://example.com')).toBe(true)
		expect(isSafeLinkHref('http://localhost:3000/app')).toBe(true)
		expect(isSafeLinkHref('mailto:pilot@example.com')).toBe(true)
		expect(isSafeLinkHref('#section-1')).toBe(true)
		expect(isSafeLinkHref('/app/active')).toBe(true)

		expect(isSafeLinkHref('javascript:alert(1)')).toBe(false)
		expect(isSafeLinkHref('data:text/html,<script>alert(1)</script>')).toBe(false)
		expect(isSafeLinkHref('vbscript:msgbox(1)')).toBe(false)
		expect(isSafeLinkHref('/\\evil.com')).toBe(false)
		expect(isSafeLinkHref(undefined)).toBe(false)
	})

	it('resolves wiki links case-insensitively outside exact fenced code blocks and inline code', () => {
		const noteId = '33333333-3333-4333-8333-333333333333'
		const notes = [{ id: noteId, title: 'Project Context' }]
		const markdown = [
			'See [[project context]] and [[Missing Note]].',
			'Keep `[[project context]]` literal.',
			'````md',
			'```',
			'[[project context]]',
			'````',
			'After [[project context]]',
		].join('\n')

		const transformed = transformWikiLinksToMarkdown(markdown, notes)
		expect(transformed).toContain(`See [project context](not-note://${noteId})`)
		expect(transformed).toContain(`[Missing Note](${MISSING_NOTE_LINK})`)
		expect(transformed).toContain('`[[project context]]`')
		expect(transformed).toContain('````md\n```\n[[project context]]\n````')
		expect(transformed).toContain(`After [project context](not-note://${noteId})`)
	})

	it('escapes markdown label characters including trailing backslashes', () => {
		const noteId = '44444444-4444-4444-8444-444444444444'
		const notes = [{ id: noteId, title: 'path\\dir' }]
		const transformed = transformWikiLinksToMarkdown('Open [[path\\dir]]', notes)
		expect(transformed).toBe(`Open [path\\\\dir](not-note://${noteId})`)
	})

	it('preserves valid not-note URLs in transformNoteUrl and sanitizes unsafe schemes', () => {
		const noteId = '33333333-3333-4333-8333-333333333333'
		expect(transformNoteUrl(`not-note://${noteId}`)).toBe(`not-note://${noteId}`)
		expect(transformNoteUrl(MISSING_NOTE_LINK)).toBe(MISSING_NOTE_LINK)
		expect(transformNoteUrl('https://example.com')).toBe('https://example.com')
		expect(transformNoteUrl('not-note://not-a-uuid')).toBe('')
		expect(transformNoteUrl('javascript:alert(1)')).toBe('')
	})

	it('extracts valid UUIDs from not-note links only', () => {
		const noteId = '33333333-3333-4333-8333-333333333333'
		expect(parseNoteLinkHref(`not-note://${noteId}`)).toBe(noteId)
		expect(parseNoteLinkHref(MISSING_NOTE_LINK)).toBeNull()
		expect(parseNoteLinkHref('https://example.com')).toBeNull()
		expect(parseNoteLinkHref(undefined)).toBeNull()
	})
})
