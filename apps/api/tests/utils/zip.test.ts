import { describe, expect, it } from 'bun:test'
import {
	buildZipArchive,
	crc32,
	deduplicateZipPath,
	sanitizeZipSegment,
} from '../../src/utils/zip'

describe('zip utilities', () => {
	it('computes standard IEEE 802.3 CRC-32', () => {
		const input = new TextEncoder().encode('123456789')
		expect(crc32(input)).toBe(0xcbf43926)
	})

	it('sanitizes traversal segments and control characters', () => {
		expect(sanitizeZipSegment('../secret/file\\name\0.md', 'untitled')).toBe('secret-file-name.md')
		expect(sanitizeZipSegment('   ...   ', 'fallback')).toBe('fallback')
	})

	it('deduplicates colliding zip entry paths', () => {
		const used = new Set<string>()
		expect(deduplicateZipPath('notes/spec.md', used)).toBe('notes/spec.md')
		expect(deduplicateZipPath('notes/spec.md', used)).toBe('notes/spec-2.md')
		expect(deduplicateZipPath('notes/spec.md', used)).toBe('notes/spec-3.md')
	})

	it('builds a valid PKZIP archive containing local header, central directory, and EOCD', () => {
		const archive = buildZipArchive([
			{ path: 'general/README.md', content: '# General\n' },
			{ path: 'manifest.json', content: '{"version":1}' },
		])
		const view = new DataView(archive.buffer, archive.byteOffset, archive.byteLength)
		expect(view.getUint32(0, true)).toBe(0x04034b50)
		expect(view.getUint32(archive.byteLength - 22, true)).toBe(0x06054b50)
		expect(view.getUint16(archive.byteLength - 12, true)).toBe(2)
	})
})
