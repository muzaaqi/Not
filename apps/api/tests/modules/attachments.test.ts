import { describe, expect, test } from 'bun:test'
import { detectImageContentType, MAX_IMAGE_SIZE_BYTES } from '../../src/modules/attachments/model'
import { MemoryAttachmentStorage } from '../../src/utils/storage'

const PNG_HEADER = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d])
const JPEG_HEADER = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10])
const WEBP_HEADER = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50])
const HTML_BYTES = new TextEncoder().encode('<html><script>alert(1)</script></html>')

describe('attachments validation and storage', () => {
	test('detects PNG, JPEG, and WebP from magic bytes', () => {
		expect(detectImageContentType(PNG_HEADER)).toBe('image/png')
		expect(detectImageContentType(JPEG_HEADER)).toBe('image/jpeg')
		expect(detectImageContentType(WEBP_HEADER)).toBe('image/webp')
	})

	test('rejects spoofed HTML bytes claiming image/png', () => {
		expect(detectImageContentType(HTML_BYTES)).toBeNull()
	})

	test('enforces 5 MB max image size constant', () => {
		expect(MAX_IMAGE_SIZE_BYTES).toBe(5_242_880)
	})

	test('MemoryAttachmentStorage stores and retrieves exact bytes', async () => {
		const storage = new MemoryAttachmentStorage()
		await storage.put('proj/img.png', PNG_HEADER, 'image/png')
		const stored = await storage.get('proj/img.png')
		expect(stored).not.toBeNull()
		expect(stored?.contentType).toBe('image/png')
		expect(Array.from(stored?.bytes ?? [])).toEqual(Array.from(PNG_HEADER))
		await storage.delete('proj/img.png')
		expect(await storage.get('proj/img.png')).toBeNull()
	})
})
