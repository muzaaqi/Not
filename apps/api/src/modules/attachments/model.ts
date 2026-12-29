import { z } from 'zod'

export const MAX_IMAGE_SIZE_BYTES = 5_242_880

export const ALLOWED_IMAGE_MIME_TYPES = ['image/png', 'image/jpeg', 'image/webp'] as const

export type AllowedImageMimeType = (typeof ALLOWED_IMAGE_MIME_TYPES)[number]

export function detectImageContentType(bytes: Uint8Array): AllowedImageMimeType | null {
	if (bytes.length >= 8) {
		const isPng =
			bytes[0] === 0x89 &&
			bytes[1] === 0x50 &&
			bytes[2] === 0x4e &&
			bytes[3] === 0x47 &&
			bytes[4] === 0x0d &&
			bytes[5] === 0x0a &&
			bytes[6] === 0x1a &&
			bytes[7] === 0x0a
		if (isPng) {
			return 'image/png'
		}
	}
	if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
		return 'image/jpeg'
	}
	if (
		bytes.length >= 12 &&
		bytes[0] === 0x52 &&
		bytes[1] === 0x49 &&
		bytes[2] === 0x46 &&
		bytes[3] === 0x46 &&
		bytes[8] === 0x57 &&
		bytes[9] === 0x45 &&
		bytes[10] === 0x42 &&
		bytes[11] === 0x50
	) {
		return 'image/webp'
	}
	return null
}

export function extensionForMimeType(contentType: AllowedImageMimeType): string {
	switch (contentType) {
		case 'image/png':
			return 'png'
		case 'image/jpeg':
			return 'jpg'
		case 'image/webp':
			return 'webp'
	}
}

export const NoteImageParamsSchema = z.object({
	noteId: z.uuid(),
})

export const AttachmentParamsSchema = z.object({
	projectId: z.uuid(),
	attachmentId: z.string().regex(/^[0-9a-f-]{36}\.(png|jpg|webp)$/i),
})

export const UploadedImageSchema = z.object({
	id: z.string(),
	url: z.string(),
	content_type: z.enum(ALLOWED_IMAGE_MIME_TYPES),
	size_bytes: z.number().int().positive().max(MAX_IMAGE_SIZE_BYTES),
})

export type UploadedImage = z.infer<typeof UploadedImageSchema>

export { ErrorResponseSchema } from '../../utils/errors'
