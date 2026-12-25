import { z } from 'zod'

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

export const ErrorResponseSchema = z.object({
	error: z.string(),
})
