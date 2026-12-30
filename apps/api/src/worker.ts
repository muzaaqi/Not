import { withDb } from './db/with-db'
import { assertHumanActor, resolveActor } from './middleware/auth'
import { RealtimeHub } from './realtime/durable-object'
import { isWebSocketUpgradeRequest } from './realtime/hub-helpers'
import { ForbiddenError, HttpError } from './utils/errors'
import { SECURITY_HEADERS } from './utils/security-headers'
import {
	acquireHyperdriveDb,
	app,
	getCachedCorsOrigins,
	loadWorkerConfig,
	realtimeStorage,
	type WorkerEnvLike,
	type WorkerExecutionContextLike,
	workerAuthOptions,
} from './worker-app'

export { app, RealtimeHub }

function jsonError(status: number, error: string): Response {
	return new Response(JSON.stringify({ error }), {
		status,
		headers: {
			'content-type': 'application/json',
			...SECURITY_HEADERS,
		},
	})
}

function buildMinimalUpgradeRequest(request: Request): Request {
	const upgradeHeaders = new Headers()
	for (const headerName of [
		'upgrade',
		'connection',
		'sec-websocket-key',
		'sec-websocket-version',
		'sec-websocket-protocol',
	]) {
		const value = request.headers.get(headerName)
		if (value !== null) {
			upgradeHeaders.set(headerName, value)
		}
	}
	return new Request(request.url, {
		method: 'GET',
		headers: upgradeHeaders,
	})
}

function hasAllowedOriginForCookieAuth(request: Request, allowedOrigins: string[]): boolean {
	const authHeader = request.headers.get('authorization')
	if (authHeader?.toLowerCase().startsWith('bearer ')) {
		return true
	}
	const origin = request.headers.get('origin')
	if (!origin) {
		return false
	}
	return allowedOrigins.includes(origin)
}

async function handleRealtimeUpgrade(request: Request, workerEnv: WorkerEnvLike): Promise<Response> {
	if (request.method !== 'GET') {
		return jsonError(405, 'Method not allowed')
	}
	if (!isWebSocketUpgradeRequest(request)) {
		return jsonError(426, 'Upgrade required')
	}
	try {
		const authConfig = await workerAuthOptions.getAuthConfig()
		if (!authConfig) {
			return jsonError(503, 'Authentication is not configured')
		}
		const corsOrigins = getCachedCorsOrigins()
		if (!hasAllowedOriginForCookieAuth(request, corsOrigins)) {
			return jsonError(403, 'Forbidden')
		}
		const actor = await withDb(acquireHyperdriveDb, (db) =>
			resolveActor(db, request.headers, authConfig, corsOrigins),
		)
		if (!actor) {
			return jsonError(401, 'Unauthorized')
		}
		assertHumanActor(actor)
		const hub = workerEnv.REALTIME_HUB
		if (!hub) {
			return jsonError(503, 'Realtime is not configured')
		}
		const stub = hub.get(hub.idFromName(`user:${actor.userId}`))
		return stub.fetch(buildMinimalUpgradeRequest(request))
	} catch (error) {
		if (error instanceof ForbiddenError || (error instanceof HttpError && error.status === 403)) {
			return jsonError(403, 'Forbidden')
		}
		if (error instanceof HttpError) {
			return jsonError(error.status, error.message)
		}
		console.error('[Realtime Upgrade Error]:', error instanceof Error ? error.stack || error.message : error)
		return jsonError(500, 'Internal server error')
	}
}

export default {
	fetch: async (request: Request, _env: unknown, ctx: WorkerExecutionContextLike) => {
		let workerEnv: WorkerEnvLike
		try {
			workerEnv = await loadWorkerConfig()
		} catch (error) {
			console.error('[Worker Config Error]:', error instanceof Error ? error.stack || error.message : error)
			return jsonError(500, 'Internal server error')
		}
		const url = new URL(request.url)
		if (url.pathname === '/realtime') {
			return handleRealtimeUpgrade(request, workerEnv)
		}
		return realtimeStorage.run({ hub: workerEnv.REALTIME_HUB ?? null, ctx }, () => app.handle(request))
	},
}
