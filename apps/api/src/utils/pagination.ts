import { and, eq, isNull, lt, or, type SQL, sql } from 'drizzle-orm'
import type { PgColumn } from 'drizzle-orm/pg-core'
import { z } from 'zod'
import { UnprocessableError } from './errors'

export const DEFAULT_PAGE_LIMIT = 30
export const MAX_PAGE_LIMIT = 100
export const MAX_CURSOR_LENGTH = 512

const BASE64URL_PATTERN = /^[A-Za-z0-9_-]+$/
const UTC_ISO_CURSOR_PATTERN = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$/
const textEncoder = new TextEncoder()
const textDecoder = new TextDecoder('utf-8', { fatal: true })

export const PaginationQuerySchema = z.object({
	limit: z.coerce.number().int().min(1).max(MAX_PAGE_LIMIT).optional(),
	cursor: z.string().min(1).max(MAX_CURSOR_LENGTH).optional(),
})

export const CursorTimestampSchema = z.iso
	.datetime()
	.max(30)
	.regex(UTC_ISO_CURSOR_PATTERN, { message: 'Invalid cursor timestamp' })
	.refine((value) => !value.startsWith('0000-'), { message: 'Invalid cursor timestamp' })

export function requireSql(clause: SQL | undefined): SQL {
	if (!clause) throw new Error('Expected non-empty SQL predicate')
	return clause
}

export function formatPgTimestampCursorSql(column: PgColumn) {
	return sql<string>`to_char(${column} AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')`
}

export function formatNullablePgTimestampCursorSql(column: PgColumn) {
	return sql<
		string | null
	>`CASE WHEN ${column} IS NULL THEN NULL ELSE to_char(${column} AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') END`
}

export function resolveTimestampCursor(cursorValue: string | undefined, fallback: Date): string {
	return cursorValue !== undefined ? cursorValue : fallback.toISOString()
}

export function resolveNullableTimestampCursor(
	cursorValue: string | null | undefined,
	fallback: Date | null,
): string | null {
	return cursorValue !== undefined ? cursorValue : (fallback?.toISOString() ?? null)
}

export const PinnedUpdatedIdCursorSchema = z.object({
	pinned_at: CursorTimestampSchema.nullable(),
	updated_at: CursorTimestampSchema,
	id: z.uuid(),
})

export type PinnedUpdatedIdCursor = z.infer<typeof PinnedUpdatedIdCursorSchema>

export function buildPinnedUpdatedIdCursorCondition(
	columns: { pinnedAt: PgColumn; updatedAt: PgColumn; id: PgColumn },
	cursor: PinnedUpdatedIdCursor,
): SQL {
	const updatedAtValue = sql`${cursor.updated_at}::timestamptz`
	const afterUpdatedOrId = or(
		lt(columns.updatedAt, updatedAtValue),
		and(eq(columns.updatedAt, updatedAtValue), lt(columns.id, cursor.id)),
	)
	if (cursor.pinned_at === null) {
		return requireSql(and(isNull(columns.pinnedAt), afterUpdatedOrId))
	}
	const pinnedAtValue = sql`${cursor.pinned_at}::timestamptz`
	return requireSql(
		or(
			lt(columns.pinnedAt, pinnedAtValue),
			isNull(columns.pinnedAt),
			and(eq(columns.pinnedAt, pinnedAtValue), afterUpdatedOrId),
		),
	)
}

export function paginatedResponseSchema<ItemSchema extends z.ZodTypeAny>(itemSchema: ItemSchema) {
	return z.object({
		items: z.array(itemSchema),
		next_cursor: z.string().nullable(),
	})
}

export function resolvePageLimit(limit?: number): number {
	return limit ?? DEFAULT_PAGE_LIMIT
}

export function encodeCursor(payload: Record<string, string | number | boolean | null>): string {
	const bytes = textEncoder.encode(JSON.stringify(payload))
	let binary = ''
	for (const byte of bytes) {
		binary += String.fromCharCode(byte)
	}
	return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '')
}

export function decodeCursor<CursorSchema extends z.ZodTypeAny>(
	raw: string,
	schema: CursorSchema,
): z.infer<CursorSchema> {
	if (raw.length === 0 || raw.length > MAX_CURSOR_LENGTH || !BASE64URL_PATTERN.test(raw)) {
		throw new UnprocessableError('Invalid cursor')
	}
	const remainder = raw.length % 4
	if (remainder === 1) {
		throw new UnprocessableError('Invalid cursor')
	}
	const padding = remainder === 0 ? '' : '='.repeat(4 - remainder)
	const base64 = raw.replaceAll('-', '+').replaceAll('_', '/') + padding

	let parsed: unknown
	try {
		const binary = atob(base64)
		const bytes = Uint8Array.from(binary, (character) => character.charCodeAt(0))
		parsed = JSON.parse(textDecoder.decode(bytes))
	} catch {
		throw new UnprocessableError('Invalid cursor')
	}

	if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
		throw new UnprocessableError('Invalid cursor')
	}

	const result = schema.safeParse(parsed)
	if (!result.success) {
		throw new UnprocessableError('Invalid cursor')
	}
	return result.data
}

export function slicePage<Item>(
	rows: Item[],
	limit: number,
	buildCursor: (lastItem: Item) => string,
): { items: Item[]; next_cursor: string | null } {
	if (rows.length <= limit) {
		return { items: rows, next_cursor: null }
	}
	const items = rows.slice(0, limit)
	const lastItem = items[items.length - 1]
	return {
		items,
		next_cursor: lastItem === undefined ? null : buildCursor(lastItem),
	}
}

export function paginateRows<Row, Item>(
	rows: Row[],
	limit: number,
	mapItem: (row: Row) => Item,
	buildCursor: (lastRow: Row) => string,
): { items: Item[]; next_cursor: string | null } {
	const page = slicePage(rows, limit, buildCursor)
	return {
		items: page.items.map(mapItem),
		next_cursor: page.next_cursor,
	}
}
