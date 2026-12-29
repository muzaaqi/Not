import { and, eq } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { mcpIdempotencyKeys } from '../../db/schema'
import { ConflictError } from '../../utils/errors'

const IDEMPOTENCY_TTL_MS = 24 * 60 * 60 * 1000

export type IdempotencyLookupParams = {
	userId: string
	apiKeyId: string
	toolName: string
	idempotencyKey: string
}

export type IdempotencyClaimParams = IdempotencyLookupParams & {
	requestHash: string
}

export type IdempotencySaveParams = IdempotencyLookupParams & {
	requestHash: string
	responseJson: Record<string, unknown>
}

export type IdempotencyClaimResult =
	| { status: 'proceed' }
	| { status: 'replay'; responseJson: Record<string, unknown> }

export function stableStringify(value: unknown): string {
	if (Array.isArray(value)) {
		return `[${value.map(stableStringify).join(',')}]`
	}
	if (value !== null && typeof value === 'object') {
		const entries = Object.entries(value as Record<string, unknown>)
			.filter(([, entryValue]) => entryValue !== undefined)
			.sort(([left], [right]) => (left < right ? -1 : left > right ? 1 : 0))
		return `{${entries.map(([key, entryValue]) => `${JSON.stringify(key)}:${stableStringify(entryValue)}`).join(',')}}`
	}
	return JSON.stringify(value)
}

export async function computeRequestHash(payload: unknown): Promise<string> {
	const encoded = new TextEncoder().encode(stableStringify(payload))
	const digest = await crypto.subtle.digest('SHA-256', encoded)
	return Array.from(new Uint8Array(digest))
		.map((byte) => byte.toString(16).padStart(2, '0'))
		.join('')
}

export const McpIdempotencyService = {
	claim: async (
		transaction: Db,
		params: IdempotencyClaimParams,
		now: Date = new Date(),
	): Promise<IdempotencyClaimResult> => {
		const expiresAt = new Date(now.getTime() + IDEMPOTENCY_TTL_MS)
		const [inserted] = await transaction
			.insert(mcpIdempotencyKeys)
			.values({
				userId: params.userId,
				apiKeyId: params.apiKeyId,
				toolName: params.toolName,
				idempotencyKey: params.idempotencyKey,
				requestHash: params.requestHash,
				responseJson: {},
				createdAt: now,
				expiresAt,
			})
			.onConflictDoNothing()
			.returning({ idempotencyKey: mcpIdempotencyKeys.idempotencyKey })

		if (inserted) {
			return { status: 'proceed' }
		}

		const [existing] = await transaction
			.select({
				requestHash: mcpIdempotencyKeys.requestHash,
				responseJson: mcpIdempotencyKeys.responseJson,
				expiresAt: mcpIdempotencyKeys.expiresAt,
			})
			.from(mcpIdempotencyKeys)
			.where(
				and(
					eq(mcpIdempotencyKeys.userId, params.userId),
					eq(mcpIdempotencyKeys.apiKeyId, params.apiKeyId),
					eq(mcpIdempotencyKeys.toolName, params.toolName),
					eq(mcpIdempotencyKeys.idempotencyKey, params.idempotencyKey),
				),
			)
			.limit(1)
			.for('update')

		if (!existing) {
			return { status: 'proceed' }
		}

		if (existing.expiresAt <= now) {
			await transaction
				.update(mcpIdempotencyKeys)
				.set({
					requestHash: params.requestHash,
					responseJson: {},
					createdAt: now,
					expiresAt,
				})
				.where(
					and(
						eq(mcpIdempotencyKeys.userId, params.userId),
						eq(mcpIdempotencyKeys.apiKeyId, params.apiKeyId),
						eq(mcpIdempotencyKeys.toolName, params.toolName),
						eq(mcpIdempotencyKeys.idempotencyKey, params.idempotencyKey),
					),
				)
			return { status: 'proceed' }
		}

		if (existing.requestHash !== params.requestHash) {
			throw new ConflictError('Idempotency key was already used with different arguments')
		}

		return { status: 'replay', responseJson: existing.responseJson }
	},

	complete: async (transaction: Db, params: IdempotencySaveParams): Promise<void> => {
		await transaction
			.update(mcpIdempotencyKeys)
			.set({
				requestHash: params.requestHash,
				responseJson: params.responseJson,
			})
			.where(
				and(
					eq(mcpIdempotencyKeys.userId, params.userId),
					eq(mcpIdempotencyKeys.apiKeyId, params.apiKeyId),
					eq(mcpIdempotencyKeys.toolName, params.toolName),
					eq(mcpIdempotencyKeys.idempotencyKey, params.idempotencyKey),
				),
			)
	},
}
