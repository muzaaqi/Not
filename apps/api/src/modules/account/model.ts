import { z } from 'zod'

export { ErrorResponseSchema } from '../../utils/errors'

export const DeleteAccountBodySchema = z.object({
	confirm: z.literal('DELETE MY ACCOUNT'),
})

export const DeleteAccountResponseSchema = z.object({
	deleted: z.literal(true),
})

export type DeleteAccountBody = z.infer<typeof DeleteAccountBodySchema>
export type DeleteAccountResponse = z.infer<typeof DeleteAccountResponseSchema>
