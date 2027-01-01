import { and, desc, eq } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { oauthAccessTokens, oauthClients, oauthConsents, oauthRefreshTokens } from '../../db/schema/oauth'
import { HttpError } from '../../utils/errors'
import type { OAuthConnection } from './model'

export function extractRedirectHost(redirectUri: string | null | undefined, fallback = 'unknown'): string {
	if (!redirectUri) return fallback
	try {
		return new URL(redirectUri).host || fallback
	} catch {
		return fallback
	}
}

export const OAuthConnectionsService = {
	getClientForConsent: async (
		db: Db,
		clientId: string,
	): Promise<{ name: string | null; redirectUris: string[] } | null> => {
		const [row] = await db
			.select({ name: oauthClients.name, redirectUris: oauthClients.redirectUris })
			.from(oauthClients)
			.where(eq(oauthClients.clientId, clientId))
			.limit(1)
		return row ?? null
	},

	list: async (db: Db, userId: string): Promise<OAuthConnection[]> => {
		const rows = await db
			.select({
				clientId: oauthConsents.clientId,
				clientName: oauthClients.name,
				redirectUris: oauthClients.redirectUris,
				scopes: oauthConsents.scopes,
				createdAt: oauthConsents.createdAt,
			})
			.from(oauthConsents)
			.innerJoin(oauthClients, eq(oauthConsents.clientId, oauthClients.clientId))
			.where(eq(oauthConsents.userId, userId))
			.orderBy(desc(oauthConsents.createdAt))

		return rows.map((row) => ({
			client_id: row.clientId,
			client_name: row.clientName ?? null,
			redirect_host: extractRedirectHost(row.redirectUris?.[0]),
			scopes: row.scopes ?? [],
			created_at: row.createdAt ? row.createdAt.toISOString() : null,
		}))
	},

	revoke: async (db: Db, userId: string, clientId: string): Promise<{ revoked: boolean }> => {
		const totalDeleted = await db.transaction(async (transaction) => {
			const deletedConsents = await transaction
				.delete(oauthConsents)
				.where(and(eq(oauthConsents.userId, userId), eq(oauthConsents.clientId, clientId)))
				.returning({ id: oauthConsents.id })

			const deletedRefreshTokens = await transaction
				.delete(oauthRefreshTokens)
				.where(and(eq(oauthRefreshTokens.userId, userId), eq(oauthRefreshTokens.clientId, clientId)))
				.returning({ id: oauthRefreshTokens.id })

			const deletedAccessTokens = await transaction
				.delete(oauthAccessTokens)
				.where(and(eq(oauthAccessTokens.userId, userId), eq(oauthAccessTokens.clientId, clientId)))
				.returning({ id: oauthAccessTokens.id })

			return deletedConsents.length + deletedRefreshTokens.length + deletedAccessTokens.length
		})

		if (totalDeleted === 0) {
			throw new HttpError(404, 'OAuth connection not found', 'NotFoundError')
		}

		return { revoked: true }
	},
}
