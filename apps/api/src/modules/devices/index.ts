import { Elysia } from 'elysia'
import type { DbProvider } from '../../db/client'
import { type AuthProviderOptions, withAuthenticatedDb } from '../../middleware/auth'
import {
	ErrorResponseSchema,
	RegisterPushTokenBodySchema,
	RegisterPushTokenResponseSchema,
	UnregisterPushTokenBodySchema,
	UnregisterPushTokenResponseSchema,
} from './model'
import { DevicesService } from './service'

export const devicesModule = (acquireDb: DbProvider, options: AuthProviderOptions = {}) =>
	new Elysia({ prefix: '/devices' })
		.post(
			'/push-token',
			{
				body: RegisterPushTokenBodySchema,
				response: {
					200: RegisterPushTokenResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => DevicesService.registerPushToken(db, actor, body),
					{ requireHuman: true },
				),
		)
		.delete(
			'/push-token',
			{
				body: UnregisterPushTokenBodySchema,
				response: {
					200: UnregisterPushTokenResponseSchema,
					401: ErrorResponseSchema,
					403: ErrorResponseSchema,
					422: ErrorResponseSchema,
				},
			},
			({ body, request }) =>
				withAuthenticatedDb(
					acquireDb,
					request.headers,
					options,
					(db, actor) => DevicesService.unregisterPushToken(db, actor.userId, body.token),
					{ requireHuman: true },
				),
		)
