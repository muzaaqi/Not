import { cors } from '@elysia/cors'
import { openapi } from '@elysia/openapi'
import { Elysia } from 'elysia'
import type { Db, DbProvider } from './db/client'
import { withDb } from './db/with-db'
import type { ActorContext } from './middleware/auth'
import { projectsModule } from './modules/projects'
import { publicModule } from './modules/public'
import { createAuth } from './utils/auth'
import { type AuthConfig, isOriginAllowed } from './utils/env'
import { toOpenApiSchema } from './utils/openapi-schema'
import { SECURITY_HEADERS } from './utils/security-headers'

export type CreateAppOptions = {
	corsOrigins?: string[]
	authConfig?: AuthConfig
	getAuthConfig?: () => Promise<AuthConfig | undefined>
	resolveActorOverride?: (db: Db, headers: Headers) => Promise<ActorContext | null>
}

const DEFAULT_CORS_ORIGINS = ['http://localhost:3000']

function resolveErrorStatus(error: unknown): number | undefined {
	if (typeof error === 'object' && error !== null && 'status' in error && typeof error.status === 'number') {
		return error.status
	}
	return undefined
}

export function createApp(acquireDb: DbProvider, options: CreateAppOptions = {}) {
	const allowedOrigins = options.corsOrigins ?? DEFAULT_CORS_ORIGINS

	return new Elysia()
		.use(
			cors({
				origin: (request: Request) => isOriginAllowed(request.headers.get('origin'), allowedOrigins),
				methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
				allowedHeaders: ['Content-Type', 'Authorization'],
				credentials: true,
			}),
		)
		.onBeforeHandle('global', ({ set }) => {
			for (const [headerName, headerValue] of Object.entries(SECURITY_HEADERS)) {
				set.headers[headerName] = headerValue
			}
		})
		.onError('global', ({ error, set }) => {
			const errorName = error instanceof Error ? error.name : undefined
			const errorStatus = resolveErrorStatus(error)

			if (errorStatus === 401 || errorName === 'UnauthorizedError') {
				set.status = 401
				return { error: 'Unauthorized' }
			}
			if (errorName === 'ValidationError' || errorStatus === 422) {
				set.status = 422
				return { error: 'Validation failed' }
			}
			if (errorName === 'NotFoundError' || errorName === 'ProjectNotFoundError' || errorStatus === 404) {
				set.status = 404
				return { error: 'Not found' }
			}
			if (errorStatus === 409) {
				set.status = 409
				return { error: 'Conflict' }
			}
			console.error(
				'[API Unhandled Exception]:',
				error instanceof Error ? error.stack || error.message : error,
			)
			set.status = 500
			return { error: 'Internal server error' }
		})
		.use(
			openapi({
				documentation: { info: { title: 'Not API', version: '0.1.0' } },
				mapJsonSchema: { zod: toOpenApiSchema },
			}),
		)
		.all('/api/auth/*', async ({ request, set }) => {
			const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
			if (!authConfig) {
				set.status = 503
				return { error: 'Authentication is not configured' }
			}
			return withDb(acquireDb, (db) => createAuth(db, authConfig, allowedOrigins).handler(request))
		})
		.use(publicModule())
		.use(
			projectsModule(acquireDb, {
				authConfig: options.authConfig,
				getAuthConfig: options.getAuthConfig,
				resolveActorOverride: options.resolveActorOverride,
			}),
		)
}

export type App = ReturnType<typeof createApp>
