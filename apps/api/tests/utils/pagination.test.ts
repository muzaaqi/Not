import { describe, expect, it } from 'bun:test'
import { z } from 'zod'
import { UnprocessableError } from '../../src/utils/errors'
import {
	CursorTimestampSchema,
	DEFAULT_PAGE_LIMIT,
	decodeCursor,
	encodeCursor,
	MAX_CURSOR_LENGTH,
	MAX_PAGE_LIMIT,
	PaginationQuerySchema,
	paginatedResponseSchema,
	resolvePageLimit,
	slicePage,
} from '../../src/utils/pagination'

const SampleCursorSchema = z.object({
	is_inbox: z.boolean(),
	pinned_at: z.iso.datetime().nullable(),
	label: z.string(),
	position: z.number().int(),
})

describe('pagination utility', () => {
	it('round-trips UTF-8 strings, booleans, numbers, and null through base64url cursor', () => {
		const payload = {
			is_inbox: true,
			pinned_at: null,
			label: 'Catat \u2014 Proyek',
			position: 1024,
		}
		const encoded = encodeCursor(payload)
		expect(encoded).not.toContain('+')
		expect(encoded).not.toContain('/')
		expect(encoded).not.toContain('=')
		expect(decodeCursor(encoded, SampleCursorSchema)).toEqual(payload)
	})

	it('throws UnprocessableError (422) on invalid, truncated, wrong-type, or non-object cursors', () => {
		const badCursors = [
			'!!!not-base64!!!',
			encodeCursor({ wrong: 'shape' }),
			btoa('{truncated'),
			btoa('"plain-string"'),
			btoa('null'),
		]
		for (const badCursor of badCursors) {
			try {
				decodeCursor(badCursor, SampleCursorSchema)
				throw new Error(`Expected UnprocessableError for ${badCursor}`)
			} catch (error) {
				expect(error).toBeInstanceOf(UnprocessableError)
				expect((error as UnprocessableError).status).toBe(422)
			}
		}
	})

	it('validates PaginationQuerySchema bounds', () => {
		expect(PaginationQuerySchema.safeParse({}).success).toBe(true)
		expect(PaginationQuerySchema.safeParse({ limit: '1' }).success).toBe(true)
		expect(PaginationQuerySchema.safeParse({ limit: String(MAX_PAGE_LIMIT) }).success).toBe(true)
		expect(PaginationQuerySchema.safeParse({ limit: '0' }).success).toBe(false)
		expect(PaginationQuerySchema.safeParse({ limit: String(MAX_PAGE_LIMIT + 1) }).success).toBe(false)
		expect(PaginationQuerySchema.safeParse({ cursor: '' }).success).toBe(false)
		expect(PaginationQuerySchema.safeParse({ cursor: 'a'.repeat(MAX_CURSOR_LENGTH + 1) }).success).toBe(false)
		expect(resolvePageLimit(undefined)).toBe(DEFAULT_PAGE_LIMIT)
		expect(resolvePageLimit(15)).toBe(15)
	})

	it('slices limit + 1 rows and builds next_cursor only when more rows exist', () => {
		const rows = [{ id: 'a' }, { id: 'b' }, { id: 'c' }]
		expect(slicePage(rows.slice(0, 2), 2, (item) => `cursor-${item.id}`)).toEqual({
			items: [{ id: 'a' }, { id: 'b' }],
			next_cursor: null,
		})
		expect(slicePage(rows, 2, (item) => `cursor-${item.id}`)).toEqual({
			items: [{ id: 'a' }, { id: 'b' }],
			next_cursor: 'cursor-b',
		})

		const ResponseSchema = paginatedResponseSchema(z.object({ id: z.string() }))
		expect(ResponseSchema.safeParse({ items: [{ id: 'a' }], next_cursor: null }).success).toBe(true)
		expect(ResponseSchema.safeParse({ items: [{ id: 'a' }], next_cursor: 'abc' }).success).toBe(true)
		expect(ResponseSchema.safeParse([{ id: 'a' }]).success).toBe(false)
	})

	it('rejects year 0000 and overlong fractional timestamps while accepting 6-digit microsecond UTC timestamps', () => {
		expect(CursorTimestampSchema.safeParse('0000-01-01T00:00:00.000Z').success).toBe(false)
		expect(CursorTimestampSchema.safeParse(`2026-01-01T00:00:00.${'0'.repeat(250)}Z`).success).toBe(false)
		expect(CursorTimestampSchema.safeParse('2026-12-21T11:30:00.123456Z').success).toBe(true)
	})
})
