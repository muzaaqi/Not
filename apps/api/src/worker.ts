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

async function handleRealtimeUpgrade(request: Request, workerEnv: WorkerEnvLike): Promise<Response> {
	if (!isWebSocketUpgradeRequest(request)) {
		return new Response(JSON.stringify({ error: 'Upgrade required' }), {
			status: 426,
			headers: {
				'content-type': 'application/json',
				...SECURITY_HEADERS,
			},
		})
	}
	try {
		const authConfig = await workerAuthOptions.getAuthConfig()
		if (!authConfig) {
			return new Response(JSON.stringify({ error: 'Authentication is not configured' }), {
				status: 503,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		const actor = await withDb(acquireHyperdriveDb, (db) =>
			resolveActor(db, request.headers, authConfig, getCachedCorsOrigins()),
		)
		if (!actor) {
			return new Response(JSON.stringify({ error: 'Unauthorized' }), {
				status: 401,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		assertHumanActor(actor)
		const hub = workerEnv.REALTIME_HUB
		if (!hub) {
			return new Response(JSON.stringify({ error: 'Realtime is not configured' }), {
				status: 503,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		const stub = hub.get(hub.idFromName(`user:${actor.userId}`))
		return stub.fetch(request)
	} catch (error) {
		if (error instanceof ForbiddenError || (error instanceof HttpError && error.status === 403)) {
			return new Response(JSON.stringify({ error: 'Forbidden' }), {
				status: 403,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		if (error instanceof HttpError) {
			return new Response(JSON.stringify({ error: error.message }), {
				status: error.status,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		console.error('[Realtime Upgrade Error]:', error instanceof Error ? error.stack || error.message : error)
		return new Response(JSON.stringify({ error: 'Internal server error' }), {
			status: 500,
			headers: {
				'content-type': 'application/json',
				...SECURITY_HEADERS,
			},
		})
	}
}

export default {
	fetch: async (request: Request, _env: unknown, ctx: WorkerExecutionContextLike) => {
		let workerEnv: WorkerEnvLike
		try {
			workerEnv = await loadWorkerConfig()
		} catch (error) {
			console.error('[Worker Config Error]:', error instanceof Error ? error.stack || error.message : error)
			return new Response(JSON.stringify({ error: 'Internal server error' }), {
				status: 500,
				headers: {
					'content-type': 'application/json',
					...SECURITY_HEADERS,
				},
			})
		}
		const url = new URL(request.url)
		if (url.pathname === '/realtime') {
			return handleRealtimeUpgrade(request, workerEnv)
		}
		return realtimeStorage.run({ hub: workerEnv.REALTIME_HUB ?? null, ctx }, () => app.handle(request))
	},
}
