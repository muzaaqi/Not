import { and, desc, eq } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { oauthAccessTokens, oauthClients, oauthConsents, oauthRefreshTokens } from '../../db/schema/oauth'
import { HttpError } from '../../utils/errors'
import type { OAuthConnection } from './model'

function extractRedirectHost(redirectUris: string[] | null): string {
	const firstUri = redirectUris?.[0]
	if (!firstUri) return 'unknown'
	try {
		return new URL(firstUri).host || 'unknown'
	} catch {
		return 'unknown'
	}
}

export const OAuthConnectionsService = {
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
			redirect_host: extractRedirectHost(row.redirectUris),
			scopes: row.scopes ?? [],
			created_at: row.createdAt ? row.createdAt.toISOString() : null,
		}))
	},

	revoke: async (db: Db, userId: string, clientId: string): Promise<{ revoked: boolean }> => {
		const deleted = await db
			.delete(oauthConsents)
			.where(and(eq(oauthConsents.userId, userId), eq(oauthConsents.clientId, clientId)))
			.returning({ id: oauthConsents.id })

		if (deleted.length === 0) {
			throw new HttpError(404, 'OAuth connection not found', 'NotFoundError')
		}

		await db
			.delete(oauthRefreshTokens)
			.where(and(eq(oauthRefreshTokens.userId, userId), eq(oauthRefreshTokens.clientId, clientId)))
			.returning({ id: oauthRefreshTokens.id })

		await db
			.delete(oauthAccessTokens)
			.where(and(eq(oauthAccessTokens.userId, userId), eq(oauthAccessTokens.clientId, clientId)))
			.returning({ id: oauthAccessTokens.id })

		return { revoked: true }
	},
}
