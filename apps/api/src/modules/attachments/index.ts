import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, PERMISSIONS, withAuthenticatedDb } from '../../middleware/auth'
import { BadRequestError, PayloadTooLargeError } from '../../utils/errors'
import { SECURITY_HEADERS } from '../../utils/security-headers'
import type { AttachmentStorage } from '../../utils/storage'
import {
	AttachmentParamsSchema,
	ErrorResponseSchema,
	MAX_IMAGE_SIZE_BYTES,
	NoteImageParamsSchema,
	UploadedImageSchema,
} from './model'
import { AttachmentsService } from './service'

async function extractImageBytes(request: Request): Promise<Uint8Array> {
	const contentLengthHeader = request.headers.get('content-length')
	if (contentLengthHeader) {
		const contentLength = Number(contentLengthHeader)
		if (Number.isFinite(contentLength) && contentLength > MAX_IMAGE_SIZE_BYTES + 65_536) {
			throw new PayloadTooLargeError('Image exceeds the 5 MB limit.')
		}
	}

	const contentType = request.headers.get('content-type') ?? ''
	if (contentType.includes('multipart/form-data')) {
		const formData = await request.formData()
		const file = formData.get('file')
		if (!(file instanceof File)) {
			throw new BadRequestError('Missing image file field.')
		}
		const buffer = await file.arrayBuffer()
		return new Uint8Array(buffer)
	}

	const buffer = await request.arrayBuffer()
	return new Uint8Array(buffer)
}

export const attachmentsModule = (
	acquireDb: DbProvider,
	storage: AttachmentStorage,
	options: AuthProviderOptions = {},
) =>
	new Elysia()
		.post(
			'/notes/:noteId/images',
			{
				params: NoteImageParamsSchema,
				response: {
					201: UploadedImageSchema,
					400: ErrorResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					404: ErrorResponseSchema,
					409: ErrorResponseSchema,
					413: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ params, request, set }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const bytes = await extractImageBytes(request)
						const uploaded = await AttachmentsService.uploadNoteImage(
							db,
							storage,
							actor.userId,
							params.noteId,
							bytes,
							actor.allowedProjectIds,
						)
						set.status = 201
						return uploaded
					},
					{ permissions: PERMISSIONS.notesWrite },
				),
		)
		.get(
			'/attachments/:projectId/:attachmentId',
			{
				params: AttachmentParamsSchema,
			},
			({ params, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					async (db, actor) => {
						const stored = await AttachmentsService.getAttachment(
							db,
							storage,
							actor.userId,
							params.projectId,
							params.attachmentId,
							actor.allowedProjectIds,
						)
						return new Response(new Uint8Array(stored.bytes), {
							status: 200,
							headers: {
								'content-type': stored.contentType,
								'cache-control': 'private, max-age=3600',
								...SECURITY_HEADERS,
							},
						})
					},
					{ permissions: PERMISSIONS.notesRead },
				),
		)
