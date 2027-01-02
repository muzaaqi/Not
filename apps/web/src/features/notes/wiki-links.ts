import { defaultUrlTransform } from 'react-markdown'
import { isValidUuid } from '../../lib/validation'

const NOTE_LINK_PREFIX = 'not-note://'
export const MISSING_NOTE_LINK = `${NOTE_LINK_PREFIX}missing`
const SAFE_PROTOCOLS = new Set(['http:', 'https:', 'mailto:'])

export function isSafeLinkHref(href: string | undefined): boolean {
	if (!href) {
		return false
	}
	const trimmed = href.trim()
	if (!trimmed) {
		return false
	}
	if (
		trimmed.startsWith('#') ||
		(trimmed.startsWith('/') && !trimmed.startsWith('//') && !trimmed.startsWith('/\\'))
	) {
		return true
	}
	try {
		const parsed = new URL(trimmed)
		return SAFE_PROTOCOLS.has(parsed.protocol)
	} catch {
		return false
	}
}

export function parseNoteLinkHref(href: string | undefined): string | null {
	if (!href?.startsWith(NOTE_LINK_PREFIX)) {
		return null
	}
	const candidate = href.slice(NOTE_LINK_PREFIX.length)
	return isValidUuid(candidate) ? candidate : null
}

export function transformNoteUrl(url: string): string {
	const trimmed = url.trim()
	if (trimmed === MISSING_NOTE_LINK) {
		return MISSING_NOTE_LINK
	}
	if (parseNoteLinkHref(trimmed)) {
		return trimmed
	}
	return defaultUrlTransform(trimmed)
}

function escapeMarkdownLabel(label: string): string {
	return label.replace(/([\\[\]])/g, '\\$1')
}

function replaceWikiLinksInText(text: string, noteIdsByTitle: ReadonlyMap<string, string>): string {
	const segments = text.split(/(`[^`]*`)/g)
	return segments
		.map((segment, index) => {
			if (index % 2 === 1) {
				return segment
			}
			return segment.replace(/\[\[([^\]]+)\]\]/g, (_match, rawTitle: string) => {
				const trimmedTitle = rawTitle.trim()
				if (!trimmedTitle) {
					return _match
				}
				const safeLabel = escapeMarkdownLabel(trimmedTitle)
				const targetId = noteIdsByTitle.get(trimmedTitle.toLowerCase())
				return targetId
					? `[${safeLabel}](${NOTE_LINK_PREFIX}${targetId})`
					: `[${safeLabel}](${MISSING_NOTE_LINK})`
			})
		})
		.join('')
}

function matchFenceMarker(line: string): { char: string; length: number } | null {
	const match = line.match(/^\s*(`{3,}|~{3,})/)
	if (!match?.[1]) {
		return null
	}
	return { char: match[1][0] ?? '`', length: match[1].length }
}

export function transformWikiLinksToMarkdown(
	markdown: string,
	notes: readonly { id: string; title: string }[],
): string {
	const noteIdsByTitle = new Map<string, string>()
	for (const note of notes) {
		noteIdsByTitle.set(note.title.trim().toLowerCase(), note.id)
	}

	const lines = markdown.split('\n')
	let openFence: { char: string; length: number } | null = null
	const result: string[] = []

	for (const line of lines) {
		const fence = matchFenceMarker(line)
		if (fence) {
			if (!openFence) {
				openFence = fence
			} else if (fence.char === openFence.char && fence.length >= openFence.length) {
				openFence = null
			}
			result.push(line)
			continue
		}
		result.push(openFence ? line : replaceWikiLinksInText(line, noteIdsByTitle))
	}

	return result.join('\n')
}
