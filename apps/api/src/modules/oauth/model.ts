import { z } from 'zod'

export const OAuthConnectionSchema = z.object({
	client_id: z.string(),
	client_name: z.string().nullable(),
	redirect_host: z.string(),
	scopes: z.array(z.string()),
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

export const OAuthErrorResponseSchema = z.object({
	error: z.string(),
})

export type OAuthConnection = z.infer<typeof OAuthConnectionSchema>
