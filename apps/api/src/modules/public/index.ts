import { Elysia } from 'elysia'
import { z } from 'zod'

/**
 * Unauthenticated public routes (health check). Kept outside database-backed modules
 * so health never opens a database handle.
 *
 * Used in: src/app.ts
 */
export const publicModule = () =>
	new Elysia().get('/health', { response: z.object({ ok: z.boolean() }) }, () => ({ ok: true }))
