import { and, desc, eq, inArray, isNull } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { projectMembers, projects } from '../../db/schema'
import { oauthAccessTokens, oauthClients, oauthConsents, oauthRefreshTokens } from '../../db/schema/oauth'
import { BadRequestError, HttpError } from '../../utils/errors'
import { OAUTH_SCOPES } from '../../utils/oauth-scopes'
import type { OAuthConnection } from './model'

export function extractRedirectHost(redirectUri: string | null | undefined, fallback = 'unknown'): string {
	if (!redirectUri) return fallback
	try {
		return new URL(redirectUri).host || fallback
	} catch {
		return fallback
	}
}

export type ConsentProjectOption = {
	id: string
	name: string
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

	listUserProjects: async (db: Db, userId: string): Promise<ConsentProjectOption[]> => {
		return db
			.select({ id: projects.id, name: projects.name })
			.from(projects)
			.innerJoin(
				projectMembers,
				and(eq(projectMembers.projectId, projects.id), isNull(projectMembers.deletedAt)),
			)
			.where(and(eq(projectMembers.userId, userId), isNull(projects.deletedAt)))
			.orderBy(projects.name)
	},

	saveConsentPreferences: async (
		db: Db,
		params: {
			userId: string
			clientId: string
			requestedScopes: string[]
			permission: 'read_only' | 'read_write'
			projectIds: string[] | null
		},
	): Promise<{ ok: boolean; scopes: string[]; allowed_project_ids: string[] | null }> => {
		const allowsWrite = params.requestedScopes.includes(OAUTH_SCOPES.write)
		if (params.permission === 'read_write' && !allowsWrite) {
			throw new BadRequestError('Cannot grant write permission when client only requested read access')
		}

		const effectiveScopes =
			params.permission === 'read_only'
				? params.requestedScopes.filter((scope) => scope !== OAUTH_SCOPES.write)
				: [...params.requestedScopes]

		if (!effectiveScopes.includes(OAUTH_SCOPES.read) && !effectiveScopes.includes(OAUTH_SCOPES.write)) {
			effectiveScopes.push(OAUTH_SCOPES.read)
		}

		let validatedProjectIds: string[] | null = null
		if (params.projectIds !== null) {
			const uniqueIds = Array.from(new Set(params.projectIds.map((id) => id.toLowerCase())))
			if (uniqueIds.length === 0) {
				throw new BadRequestError('Select at least one project or choose All projects')
			}
			const memberProjects = await db
				.select({ id: projects.id })
				.from(projects)
				.innerJoin(
					projectMembers,
					and(eq(projectMembers.projectId, projects.id), isNull(projectMembers.deletedAt)),
				)
				.where(
					and(
						eq(projectMembers.userId, params.userId),
						isNull(projects.deletedAt),
						inArray(projects.id, uniqueIds),
					),
				)
			if (memberProjects.length !== uniqueIds.length) {
				throw new BadRequestError('One or more selected projects are not accessible')
			}
			validatedProjectIds = uniqueIds
		}

		const existing = await db
			.select({ id: oauthConsents.id })
			.from(oauthConsents)
			.where(and(eq(oauthConsents.userId, params.userId), eq(oauthConsents.clientId, params.clientId)))
			.limit(1)

		if (existing.length > 0) {
			await db
				.update(oauthConsents)
				.set({
					scopes: effectiveScopes,
					allowedProjectIds: validatedProjectIds,
					updatedAt: new Date(),
				})
				.where(and(eq(oauthConsents.userId, params.userId), eq(oauthConsents.clientId, params.clientId)))
		} else {
			await db.insert(oauthConsents).values({
				id: crypto.randomUUID(),
				clientId: params.clientId,
				userId: params.userId,
				scopes: effectiveScopes,
				allowedProjectIds: validatedProjectIds,
			})
		}

		return {
			ok: true,
			scopes: effectiveScopes,
			allowed_project_ids: validatedProjectIds,
		}
	},

	list: async (db: Db, userId: string): Promise<OAuthConnection[]> => {
		const rows = await db
			.select({
				clientId: oauthConsents.clientId,
				clientName: oauthClients.name,
				redirectUris: oauthClients.redirectUris,
				scopes: oauthConsents.scopes,
				allowedProjectIds: oauthConsents.allowedProjectIds,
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
			allowed_project_ids: row.allowedProjectIds ?? null,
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
