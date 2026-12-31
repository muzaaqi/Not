import { and, desc, eq, inArray, isNull, ne, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { devicePushTokens } from '../../db/schema'
import type { ActorContext } from '../../middleware/auth'
import type { RegisterPushTokenBody, RegisterPushTokenResponse, UnregisterPushTokenResponse } from './model'

export const MAX_ACTIVE_TOKENS_PER_USER = 10

export const DevicesService = {
	registerPushToken: async (
		db: Db,
		actor: ActorContext,
		body: RegisterPushTokenBody,
	): Promise<RegisterPushTokenResponse> => {
		const now = new Date()
		await db.transaction(async (transaction) => {
			await transaction
				.update(devicePushTokens)
				.set({
					deletedAt: now,
					updatedAt: now,
					version: sql`${devicePushTokens.version} + 1`,
				})
				.where(
					and(
						eq(devicePushTokens.token, body.token),
						isNull(devicePushTokens.deletedAt),
						ne(devicePushTokens.userId, actor.userId),
					),
				)

			const [existing] = await transaction
				.select({ id: devicePushTokens.id })
				.from(devicePushTokens)
				.where(
					and(
						eq(devicePushTokens.token, body.token),
						eq(devicePushTokens.userId, actor.userId),
						isNull(devicePushTokens.deletedAt),
					),
				)
				.limit(1)

			if (existing) {
				await transaction
					.update(devicePushTokens)
					.set({
						platform: body.platform,
						lastSeenAt: now,
						updatedAt: now,
						version: sql`${devicePushTokens.version} + 1`,
					})
					.where(eq(devicePushTokens.id, existing.id))
				return
			}

			await transaction.insert(devicePushTokens).values({
				userId: actor.userId,
				token: body.token,
				platform: body.platform,
				lastSeenAt: now,
				createdBy: 'human',
				createdByUserId: actor.userId,
				createdByApiKeyId: null,
				createdByLabel: null,
				createdAt: now,
				updatedAt: now,
				deletedAt: null,
				version: 1,
			})

			const activeRows = await transaction
				.select({ id: devicePushTokens.id })
				.from(devicePushTokens)
				.where(and(eq(devicePushTokens.userId, actor.userId), isNull(devicePushTokens.deletedAt)))
				.orderBy(desc(devicePushTokens.lastSeenAt), desc(devicePushTokens.id))

			if (activeRows.length > MAX_ACTIVE_TOKENS_PER_USER) {
				const overflowIds = activeRows.slice(MAX_ACTIVE_TOKENS_PER_USER).map((row) => row.id)
				await transaction
					.update(devicePushTokens)
					.set({
						deletedAt: now,
						updatedAt: now,
						version: sql`${devicePushTokens.version} + 1`,
					})
					.where(inArray(devicePushTokens.id, overflowIds))
			}
		})

		return { registered: true }
	},

	unregisterPushToken: async (
		db: Db,
		userId: string,
		token: string,
	): Promise<UnregisterPushTokenResponse> => {
		const now = new Date()
		await db
			.update(devicePushTokens)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${devicePushTokens.version} + 1`,
			})
			.where(
				and(
					eq(devicePushTokens.userId, userId),
					eq(devicePushTokens.token, token),
					isNull(devicePushTokens.deletedAt),
				),
			)
		return { removed: true }
	},

	listActiveTokensForUser: async (db: Db, userId: string): Promise<string[]> => {
		const rows = await db
			.select({ token: devicePushTokens.token })
			.from(devicePushTokens)
			.where(and(eq(devicePushTokens.userId, userId), isNull(devicePushTokens.deletedAt)))
		return rows.map((row) => row.token)
	},

	markTokenInvalid: async (db: Db, token: string): Promise<void> => {
		const now = new Date()
		await db
			.update(devicePushTokens)
			.set({
				deletedAt: now,
				updatedAt: now,
				version: sql`${devicePushTokens.version} + 1`,
			})
			.where(and(eq(devicePushTokens.token, token), isNull(devicePushTokens.deletedAt)))
	},
}
