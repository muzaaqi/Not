const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const NOTE_LINK_PREFIX = 'not-note://'
const SAFE_PROTOCOLS = new Set(['http:', 'https:', 'mailto:'])

export function isSafeLinkHref(href: string | undefined): boolean {
	if (!href) {
		return false
	}
	const trimmed = href.trim()
	if (!trimmed) {
		return false
	}
	if (trimmed.startsWith('#') || (trimmed.startsWith('/') && !trimmed.startsWith('//'))) {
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
	return UUID_PATTERN.test(candidate) ? candidate : null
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
				const targetId = noteIdsByTitle.get(trimmedTitle.toLowerCase())
				return targetId
					? `[${trimmedTitle}](${NOTE_LINK_PREFIX}${targetId})`
					: `[${trimmedTitle}](${NOTE_LINK_PREFIX}missing)`
			})
		})
		.join('')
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
	let insideFence = false
	const result: string[] = []

	for (const line of lines) {
		const trimmedStart = line.trimStart()
		if (trimmedStart.startsWith('```') || trimmedStart.startsWith('~~~')) {
			insideFence = !insideFence
			result.push(line)
			continue
		}
		result.push(insideFence ? line : replaceWikiLinksInText(line, noteIdsByTitle))
	}

	return result.join('\n')
}
