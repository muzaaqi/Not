import { and, desc, eq, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { apikeys, rateLimits } from '../../db/schema'
import { type ActorContext, parseAllowedProjectIds } from '../../middleware/auth'
import { createAuth } from '../../utils/auth'
import type { AuthConfig } from '../../utils/env'
import { HttpError, TooManyRequestsError } from '../../utils/errors'
import { assertProjectMember } from '../projects/access'
import type {
	AgentKeyListResponse,
	AgentKeyScope,
	AgentKeySummary,
	CreateAgentKeyBody,
	CreateAgentKeyResponse,
	DeletedAgentKey,
} from './model'

const API_KEY_PREFIX = 'not_'
const SECONDS_PER_DAY = 60 * 60 * 24
const CREATE_KEY_RATE_LIMIT_WINDOW_MS = 60_000
const CREATE_KEY_RATE_LIMIT_MAX = 5

export class AgentKeyNotFoundError extends HttpError {
	constructor(message = 'API key not found') {
		super(404, message, 'NotFoundError')
	}
}

export function buildPermissionsForScope(scope: AgentKeyScope): Record<string, string[]> {
	if (scope === 'read_write') {
		return {
			projects: ['read', 'write'],
			tasks: ['read', 'write'],
			notes: ['read', 'write'],
		}
	}
	return {
		projects: ['read'],
		tasks: ['read'],
		notes: ['read'],
	}
}

export async function enforceAgentKeyCreateRateLimit(
	db: Db,
	userId: string,
	now: Date = new Date(),
): Promise<void> {
	const nowMs = now.getTime()
	const key = `agent-keys:create:${userId}`
	const [entry] = await db
		.insert(rateLimits)
		.values({
			id: key,
			key,
			count: 1,
			lastRequest: nowMs,
		})
		.onConflictDoUpdate({
			target: rateLimits.key,
			set: {
				count: sql<number>`CASE WHEN ${nowMs} - ${rateLimits.lastRequest} >= ${CREATE_KEY_RATE_LIMIT_WINDOW_MS} THEN 1 ELSE ${rateLimits.count} + 1 END`,
				lastRequest: sql<number>`CASE WHEN ${nowMs} - ${rateLimits.lastRequest} >= ${CREATE_KEY_RATE_LIMIT_WINDOW_MS} THEN ${nowMs} ELSE ${rateLimits.lastRequest} END`,
			},
		})
		.returning({
			count: rateLimits.count,
			lastRequest: rateLimits.lastRequest,
		})
	if (entry && entry.count > CREATE_KEY_RATE_LIMIT_MAX) {
		const elapsedMs = Math.max(0, nowMs - entry.lastRequest)
		const remainingMs = Math.max(1_000, CREATE_KEY_RATE_LIMIT_WINDOW_MS - elapsedMs)
		const retryAfterSeconds = Math.ceil(remainingMs / 1_000)
		throw new TooManyRequestsError('Rate limit exceeded', retryAfterSeconds)
	}
}

function parseScope(rawPermissions: unknown): AgentKeyScope {
	let parsed: unknown = rawPermissions
	if (typeof parsed === 'string') {
		try {
			parsed = JSON.parse(parsed)
		} catch {
			return 'read_only'
		}
	}
	if (typeof parsed !== 'object' || parsed === null) return 'read_only'
	const record = parsed as Record<string, unknown>
	const projectsActions = Array.isArray(record.projects) ? record.projects : []
	const tasksActions = Array.isArray(record.tasks) ? record.tasks : []
	const notesActions = Array.isArray(record.notes) ? record.notes : []
	return projectsActions.includes('write') || tasksActions.includes('write') || notesActions.includes('write')
		? 'read_write'
		: 'read_only'
}

export type RawApiKeyRecord = {
	id: string
	name: string | null
	start: string | null
	enabled: boolean | null
	createdAt: Date
	expiresAt: Date | null
	permissions: unknown
	metadata: unknown
}

export function toAgentKeySummary(row: RawApiKeyRecord): AgentKeySummary {
	const start = row.start?.trim() || API_KEY_PREFIX
	return {
		id: row.id,
		name: row.name?.trim() || start,
		start,
		scope: parseScope(row.permissions),
		project_ids: parseAllowedProjectIds(row.metadata),
		enabled: row.enabled ?? true,
		created_at: row.createdAt.toISOString(),
		expires_at: row.expiresAt ? row.expiresAt.toISOString() : null,
	}
}

export const AgentKeysService = {
	list: async (db: Db, actor: ActorContext): Promise<AgentKeyListResponse> => {
		const rows = await db
			.select({
				id: apikeys.id,
				name: apikeys.name,
				start: apikeys.start,
				enabled: apikeys.enabled,
				createdAt: apikeys.createdAt,
				expiresAt: apikeys.expiresAt,
				permissions: apikeys.permissions,
				metadata: apikeys.metadata,
			})
			.from(apikeys)
			.where(eq(apikeys.referenceId, actor.userId))
			.orderBy(desc(apikeys.createdAt), desc(apikeys.id))
		return {
			items: rows.map(toAgentKeySummary),
		}
	},

	create: async (
		db: Db,
		actor: ActorContext,
		body: CreateAgentKeyBody,
		authConfig: AuthConfig,
		trustedOrigins: string[],
	): Promise<CreateAgentKeyResponse> => {
		await enforceAgentKeyCreateRateLimit(db, actor.userId)
		const uniqueProjectIds =
			body.project_ids && body.project_ids.length > 0
				? Array.from(new Set(body.project_ids.map((projectId) => projectId.toLowerCase())))
				: null

		if (uniqueProjectIds) {
			for (const projectId of uniqueProjectIds) {
				await assertProjectMember(db, actor.userId, projectId)
			}
		}

		const permissions = buildPermissionsForScope(body.scope)
		const metadata = uniqueProjectIds ? { project_ids: uniqueProjectIds } : undefined
		const auth = createAuth(db, authConfig, trustedOrigins)
		const created = (await auth.api.createApiKey({
			body: {
				userId: actor.userId,
				name: body.name,
				prefix: API_KEY_PREFIX,
				expiresIn: body.expires_in_days * SECONDS_PER_DAY,
				permissions,
				...(metadata ? { metadata } : {}),
			},
		})) as RawApiKeyRecord & { key: string }

		return {
			api_key: toAgentKeySummary({
				id: created.id,
				name: created.name ?? body.name,
				start: created.start ?? API_KEY_PREFIX,
				enabled: created.enabled ?? true,
				createdAt:
					created.createdAt instanceof Date ? created.createdAt : new Date(String(created.createdAt)),
				expiresAt:
					created.expiresAt == null
						? null
						: created.expiresAt instanceof Date
							? created.expiresAt
							: new Date(String(created.expiresAt)),
				permissions: created.permissions ?? permissions,
				metadata: created.metadata ?? metadata ?? null,
			}),
			key: created.key,
		}
	},

	revoke: async (db: Db, actor: ActorContext, keyId: string): Promise<DeletedAgentKey> => {
		const [deleted] = await db
			.delete(apikeys)
			.where(and(eq(apikeys.id, keyId), eq(apikeys.referenceId, actor.userId)))
			.returning({ id: apikeys.id })
		if (!deleted) {
			throw new AgentKeyNotFoundError()
		}
		return { deleted: true, id: deleted.id }
	},
}
