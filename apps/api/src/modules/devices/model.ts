import { z } from 'zod'

export { ErrorResponseSchema } from '../../utils/errors'

export const DevicePlatformSchema = z.enum(['android'])

export const RegisterPushTokenBodySchema = z.object({
	token: z.string().trim().min(20).max(512),
	platform: DevicePlatformSchema.default('android'),
})

export const UnregisterPushTokenBodySchema = z.object({
	token: z.string().trim().min(20).max(512),
})

export const RegisterPushTokenResponseSchema = z.object({
	registered: z.literal(true),
})

export const UnregisterPushTokenResponseSchema = z.object({
	removed: z.literal(true),
})

export type DevicePlatform = z.infer<typeof DevicePlatformSchema>
export type RegisterPushTokenBody = z.infer<typeof RegisterPushTokenBodySchema>
export type UnregisterPushTokenBody = z.infer<typeof UnregisterPushTokenBodySchema>
export type RegisterPushTokenResponse = z.infer<typeof RegisterPushTokenResponseSchema>
export type UnregisterPushTokenResponse = z.infer<typeof UnregisterPushTokenResponseSchema>
