import { cors } from '@elysia/cors'
import { openapi } from '@elysia/openapi'
import { Elysia } from 'elysia'
import type { DbProvider } from './db/client'
import { withDb } from './db/with-db'
import { createNotMcpHandler } from './mcp/server'
import { type AuthProviderOptions, UnauthorizedError, withAuthenticatedStreamingDb } from './middleware/auth'
import { accountModule } from './modules/account'
import { agentActivityModule } from './modules/agent-activity'
import { agentKeysModule } from './modules/agent-keys'
import { attachmentsModule } from './modules/attachments'
import { devicesModule } from './modules/devices'
import { linksModule } from './modules/links'
import { notesModule } from './modules/notes'
import { oauthModule } from './modules/oauth'
import { projectsModule } from './modules/projects'
import { publicModule } from './modules/public'
import { searchModule } from './modules/search'
import { tasksModule } from './modules/tasks'
import { trashModule } from './modules/trash'
import { createAuth } from './utils/auth'
import { isOriginAllowed } from './utils/env'
import {
	BadRequestError,
	ConflictError,
	ForbiddenError,
	PayloadTooLargeError,
	TooManyRequestsError,
	UnprocessableError,
} from './utils/errors'
import type { PushDispatcher } from './utils/fcm'
import { toOpenApiSchema } from './utils/openapi-schema'
import type { RealtimePublisher } from './utils/realtime'
import { applySecurityHeaders, withSecurityHeaders } from './utils/security-headers'
import { type AttachmentStorage, MemoryAttachmentStorage } from './utils/storage'

export type CreateAppOptions = AuthProviderOptions & {
	attachmentStorage?: AttachmentStorage
	realtimePublisher?: RealtimePublisher
	pushDispatcher?: PushDispatcher
}

const AUTH_OPENAPI_EXCLUDE_PATTERN = /^\/api\/auth(\/|$)/
const MCP_OPENAPI_EXCLUDE_PATTERN = /^\/mcp(\/|$)/
const WELL_KNOWN_OPENAPI_EXCLUDE_PATTERN = /^\/\.well-known(\/|$)/
const OAUTH_PAGES_OPENAPI_EXCLUDE_PATTERN = /^\/oauth\/(sign-in|consent)(\/|$)/

async function buildMcpChallengeHeader(request: Request, options: AuthProviderOptions): Promise<string> {
	const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
	const baseUrl = (authConfig?.baseUrl ?? new URL(request.url).origin).replace(/\/+$/, '')
	const parts = [`Bearer resource_metadata="${baseUrl}/.well-known/oauth-protected-resource/mcp"`]
	const authorization = request.headers.get('authorization')?.trim() ?? ''
	if (/^Bearer\s+/i.test(authorization)) {
		parts.push('error="invalid_token"')
	}
	return parts.join(', ')
}

function resolveErrorStatus(error: unknown): number | undefined {
	if (typeof error === 'object' && error !== null && 'status' in error && typeof error.status === 'number') {
		return error.status
	}
	return undefined
}

export function createApp(acquireDb: DbProvider, options: CreateAppOptions = {}) {
	const getAllowedOrigins = (): string[] => options.getCorsOrigins?.() ?? options.corsOrigins ?? []
	const attachmentStorage = options.attachmentStorage ?? new MemoryAttachmentStorage()

	return new Elysia()
		.onRequest(({ set }) => {
			applySecurityHeaders(set.headers)
		})
		.use(
			cors({
				origin: (request: Request) => isOriginAllowed(request.headers.get('origin'), getAllowedOrigins()),
				methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
				allowedHeaders: ['Content-Type', 'Authorization', 'MCP-Protocol-Version', 'Mcp-Method', 'Mcp-Name'],
				exposeHeaders: ['set-auth-token', 'Retry-After', 'WWW-Authenticate'],
				credentials: true,
			}),
		)
		.onBeforeHandle('global', ({ set }) => {
			applySecurityHeaders(set.headers)
		})
		.onError('global', async ({ error, request, set }) => {
			applySecurityHeaders(set.headers)
			const errorName = error instanceof Error ? error.name : undefined
			const errorStatus = resolveErrorStatus(error)

			if (errorStatus === 400 || errorName === 'BadRequestError') {
				set.status = 400
				return { error: error instanceof BadRequestError ? error.message : 'Bad request' }
			}
			if (errorStatus === 413 || errorName === 'PayloadTooLargeError') {
				set.status = 413
				return { error: error instanceof PayloadTooLargeError ? error.message : 'Payload too large' }
			}
			if (errorStatus === 401 || errorName === 'UnauthorizedError') {
				set.status = 401
				if (new URL(request.url).pathname === '/mcp') {
					set.headers['www-authenticate'] = await buildMcpChallengeHeader(request, options)
				}
				return { error: 'Unauthorized' }
			}
			if (errorStatus === 403 || errorName === 'ForbiddenError') {
				set.status = 403
				return { error: 'Forbidden' }
			}
			if (errorStatus === 429 || errorName === 'TooManyRequestsError') {
				set.status = 429
				if (error instanceof TooManyRequestsError && error.retryAfterSeconds !== undefined) {
					set.headers['retry-after'] = String(error.retryAfterSeconds)
				}
				return { error: 'Rate limit exceeded' }
			}
			if (errorName === 'ValidationError' || errorStatus === 422) {
				set.status = 422
				return { error: error instanceof UnprocessableError ? error.message : 'Validation failed' }
			}
			if (errorName === 'NotFoundError' || errorName === 'ProjectNotFoundError' || errorStatus === 404) {
				set.status = 404
				return { error: 'Not found' }
			}
			if (errorStatus === 409) {
				set.status = 409
				return { error: error instanceof ConflictError ? error.message : 'Conflict' }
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
				exclude: {
					paths: [
						AUTH_OPENAPI_EXCLUDE_PATTERN,
						MCP_OPENAPI_EXCLUDE_PATTERN,
						WELL_KNOWN_OPENAPI_EXCLUDE_PATTERN,
						OAUTH_PAGES_OPENAPI_EXCLUDE_PATTERN,
					],
				},
				mapJsonSchema: { zod: toOpenApiSchema },
			}),
		)
		.all('/api/auth/*', async ({ request, set }) => {
			const authConfig = options.authConfig ?? (await options.getAuthConfig?.())
			if (!authConfig) {
				set.status = 503
				return { error: 'Authentication is not configured' }
			}
			return withDb(acquireDb, (db) => createAuth(db, authConfig, getAllowedOrigins()).handler(request))
		})
		.all('/mcp', ({ request }) => {
			const origin = request.headers.get('origin')
			if (origin && !isOriginAllowed(origin, getAllowedOrigins())) {
				const hasCredentials =
					Boolean(request.headers.get('authorization')) || Boolean(request.headers.get('cookie'))
				throw hasCredentials ? new ForbiddenError() : new UnauthorizedError()
			}
			return withAuthenticatedStreamingDb(
				acquireDb,
				request,
				options,
				async (db, actor) => {
					const response = await createNotMcpHandler(
						db,
						actor,
						options.realtimePublisher,
						options.pushDispatcher,
					).fetch(request)
					return withSecurityHeaders(response)
				},
				{ requireAnyPermission: true, allowBearerSession: false },
			)
		})
		.use(publicModule())
		.use(oauthModule(acquireDb, options))
		.use(accountModule(acquireDb, options))
		.use(devicesModule(acquireDb, options))
		.use(searchModule(acquireDb, options))
		.use(trashModule(acquireDb, options))
		.use(agentKeysModule(acquireDb, options))
		.use(agentActivityModule(acquireDb, options))
		.use(projectsModule(acquireDb, options))
		.use(tasksModule(acquireDb, options))
		.use(notesModule(acquireDb, options))
		.use(attachmentsModule(acquireDb, attachmentStorage, options))
		.use(linksModule(acquireDb, options))
}

export type App = ReturnType<typeof createApp>
