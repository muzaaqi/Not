import { AsyncLocalStorage } from 'node:async_hooks'
import { createApp } from './app'
import { perRequestProvider } from './db/client'
import { withDb } from './db/with-db'
import { DevicesService } from './modules/devices/service'
import { type FcmConfig, parseCorsOrigins, readAuthConfig, readFcmConfig } from './utils/env'
import {
	type AgentPushSummary,
	buildAgentPushPayload,
	createFcmClient,
	type FcmClient,
	type PushDispatcher,
} from './utils/fcm'
import type { RealtimeEvent, RealtimePublisher } from './utils/realtime'
import { type AttachmentStorage, R2AttachmentStorage, type R2BucketLike } from './utils/storage'

export type RealtimeHubStubLike = {
	fetch: (request: Request) => Promise<Response>
	broadcast: (payload: string) => Promise<number>
	hasActiveConnections: () => Promise<boolean>
}

export type RealtimeHubNamespaceLike = {
	idFromName: (name: string) => unknown
	get: (id: unknown) => RealtimeHubStubLike
}

export type WorkerExecutionContextLike = {
	waitUntil: (promise: Promise<unknown>) => void
}

export type WorkerEnvLike = {
	HYPERDRIVE: { connectionString: string }
	API_CORS_ORIGINS?: string
	API_BETTER_AUTH_SECRET?: string
	API_BETTER_AUTH_URL?: string
	API_GOOGLE_CLIENT_ID?: string
	API_GOOGLE_CLIENT_SECRET?: string
	ATTACHMENTS?: R2BucketLike
	REALTIME_HUB?: RealtimeHubNamespaceLike
	API_FCM_PROJECT_ID?: string
	API_FCM_CLIENT_EMAIL?: string
	API_FCM_PRIVATE_KEY?: string
}

type RequestRealtimeContext = {
	hub: RealtimeHubNamespaceLike | null
	ctx: WorkerExecutionContextLike
}

export const realtimeStorage = new AsyncLocalStorage<RequestRealtimeContext>()

let cachedCorsOrigins: string[] = []
let cachedR2Bucket: R2BucketLike | null = null
let cachedFcmConfig: FcmConfig | null = null
let cachedFcmClient: FcmClient | null = null

export function getCachedCorsOrigins(): string[] {
	return cachedCorsOrigins
}

const workerAttachmentStorage: AttachmentStorage = {
	put: async (key, bytes, contentType) => {
		const bucket = cachedR2Bucket
		if (!bucket) {
			throw new Error('R2 ATTACHMENTS binding is not configured')
		}
		await new R2AttachmentStorage(bucket).put(key, bytes, contentType)
	},
	get: async (key) => {
		const bucket = cachedR2Bucket
		if (!bucket) {
			throw new Error('R2 ATTACHMENTS binding is not configured')
		}
		return new R2AttachmentStorage(bucket).get(key)
	},
	delete: async (key) => {
		const bucket = cachedR2Bucket
		if (!bucket) {
			throw new Error('R2 ATTACHMENTS binding is not configured')
		}
		await new R2AttachmentStorage(bucket).delete(key)
	},
}

const workerRealtimePublisher: RealtimePublisher = {
	publishToUser: (userId: string, event: RealtimeEvent) => {
		const store = realtimeStorage.getStore()
		if (!store?.hub) return
		const stub = store.hub.get(store.hub.idFromName(`user:${userId}`))
		const broadcastPromise = stub.broadcast(JSON.stringify(event)).catch((error: unknown) => {
			console.error(
				'[Realtime Broadcast Error]:',
				error instanceof Error ? error.stack || error.message : error,
			)
		})
		store.ctx.waitUntil(broadcastPromise)
	},
}

const workerPushDispatcher: PushDispatcher = {
	dispatchAgentSummary: (userId: string, summary: AgentPushSummary) => {
		const store = realtimeStorage.getStore()
		const fcmClient = cachedFcmClient
		if (!store || !fcmClient) return
		const dispatchPromise = (async () => {
			if (store.hub) {
				const stub = store.hub.get(store.hub.idFromName(`user:${userId}`))
				if (await stub.hasActiveConnections()) {
					return
				}
			}
			const tokens = await withDb(acquireHyperdriveDb, (db) =>
				DevicesService.listActiveTokensForUser(db, userId),
			)
			if (tokens.length === 0) return
			const payload = buildAgentPushPayload(summary)
			const invalidTokens: string[] = []
			for (const token of tokens) {
				const outcome = await fcmClient.sendToToken(token, payload)
				if (outcome === 'invalid_token') {
					invalidTokens.push(token)
				}
			}
			if (invalidTokens.length > 0) {
				await withDb(acquireHyperdriveDb, async (db) => {
					for (const token of invalidTokens) {
						await DevicesService.markTokenInvalid(db, token)
					}
				})
			}
		})().catch((error: unknown) => {
			console.error(
				'[FCM Dispatch Error]:',
				error instanceof Error ? error.stack || error.message : error,
			)
		})
		store.ctx.waitUntil(dispatchPromise)
	},
}

export async function loadWorkerConfig(): Promise<WorkerEnvLike> {
	const { env } = await import('cloudflare:workers')
	const typedEnv = env as unknown as WorkerEnvLike
	cachedCorsOrigins = parseCorsOrigins(typedEnv.API_CORS_ORIGINS, { allowDefaultLocalhost: false })
	cachedR2Bucket = typedEnv.ATTACHMENTS ?? null
	const nextFcmConfig = readFcmConfig({
		API_FCM_PROJECT_ID: typedEnv.API_FCM_PROJECT_ID,
		API_FCM_CLIENT_EMAIL: typedEnv.API_FCM_CLIENT_EMAIL,
		API_FCM_PRIVATE_KEY: typedEnv.API_FCM_PRIVATE_KEY,
	})
	if (!nextFcmConfig) {
		cachedFcmConfig = null
		cachedFcmClient = null
	} else if (
		!cachedFcmConfig ||
		cachedFcmConfig.projectId !== nextFcmConfig.projectId ||
		cachedFcmConfig.clientEmail !== nextFcmConfig.clientEmail ||
		cachedFcmConfig.privateKey !== nextFcmConfig.privateKey
	) {
		cachedFcmConfig = nextFcmConfig
		cachedFcmClient = createFcmClient(nextFcmConfig)
	}
	return typedEnv
}

export const acquireHyperdriveDb = perRequestProvider(async () => {
	const { env } = await import('cloudflare:workers')
	return (env as unknown as WorkerEnvLike).HYPERDRIVE.connectionString
})

export const workerAuthOptions = {
	attachmentStorage: workerAttachmentStorage,
	realtimePublisher: workerRealtimePublisher,
	pushDispatcher: workerPushDispatcher,
	getCorsOrigins: () => cachedCorsOrigins,
	getAuthConfig: async () => {
		const { env } = await import('cloudflare:workers')
		const typedEnv = env as unknown as WorkerEnvLike
		return readAuthConfig({
			API_BETTER_AUTH_SECRET: typedEnv.API_BETTER_AUTH_SECRET,
			API_BETTER_AUTH_URL: typedEnv.API_BETTER_AUTH_URL,
			API_GOOGLE_CLIENT_ID: typedEnv.API_GOOGLE_CLIENT_ID,
			API_GOOGLE_CLIENT_SECRET: typedEnv.API_GOOGLE_CLIENT_SECRET,
		})
	},
}

export const app = createApp(acquireHyperdriveDb, workerAuthOptions)
