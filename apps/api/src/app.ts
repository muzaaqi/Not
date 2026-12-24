import { cors } from '@elysia/cors'
import { openapi } from '@elysia/openapi'
import { Elysia } from 'elysia'
import type { DbProvider } from './db/client'
import { projectsModule } from './modules/projects'
import { publicModule } from './modules/public'
import { isOriginAllowed } from './utils/env'
import { toOpenApiSchema } from './utils/openapi-schema'
import { SECURITY_HEADERS } from './utils/security-headers'

export type CreateAppOptions = {
	corsOrigins?: string[]
}

const DEFAULT_CORS_ORIGINS = ['http://localhost:3000']

/**
 * Builds the runtime-agnostic Elysia 2 app. Entry points (src/index.ts, src/worker.ts)
 * decide how the database is reached. Mirrors the MuMu module structure while keeping
 * handlers free of scoped after-response DB cleanup hooks (use withDb inside handlers).
 *
 * Used in: src/index.ts, src/worker.ts, scripts/export-spec.ts, tests/
 */
export function createApp(acquireDb: DbProvider, options: CreateAppOptions = {}) {
	const allowedOrigins = options.corsOrigins ?? DEFAULT_CORS_ORIGINS

	return new Elysia()
		.use(
			cors({
				origin: (request: Request) => isOriginAllowed(request.headers.get('origin'), allowedOrigins),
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
			const errorStatus =
				typeof error === 'object' && error !== null && 'status' in error && typeof error.status === 'number'
					? error.status
					: undefined

			if (errorName === 'ValidationError' || errorStatus === 422) {
				set.status = 422
				return { error: 'Validation failed' }
			}
			if (errorName === 'NotFoundError' || errorStatus === 404) {
				set.status = 404
				return { error: 'Not found' }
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
		.use(publicModule())
		.use(projectsModule(acquireDb))
}

export type App = ReturnType<typeof createApp>
