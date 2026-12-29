import { describe, expect, it } from 'bun:test'
import { AppendNoteBodySchema, MAX_NOTE_BODY_CHARS } from '../../src/modules/notes/model'
import { buildAppendedMarkdown } from '../../src/modules/notes/service'

describe('AppendNoteBodySchema', () => {
	it('accepts valid append payload with optional separator', () => {
		const parsed = AppendNoteBodySchema.parse({
			expected_version: 2,
			content: '## Agent update\n\nAdded summary.',
		})
		expect(parsed.expected_version).toBe(2)
		expect(parsed.content).toBe('## Agent update\n\nAdded summary.')
		expect(parsed.separator).toBeUndefined()
	})

	it('rejects empty content or invalid version', () => {
		expect(() => AppendNoteBodySchema.parse({ expected_version: 1, content: '' })).toThrow()
		expect(() => AppendNoteBodySchema.parse({ expected_version: 0, content: 'text' })).toThrow()
	})
})

describe('buildAppendedMarkdown', () => {
	it('omits separator when existing body is empty and uses default double newline otherwise', () => {
		expect(buildAppendedMarkdown('', 'First section')).toBe('First section')
		expect(buildAppendedMarkdown('# Title', 'Second section')).toBe('# Title\n\nSecond section')
		expect(buildAppendedMarkdown('Line 1', 'Line 2', '\n')).toBe('Line 1\nLine 2')
	})

	it('throws UnprocessableError when combined body exceeds MAX_NOTE_BODY_CHARS', () => {
		const nearLimit = 'a'.repeat(MAX_NOTE_BODY_CHARS - 2)
		expect(() => buildAppendedMarkdown(nearLimit, 'extra')).toThrow('exceeds maximum length')
	})
})
