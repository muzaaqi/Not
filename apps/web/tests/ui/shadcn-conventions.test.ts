import { describe, expect, it } from 'bun:test'
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join, relative, resolve } from 'node:path'

const WEB_SRC_DIR = resolve(import.meta.dir, '../../src')
const RAW_CONTROL_PATTERN = /<(button|input|select|textarea)\b/g
const BUTTON_OPEN_TAG_PATTERN = /<Button\b[\s\S]*?>/g

function collectSourceFiles(directory: string): string[] {
	const results: string[] = []
	for (const entry of readdirSync(directory)) {
		const fullPath = join(directory, entry)
		const stats = statSync(fullPath)
		if (stats.isDirectory()) {
			results.push(...collectSourceFiles(fullPath))
		} else if (/\.(ts|tsx)$/.test(entry) && entry !== 'routeTree.gen.ts') {
			results.push(fullPath)
		}
	}
	return results
}

describe('web shadcn/@not/ui conventions', () => {
	const sourceFiles = collectSourceFiles(WEB_SRC_DIR)

	it('uses @not/ui primitives instead of raw HTML form and button controls', () => {
		const violations: string[] = []
		for (const filePath of sourceFiles) {
			const content = readFileSync(filePath, 'utf8')
			const matches = content.match(RAW_CONTROL_PATTERN)
			if (matches) {
				violations.push(`${relative(WEB_SRC_DIR, filePath)}: ${matches.join(', ')}`)
			}
		}
		expect(violations).toEqual([])
	})

	it('sets nativeButton={false} on every Button that renders a Link', () => {
		const violations: string[] = []
		for (const filePath of sourceFiles) {
			const content = readFileSync(filePath, 'utf8')
			const buttonTags = content.match(BUTTON_OPEN_TAG_PATTERN) ?? []
			for (const tag of buttonTags) {
				if (tag.includes('render={<Link') && !tag.includes('nativeButton={false}')) {
					violations.push(`${relative(WEB_SRC_DIR, filePath)}: ${tag.replace(/\s+/g, ' ').trim()}`)
				}
			}
		}
		expect(violations).toEqual([])
	})
})
