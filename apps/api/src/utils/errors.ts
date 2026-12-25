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

export class UnprocessableError extends HttpError {
	constructor(message = 'Validation failed') {
		super(422, message, 'UnprocessableError')
	}
}

export const ErrorResponseSchema = z.object({
	error: z.string(),
})
