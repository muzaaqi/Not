import { z } from 'zod'

export { ErrorResponseSchema } from '../../utils/errors'

export const AgentKeyScopeSchema = z.enum(['read_only', 'read_write'])

export const AgentKeySummarySchema = z.object({
	id: z.string(),
	name: z.string(),
	start: z.string(),
	scope: AgentKeyScopeSchema,
	project_ids: z.array(z.uuid()).nullable(),
	enabled: z.boolean(),
	created_at: z.iso.datetime(),
	expires_at: z.iso.datetime().nullable(),
})

export const AgentKeyListResponseSchema = z.object({
	items: z.array(AgentKeySummarySchema),
})

export const CreateAgentKeyBodySchema = z.object({
	name: z.string().trim().min(1).max(120),
	scope: AgentKeyScopeSchema.default('read_only'),
	project_ids: z.array(z.uuid()).min(1).max(50).nullable().optional(),
	expires_in_days: z.number().int().min(1).max(365).default(90),
})

export const CreateAgentKeyResponseSchema = z.object({
	api_key: AgentKeySummarySchema,
	key: z.string(),
})

export const AgentKeyParamsSchema = z.object({
	keyId: z.string().trim().min(1).max(120),
})

export const DeletedAgentKeySchema = z.object({
	deleted: z.literal(true),
	id: z.string(),
})

export type AgentKeyScope = z.infer<typeof AgentKeyScopeSchema>
export type AgentKeySummary = z.infer<typeof AgentKeySummarySchema>
export type AgentKeyListResponse = z.infer<typeof AgentKeyListResponseSchema>
export type CreateAgentKeyBody = z.infer<typeof CreateAgentKeyBodySchema>
export type CreateAgentKeyResponse = z.infer<typeof CreateAgentKeyResponseSchema>
export type DeletedAgentKey = z.infer<typeof DeletedAgentKeySchema>
