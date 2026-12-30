import { AsyncLocalStorage } from 'node:async_hooks'
import { createApp } from './app'
import { perRequestProvider } from './db/client'
import { parseCorsOrigins, readAuthConfig } from './utils/env'
import type { RealtimeEvent, RealtimePublisher } from './utils/realtime'
import { type AttachmentStorage, R2AttachmentStorage, type R2BucketLike } from './utils/storage'

export type RealtimeHubStubLike = {
	fetch: (request: Request) => Promise<Response>
	broadcast: (payload: string) => Promise<number>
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
}

type RequestRealtimeContext = {
	hub: RealtimeHubNamespaceLike | null
	ctx: WorkerExecutionContextLike
}

export const realtimeStorage = new AsyncLocalStorage<RequestRealtimeContext>()

let cachedCorsOrigins: string[] = []
let cachedR2Bucket: R2BucketLike | null = null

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

export async function loadWorkerConfig(): Promise<WorkerEnvLike> {
	const { env } = await import('cloudflare:workers')
	const typedEnv = env as unknown as WorkerEnvLike
	cachedCorsOrigins = parseCorsOrigins(typedEnv.API_CORS_ORIGINS, { allowDefaultLocalhost: false })
	cachedR2Bucket = typedEnv.ATTACHMENTS ?? null
	return typedEnv
}

export const acquireHyperdriveDb = perRequestProvider(async () => {
	const { env } = await import('cloudflare:workers')
	return (env as unknown as WorkerEnvLike).HYPERDRIVE.connectionString
})

export const workerAuthOptions = {
	attachmentStorage: workerAttachmentStorage,
	realtimePublisher: workerRealtimePublisher,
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
