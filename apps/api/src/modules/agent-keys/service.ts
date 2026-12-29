import { and, desc, eq } from 'drizzle-orm'
import type { Db } from '../../db/client'
import { apikeys } from '../../db/schema'
import { type ActorContext, parseAllowedProjectIds } from '../../middleware/auth'
import { createAuth } from '../../utils/auth'
import type { AuthConfig } from '../../utils/env'
import { HttpError } from '../../utils/errors'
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

export class AgentKeyNotFoundError extends HttpError {
	constructor(message = 'API key not found') {
		super(404, message, 'NotFoundError')
	}
}

export function buildPermissionsForScope(scope: AgentKeyScope): Record<string, string[]> {
	if (scope === 'read_write') {
		return {
			projects: ['read'],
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

export function parseStoredProjectIds(rawMetadata: unknown): string[] | null {
	return parseAllowedProjectIds(rawMetadata)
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
	const tasksActions = Array.isArray(record.tasks) ? record.tasks : []
	const notesActions = Array.isArray(record.notes) ? record.notes : []
	return tasksActions.includes('write') || notesActions.includes('write') ? 'read_write' : 'read_only'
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
		project_ids: parseStoredProjectIds(row.metadata),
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
		const uniqueProjectIds =
			body.project_ids && body.project_ids.length > 0
				? Array.from(new Set(body.project_ids.map((id) => id.toLowerCase())))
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
