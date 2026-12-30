import { z } from 'zod'

export const CARD_COLORS = ['slate', 'lavender', 'sky', 'sage', 'amber', 'rose'] as const

export const CardColorSchema = z.enum(CARD_COLORS)

export const NullableCardColorInputSchema = CardColorSchema.nullable().optional()

export type CardColor = z.infer<typeof CardColorSchema>
