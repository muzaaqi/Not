import type { FcmConfig } from './env'
import type { RealtimeEventAction, RealtimeEventType } from './realtime'

export type TaskStatusValue = 'todo' | 'doing' | 'done'

export type AgentPushSummary = {
	projectId: string
	projectName: string
	entityType: RealtimeEventType
	action: RealtimeEventAction
	toolAction: string
	entityId: string
	count: number
	actorLabel: string
	statusAfter?: TaskStatusValue
}

export type FcmPushPayload = {
	title: string
	body: string
	collapseKey: string
	tag: string
	data: {
		type: RealtimeEventType
		action: RealtimeEventAction
		project_id: string
		entity_id: string
	}
}

export type PushDispatcher = {
	dispatchAgentSummary: (userId: string, summary: AgentPushSummary) => Promise<void> | void
}

export type FcmSendResult = 'sent' | 'invalid_token' | 'failed'

export type FcmClient = {
	sendToToken: (token: string, payload: FcmPushPayload) => Promise<FcmSendResult>
}

const GOOGLE_OAUTH_TOKEN_URL = 'https://oauth2.googleapis.com/token'
const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging'
const OAUTH_CACHE_TTL_MS = 55 * 60 * 1000
const STATUS_LABELS: Record<TaskStatusValue, string> = {
	todo: 'Todo',
	doing: 'Doing',
	done: 'Done',
}

function formatPlural(count: number, singular: string, plural: string): string {
	return count === 1 ? `a ${singular}` : `${count} ${plural}`
}

function resolveEntityTag(summary: AgentPushSummary): string {
	if (summary.entityType === 'project.changed') {
		return `agent:project:${summary.projectId}`
	}
	const kind =
		summary.entityType === 'task.changed' ? 'task' : summary.entityType === 'note.changed' ? 'note' : 'link'
	return `agent:${summary.projectId}:${kind}`
}

function formatAgentActionBody(summary: AgentPushSummary): string {
	const actor = summary.actorLabel.trim() || 'Agent'
	const count = Math.max(1, summary.count)
	switch (summary.toolAction) {
		case 'create_project':
			return `${actor} created project ${summary.projectName}`
		case 'update_project':
			return `${actor} updated project ${summary.projectName}`
		case 'delete_project':
			return `${actor} deleted project ${summary.projectName}`
		case 'create_task':
			return `${actor} added ${formatPlural(count, 'task', 'tasks')}`
		case 'duplicate_task':
			return `${actor} duplicated ${formatPlural(count, 'task', 'tasks')}`
		case 'update_task':
			if (summary.statusAfter) {
				return `${actor} moved ${formatPlural(count, 'task', 'tasks')} to ${STATUS_LABELS[summary.statusAfter]}`
			}
			return `${actor} updated ${formatPlural(count, 'task', 'tasks')}`
		case 'move_task':
			return `${actor} moved ${formatPlural(count, 'task', 'tasks')} to another project`
		case 'reorder_tasks':
			return `${actor} reordered tasks`
		case 'delete_task':
			return `${actor} deleted ${formatPlural(count, 'task', 'tasks')}`
		case 'create_note':
			return `${actor} added ${formatPlural(count, 'note', 'notes')}`
		case 'update_note':
			return `${actor} updated ${formatPlural(count, 'note', 'notes')}`
		case 'append_to_note':
			return `${actor} appended to ${formatPlural(count, 'note', 'notes')}`
		case 'move_note':
			return `${actor} moved ${formatPlural(count, 'note', 'notes')} to another project`
		case 'restore_note_revision':
			return `${actor} restored a note revision`
		case 'delete_note':
			return `${actor} deleted ${formatPlural(count, 'note', 'notes')}`
		case 'link_task_note':
			return count === 1 ? `${actor} linked a note to a task` : `${actor} linked ${count} notes to tasks`
		case 'unlink_task_note':
			return count === 1
				? `${actor} unlinked a note from a task`
				: `${actor} unlinked ${count} notes from tasks`
		default:
			return `${actor} updated ${summary.projectName}`
	}
}

export function buildAgentPushPayload(summary: AgentPushSummary): FcmPushPayload {
	const tag = resolveEntityTag(summary)
	return {
		title: summary.entityType === 'project.changed' ? 'Not' : summary.projectName,
		body: formatAgentActionBody(summary),
		collapseKey: tag,
		tag,
		data: {
			type: summary.entityType,
			action: summary.action,
			project_id: summary.projectId,
			entity_id: summary.entityId,
		},
	}
}

function encodeBase64Url(bytes: Uint8Array): string {
	let binary = ''
	for (const byte of bytes) {
		binary += String.fromCharCode(byte)
	}
	return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '')
}

function encodeJsonBase64Url(value: unknown): string {
	return encodeBase64Url(new TextEncoder().encode(JSON.stringify(value)))
}

function decodePemToDer(pem: string): ArrayBuffer {
	const body = pem
		.replace(/-----BEGIN PRIVATE KEY-----/g, '')
		.replace(/-----END PRIVATE KEY-----/g, '')
		.replace(/\s+/g, '')
	const binary = atob(body)
	const bytes = new Uint8Array(binary.length)
	for (let index = 0; index < binary.length; index += 1) {
		bytes[index] = binary.charCodeAt(index)
	}
	return bytes.buffer
}

async function signJwt(
	config: FcmConfig,
	nowMilliseconds: number,
	cachedKey: CryptoKey | null,
): Promise<{ jwt: string; key: CryptoKey }> {
	const key =
		cachedKey ??
		(await crypto.subtle.importKey(
			'pkcs8',
			decodePemToDer(config.privateKey),
			{ name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
			false,
			['sign'],
		))
	const issuedAtSeconds = Math.floor(nowMilliseconds / 1000)
	const header = encodeJsonBase64Url({ alg: 'RS256', typ: 'JWT' })
	const claims = encodeJsonBase64Url({
		iss: config.clientEmail,
		scope: FCM_SCOPE,
		aud: GOOGLE_OAUTH_TOKEN_URL,
		iat: issuedAtSeconds,
		exp: issuedAtSeconds + 3600,
	})
	const signingInput = `${header}.${claims}`
	const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(signingInput))
	return {
		jwt: `${signingInput}.${encodeBase64Url(new Uint8Array(signature))}`,
		key,
	}
}

async function isInvalidTokenResponse(response: Response): Promise<boolean> {
	if (response.status === 404) {
		return true
	}
	if (response.status !== 400) {
		return false
	}
	try {
		const payload = (await response.json()) as {
			error?: { status?: string; message?: string; details?: Array<{ errorCode?: string }> }
		}
		const errorStatus = payload.error?.status
		const errorMessage = payload.error?.message?.toLowerCase() ?? ''
		const hasUnregisteredDetail =
			payload.error?.details?.some((detail) => detail.errorCode === 'UNREGISTERED') ?? false
		return (
			hasUnregisteredDetail ||
			errorStatus === 'UNREGISTERED' ||
			(errorStatus === 'INVALID_ARGUMENT' && errorMessage.includes('registration token'))
		)
	} catch {
		return false
	}
}

export function createFcmClient(
	config: FcmConfig,
	options: { fetchImpl?: typeof fetch; now?: () => number } = {},
): FcmClient {
	const fetchFunction = options.fetchImpl ?? fetch
	const now = options.now ?? Date.now
	let cachedAccessToken: string | null = null
	let cachedTokenExpiresAtMilliseconds = 0
	let cachedSigningKey: CryptoKey | null = null

	const getAccessToken = async (): Promise<string> => {
		const currentMilliseconds = now()
		if (cachedAccessToken && currentMilliseconds < cachedTokenExpiresAtMilliseconds) {
			return cachedAccessToken
		}
		const signed = await signJwt(config, currentMilliseconds, cachedSigningKey)
		cachedSigningKey = signed.key
		const response = await fetchFunction(GOOGLE_OAUTH_TOKEN_URL, {
			method: 'POST',
			headers: { 'content-type': 'application/x-www-form-urlencoded' },
			body: new URLSearchParams({
				grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
				assertion: signed.jwt,
			}),
		})
		if (!response.ok) {
			throw new Error(`FCM OAuth2 token exchange failed with status ${response.status}`)
		}
		const tokenResponse = (await response.json()) as { access_token?: string }
		if (!tokenResponse.access_token) {
			throw new Error('FCM OAuth2 response missing access_token')
		}
		cachedAccessToken = tokenResponse.access_token
		cachedTokenExpiresAtMilliseconds = currentMilliseconds + OAUTH_CACHE_TTL_MS
		return cachedAccessToken
	}

	return {
		sendToToken: async (token: string, payload: FcmPushPayload): Promise<FcmSendResult> => {
			try {
				const accessToken = await getAccessToken()
				const endpoint = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(config.projectId)}/messages:send`
				const response = await fetchFunction(endpoint, {
					method: 'POST',
					headers: {
						authorization: `Bearer ${accessToken}`,
						'content-type': 'application/json',
					},
					body: JSON.stringify({
						message: {
							token,
							notification: {
								title: payload.title,
								body: payload.body,
							},
							data: payload.data,
							android: {
								priority: 'HIGH',
								collapse_key: payload.collapseKey,
								notification: {
									tag: payload.tag,
									icon: 'ic_stat_not',
								},
							},
						},
					}),
				})
				if (response.ok) {
					return 'sent'
				}
				if (response.status === 401) {
					cachedAccessToken = null
					cachedTokenExpiresAtMilliseconds = 0
				}
				if (await isInvalidTokenResponse(response)) {
					return 'invalid_token'
				}
				console.error(`[FCM Send Error]: HTTP ${response.status}`)
				return 'failed'
			} catch (error) {
				console.error('[FCM Send Error]:', error instanceof Error ? error.message : 'unknown error')
				return 'failed'
			}
		},
	}
}
