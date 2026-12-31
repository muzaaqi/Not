import { describe, expect, it } from 'bun:test'
import { buildAgentPushPayload, createFcmClient } from '../../src/utils/fcm'

async function generateTestPemPrivateKey(): Promise<string> {
	const keyPair = (await crypto.subtle.generateKey(
		{
			name: 'RSASSA-PKCS1-v1_5',
			modulusLength: 2048,
			publicExponent: new Uint8Array([1, 0, 1]),
			hash: 'SHA-256',
		},
		true,
		['sign', 'verify'],
	)) as CryptoKeyPair
	const pkcs8 = new Uint8Array(await crypto.subtle.exportKey('pkcs8', keyPair.privateKey))
	let binary = ''
	for (const byte of pkcs8) {
		binary += String.fromCharCode(byte)
	}
	const base64 = btoa(binary)
	const lines = base64.match(/.{1,64}/g) ?? []
	return `-----BEGIN PRIVATE KEY-----\n${lines.join('\n')}\n-----END PRIVATE KEY-----\n`
}

describe('buildAgentPushPayload', () => {
	it('formats specific en-US copy across all 17 MCP write tools with collapse keys and thin data', () => {
		const base = {
			projectId: 'proj-1',
			projectName: 'Not App',
			entityId: 'entity-1',
			count: 1,
			actorLabel: 'Antigravity',
		}

		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'project.changed',
				action: 'created',
				toolAction: 'create_project',
			}),
		).toMatchObject({
			title: 'Not',
			body: 'Antigravity created project Not App',
			collapseKey: 'agent:project:proj-1',
			tag: 'agent:project:proj-1',
		})

		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'project.changed',
				action: 'updated',
				toolAction: 'update_project',
			}).body,
		).toBe('Antigravity updated project Not App')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'project.changed',
				action: 'deleted',
				toolAction: 'delete_project',
			}).body,
		).toBe('Antigravity deleted project Not App')

		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'created',
				toolAction: 'create_task',
				count: 3,
			}),
		).toMatchObject({
			title: 'Not App',
			body: 'Antigravity added 3 tasks',
			collapseKey: 'agent:proj-1:task',
			tag: 'agent:proj-1:task',
		})
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'created',
				toolAction: 'duplicate_task',
			}).body,
		).toBe('Antigravity duplicated a task')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'updated',
				toolAction: 'update_task',
				statusAfter: 'done',
			}).body,
		).toBe('Antigravity moved a task to Done')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'updated',
				toolAction: 'update_task',
			}).body,
		).toBe('Antigravity updated a task')
		expect(
			buildAgentPushPayload({ ...base, entityType: 'task.changed', action: 'moved', toolAction: 'move_task' })
				.body,
		).toBe('Antigravity moved a task to another project')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'reordered',
				toolAction: 'reorder_tasks',
			}).body,
		).toBe('Antigravity reordered tasks')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'task.changed',
				action: 'deleted',
				toolAction: 'delete_task',
			}).body,
		).toBe('Antigravity deleted a task')

		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'note.changed',
				action: 'created',
				toolAction: 'create_note',
			}).body,
		).toBe('Antigravity added a note')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'note.changed',
				action: 'updated',
				toolAction: 'update_note',
			}).body,
		).toBe('Antigravity updated a note')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'note.changed',
				action: 'updated',
				toolAction: 'append_to_note',
			}).body,
		).toBe('Antigravity appended to a note')
		expect(
			buildAgentPushPayload({ ...base, entityType: 'note.changed', action: 'moved', toolAction: 'move_note' })
				.body,
		).toBe('Antigravity moved a note to another project')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'note.changed',
				action: 'updated',
				toolAction: 'restore_note_revision',
			}).body,
		).toBe('Antigravity restored a note revision')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'note.changed',
				action: 'deleted',
				toolAction: 'delete_note',
			}).body,
		).toBe('Antigravity deleted a note')

		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'link.changed',
				action: 'created',
				toolAction: 'link_task_note',
			}).body,
		).toBe('Antigravity linked a note to a task')
		expect(
			buildAgentPushPayload({
				...base,
				entityType: 'link.changed',
				action: 'deleted',
				toolAction: 'unlink_task_note',
			}).body,
		).toBe('Antigravity unlinked a note from a task')

		const fallback = buildAgentPushPayload({
			...base,
			entityType: 'task.changed',
			action: 'updated',
			toolAction: 'unknown_action',
		})
		expect(fallback.body).toBe('Antigravity updated Not App')
		expect(Object.keys(fallback.data).sort()).toEqual(['action', 'entity_id', 'project_id', 'type'])
	})
})

describe('createFcmClient', () => {
	it('caches OAuth2 access token across sends within 55 minutes and classifies FCM errors', async () => {
		const privateKey = await generateTestPemPrivateKey()
		let oauthCalls = 0
		let fcmCalls = 0
		let currentTime = 1_700_000_000_000
		const nextResponses: Array<() => Response | Promise<Response>> = [
			() => new Response(JSON.stringify({ message: 'projects/not-app/messages/1' }), { status: 200 }),
			() => new Response(JSON.stringify({ message: 'projects/not-app/messages/2' }), { status: 200 }),
			() =>
				new Response(
					JSON.stringify({
						error: {
							code: 404,
							status: 'NOT_FOUND',
							details: [{ errorCode: 'UNREGISTERED' }],
						},
					}),
					{ status: 404 },
				),
			() =>
				new Response(
					JSON.stringify({
						error: {
							code: 400,
							status: 'INVALID_ARGUMENT',
							message: 'The registration token is not a valid FCM registration token',
						},
					}),
					{ status: 400 },
				),
			() => new Response(JSON.stringify({ error: { code: 500 } }), { status: 500 }),
			() => {
				throw new Error('network down')
			},
		]

		const client = createFcmClient(
			{
				projectId: 'not-app',
				clientEmail: 'fcm@not-app.iam.gserviceaccount.com',
				privateKey,
			},
			{
				now: () => currentTime,
				fetchImpl: (async (input: Parameters<typeof fetch>[0]) => {
					const url = typeof input === 'string' ? input : input instanceof URL ? input.toString() : input.url
					if (url.includes('oauth2.googleapis.com/token')) {
						oauthCalls += 1
						return new Response(
							JSON.stringify({ access_token: `oauth-token-${oauthCalls}`, expires_in: 3600 }),
							{
								status: 200,
							},
						)
					}
					fcmCalls += 1
					const handler = nextResponses.shift()
					if (!handler) throw new Error('Unexpected fetch call')
					return handler()
				}) as typeof fetch,
			},
		)

		const payload = buildAgentPushPayload({
			projectId: 'proj-1',
			projectName: 'Not App',
			entityType: 'task.changed',
			action: 'created',
			toolAction: 'create_task',
			entityId: 'task-1',
			count: 1,
			actorLabel: 'Antigravity',
		})

		expect(await client.sendToToken('token-1', payload)).toBe('sent')
		currentTime += 10 * 60 * 1000
		expect(await client.sendToToken('token-2', payload)).toBe('sent')
		expect(oauthCalls).toBe(1)
		expect(fcmCalls).toBe(2)

		expect(await client.sendToToken('dead-token', payload)).toBe('invalid_token')
		expect(await client.sendToToken('bad-token', payload)).toBe('invalid_token')
		expect(await client.sendToToken('err-token', payload)).toBe('failed')
		expect(await client.sendToToken('net-token', payload)).toBe('failed')
		expect(oauthCalls).toBe(1)
	})
})
