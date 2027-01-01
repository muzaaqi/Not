import { z } from 'zod'

export const MAX_PG_INT = 2_147_483_647
export const MAX_EXPECTED_VERSION = MAX_PG_INT - 1

export class HttpError extends Error {
	readonly status: number

	constructor(status: number, message: string, name: string) {
		super(message)
		this.status = status
		this.name = name
	}
}

export class ConflictError extends HttpError {
	constructor(message = 'Conflict') {
		super(409, message, 'ConflictError')
	}
}

export function versionConflictError(currentVersion?: number): ConflictError {
	return new ConflictError(
		currentVersion !== undefined
			? `Version conflict (current_version: ${currentVersion})`
			: 'Version conflict',
	)
}

export class BadRequestError extends HttpError {
	constructor(message = 'Bad request') {
		super(400, message, 'BadRequestError')
	}
}

export class PayloadTooLargeError extends HttpError {
	constructor(message = 'Payload too large') {
		super(413, message, 'PayloadTooLargeError')
	}
}

export class UnprocessableError extends HttpError {
	constructor(message = 'Validation failed') {
		super(422, message, 'UnprocessableError')
	}
}

export class ForbiddenError extends HttpError {
	constructor(message = 'Forbidden') {
		super(403, message, 'ForbiddenError')
	}
}

export class TooManyRequestsError extends HttpError {
	readonly retryAfterSeconds?: number

	constructor(message = 'Rate limit exceeded', retryAfterSeconds?: number) {
		super(429, message, 'TooManyRequestsError')
		this.retryAfterSeconds = retryAfterSeconds
	}
}

export const ErrorResponseSchema = z.object({
	error: z.string(),
})

export const ExpectedVersionQuerySchema = z.object({
	expected_version: z.coerce.number().int().min(1).max(MAX_EXPECTED_VERSION),
})

export const DeletedRecordSchema = z.object({
	id: z.uuid(),
	deleted_at: z.iso.datetime(),
	version: z.number().int(),
})
