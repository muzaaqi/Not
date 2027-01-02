import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const GLOBALS_CSS_PATH = resolve(import.meta.dir, '../../../../packages/ui/src/styles/globals.css')

describe('Not design tokens in globals.css', () => {
	const css = readFileSync(GLOBALS_CSS_PATH, 'utf8')

	it('defines Not Slate blue primary and radius tokens', () => {
		expect(css).toContain('--primary: oklch(0.467 0.09 259);')
		expect(css).toContain('--radius: 0.875rem;')
	})

	it('defines Not extension tokens for tiles, status, and agent accent', () => {
		for (const token of [
			'--primary-soft:',
			'--primary-soft-foreground:',
			'--tile-1:',
			'--tile-2:',
			'--tile-3:',
			'--tile-foreground:',
			'--success:',
			'--success-soft:',
			'--warning:',
			'--warning-soft:',
			'--rose-soft:',
			'--rose-soft-foreground:',
			'--agent:',
			'--agent-soft:',
			'--agent-soft-foreground:',
		]) {
			expect(css).toContain(token)
		}
	})

	it('maps Not extension tokens in @theme inline', () => {
		expect(css).toContain('--color-agent: var(--agent);')
		expect(css).toContain('--color-agent-soft: var(--agent-soft);')
		expect(css).toContain('--color-tile-1: var(--tile-1);')
		expect(css).toContain('--color-rose-soft: var(--rose-soft);')
	})

	it('sets base interactive cursor affordances and reduced motion guard', () => {
		expect(css).toContain('cursor: pointer;')
		expect(css).toContain('cursor: not-allowed;')
		expect(css).toContain('prefers-reduced-motion: reduce')
	})
})
