import { describe, expect, it } from 'bun:test'
import { ApiError, createApiClient, unwrapApiResponse } from '../../src/lib/api-client'
import { WEB_STRINGS } from '../../src/lib/strings'

describe('unwrapApiResponse', () => {
	it('returns data when response has no error', () => {
		const data = unwrapApiResponse({ data: { items: [] }, error: null })
		expect(data).toEqual({ items: [] })
	})

	it('throws ApiError with status, message, and currentVersion on 409 conflict', () => {
		try {
			unwrapApiResponse({
				data: null,
				error: { status: 409, value: { error: 'Version conflict', current_version: 5 } },
			})
			expect.unreachable('expected ApiError')
		} catch (error) {
			expect(error).toBeInstanceOf(ApiError)
			const apiError = error as ApiError
			expect(apiError.status).toBe(409)
			expect(apiError.message).toBe('Version conflict')
			expect(apiError.currentVersion).toBe(5)
		}
	})

	it('ignores invalid non-integer or negative current_version values', () => {
		for (const invalidVersion of [-1, 1.5, Number.NaN, Number.POSITIVE_INFINITY]) {
			try {
				unwrapApiResponse({
					data: null,
					error: { status: 409, value: { error: 'Version conflict', current_version: invalidVersion } },
				})
				expect.unreachable('expected ApiError')
			} catch (error) {
				const apiError = error as ApiError
				expect(apiError.currentVersion).toBeUndefined()
			}
		}
	})

	it('falls back to safe generic message when error payload has no string error field', () => {
		try {
			unwrapApiResponse({
				data: null,
				error: { status: 500, value: { stack: 'secret trace' } },
			})
			expect.unreachable('expected ApiError')
		} catch (error) {
			expect(error).toBeInstanceOf(ApiError)
			const apiError = error as ApiError
			expect(apiError.status).toBe(500)
			expect(apiError.message).toBe(WEB_STRINGS.errors.requestFailed)
		}
	})
})

describe('createApiClient', () => {
	it('configures treaty client with credentials include', async () => {
		let capturedCredentials: RequestCredentials | undefined
		const customFetch = (async (_input: RequestInfo | URL, init?: RequestInit) => {
			capturedCredentials = init?.credentials
			return new Response(JSON.stringify({ status: 'ok' }), {
				status: 200,
				headers: { 'content-type': 'application/json' },
			})
		}) as typeof fetch

		const client = createApiClient('http://localhost:3001', customFetch)
		await client.health.get()
		expect(capturedCredentials).toBe('include')
	})
})
