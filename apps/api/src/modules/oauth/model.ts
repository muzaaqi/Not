import { z } from 'zod'

export const OAuthConnectionSchema = z.object({
	client_id: z.string(),
	client_name: z.string().nullable(),
	redirect_host: z.string(),
	scopes: z.array(z.string()),
	allowed_project_ids: z.array(z.string()).nullable().optional(),
	created_at: z.string().nullable(),
})

export const OAuthConnectionListResponseSchema = z.object({
	data: z.array(OAuthConnectionSchema),
})

export const RevokeOAuthConnectionResponseSchema = z.object({
	revoked: z.boolean(),
})

export const OAuthConnectionParamsSchema = z.object({
	clientId: z.string().min(1),
})

export const OAuthConsentPreferencesBodySchema = z.object({
	oauth_query: z.string().min(1),
	permission: z.enum(['read_only', 'read_write']),
	project_ids: z.array(z.uuid()).nullable(),
})

export const OAuthConsentPreferencesResponseSchema = z.object({
	ok: z.boolean(),
	scopes: z.array(z.string()),
	allowed_project_ids: z.array(z.string()).nullable(),
})

export const OAuthErrorResponseSchema = z.object({
	error: z.string(),
})

export type OAuthConnection = z.infer<typeof OAuthConnectionSchema>
export type OAuthConsentPreferencesBody = z.infer<typeof OAuthConsentPreferencesBodySchema>
