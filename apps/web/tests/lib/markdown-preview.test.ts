import { describe, expect, it } from 'bun:test'
import { stripMarkdownPreview } from '../../src/lib/markdown-preview'

describe('stripMarkdownPreview', () => {
	it('strips HTML tags and preserves readable inner text', () => {
		const raw =
			'<p align="center"> <img src="apps/web/public/favicon.svg" alt="Not app icon" width="88" height="88" /> </p> <h1 align="center">Not</h1> <p align="center">A task, note, and project manager built for humans and their AI agents.</p>'
		expect(stripMarkdownPreview(raw)).toBe(
			'Not A task, note, and project manager built for humans and their AI agents.',
		)
	})

	it('strips markdown headings, links, inline code, emphasis, and list markers', () => {
		const raw =
			'# Markdown Renderer Test Suite\nJump directly to [Code Blocks](#code-blocks), [Callouts](#callouts).\n- Inline code with `a -> b` and **bold** or *italic*.'
		expect(stripMarkdownPreview(raw)).toBe(
			'Markdown Renderer Test Suite Jump directly to Code Blocks, Callouts. Inline code with a -> b and bold or italic.',
		)
	})

	it('handles empty and whitespace-only input cleanly', () => {
		expect(stripMarkdownPreview('')).toBe('')
		expect(stripMarkdownPreview('   \n\t  ')).toBe('')
	})
})
