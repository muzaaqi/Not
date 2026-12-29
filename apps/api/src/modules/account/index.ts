import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import { applySecurityHeaders } from '../../utils/security-headers'
import { DeleteAccountBodySchema, DeleteAccountResponseSchema, ErrorResponseSchema } from './model'
import { AccountService } from './service'

export const accountModule = (acquireDb: DbProvider, authOptions: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/account' })
		.get(
			'/export',
			{
				response: {
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			async ({ request }) => {
				const archive = await withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => AccountService.exportZip(db, actor.userId),
					{ requireHuman: true },
				)
				const headers = new Headers({
					'content-type': 'application/zip',
					'content-disposition': `attachment; filename="${archive.filename}"`,
					'cache-control': 'no-store',
				})
				const headerRecord: Record<string, string | number> = {}
				applySecurityHeaders(headerRecord)
				for (const [key, value] of Object.entries(headerRecord)) {
					headers.set(key, String(value))
				}
				return new Response(archive.bytes as BodyInit, { status: 200, headers })
			},
		)
		.delete(
			'',
			{
				body: DeleteAccountBodySchema,
				response: {
					200: DeleteAccountResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
					429: ErrorResponseSchema,
				},
			},
			({ request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					authOptions,
					(db, actor) => AccountService.deleteAccount(db, actor.userId),
					{ requireHuman: true },
				),
		)
