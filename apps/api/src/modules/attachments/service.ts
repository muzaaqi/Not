import { and, eq, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { notes, projects } from '../../db/schema'
import { BadRequestError, ConflictError, PayloadTooLargeError } from '../../utils/errors'
import type { AttachmentStorage, StoredAttachment } from '../../utils/storage'
import { assertProjectMember, ProjectNotFoundError } from '../projects/access'
import {
	detectImageContentType,
	extensionForMimeType,
	MAX_IMAGE_SIZE_BYTES,
	type UploadedImage,
} from './model'

export const AttachmentsService = {
	uploadNoteImage: async (
		db: Db,
		storage: AttachmentStorage,
		userId: string,
		noteId: string,
		bytes: Uint8Array,
		allowedProjectIds?: string[] | null,
	): Promise<UploadedImage> => {
		const [row] = await db
			.select({
				noteId: notes.id,
				projectId: notes.projectId,
				archivedAt: projects.archivedAt,
			})
			.from(notes)
			.innerJoin(projects, eq(projects.id, notes.projectId))
			.where(and(eq(notes.id, noteId), isNull(notes.deletedAt), isNull(projects.deletedAt)))
			.limit(1)

		if (!row) {
			throw new ProjectNotFoundError()
		}

		await assertProjectMember(db, userId, row.projectId, { allowedProjectIds })

		if (row.archivedAt !== null) {
			throw new ConflictError('Archived projects are read only. Unarchive to edit.')
		}

		if (bytes.byteLength === 0) {
			throw new BadRequestError('Image payload is empty.')
		}
		if (bytes.byteLength > MAX_IMAGE_SIZE_BYTES) {
			throw new PayloadTooLargeError('Image exceeds the 5 MB limit.')
		}

		const contentType = detectImageContentType(bytes)
		if (!contentType) {
			throw new BadRequestError('Unsupported image format. Use PNG, JPEG, or WebP.')
		}

		const ext = extensionForMimeType(contentType)
		const attachmentId = `${crypto.randomUUID()}.${ext}`
		const key = `${row.projectId}/${attachmentId}`

		await storage.put(key, bytes, contentType)

		return {
			id: attachmentId,
			url: `/attachments/${row.projectId}/${attachmentId}`,
			content_type: contentType,
			size_bytes: bytes.byteLength,
		}
	},

	getAttachment: async (
		db: Db,
		storage: AttachmentStorage,
		userId: string,
		projectId: string,
		attachmentId: string,
		allowedProjectIds?: string[] | null,
	): Promise<StoredAttachment> => {
		await assertProjectMember(db, userId, projectId, { allowedProjectIds })

		const stored = await storage.get(`${projectId}/${attachmentId}`)
		if (!stored) {
			throw new ProjectNotFoundError()
		}
		return stored
	},
}
