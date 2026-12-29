import { createApp } from './app'
import { perRequestProvider } from './db/client'
import { parseCorsOrigins, readAuthConfig } from './utils/env'
import { SECURITY_HEADERS } from './utils/security-headers'
import { type AttachmentStorage, R2AttachmentStorage, type R2BucketLike } from './utils/storage'

let cachedCorsOrigins: string[] = []
let cachedR2Bucket: R2BucketLike | null = null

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

async function loadWorkerCorsOrigins(): Promise<string[]> {
	const { env } = await import('cloudflare:workers')
	cachedCorsOrigins = parseCorsOrigins(env.API_CORS_ORIGINS, { allowDefaultLocalhost: false })
	cachedR2Bucket = (env as unknown as { ATTACHMENTS?: R2BucketLike }).ATTACHMENTS ?? null
	return cachedCorsOrigins
}

export const app = createApp(
	perRequestProvider(async () => {
		const { env } = await import('cloudflare:workers')
		return env.HYPERDRIVE.connectionString
	}),
	{
		attachmentStorage: workerAttachmentStorage,
		getCorsOrigins: () => cachedCorsOrigins,
		getAuthConfig: async () => {
			const { env } = await import('cloudflare:workers')
			return readAuthConfig({
				API_BETTER_AUTH_SECRET: env.API_BETTER_AUTH_SECRET,
				API_BETTER_AUTH_URL: env.API_BETTER_AUTH_URL,
				API_GOOGLE_CLIENT_ID: env.API_GOOGLE_CLIENT_ID,
				API_GOOGLE_CLIENT_SECRET: env.API_GOOGLE_CLIENT_SECRET,
			})
		},
	},
)

export default {
	fetch: async (request: Request) => {
		try {
			await loadWorkerCorsOrigins()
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
		return app.handle(request)
	},
}
