import { describe, expect, it } from 'bun:test'
import {
	broadcastRealtimePayload,
	isWebSocketUpgradeRequest,
	type WebSocketLike,
} from '../../src/realtime/hub-helpers'

describe('RealtimeHub helpers', () => {
	it('detects valid WebSocket upgrade requests strictly', () => {
		expect(
			isWebSocketUpgradeRequest(
				new Request('https://api.not.muzone.my.id/realtime', {
					method: 'GET',
					headers: { upgrade: 'websocket' },
				}),
			),
		).toBe(true)
		expect(
			isWebSocketUpgradeRequest(
				new Request('https://api.not.muzone.my.id/realtime', {
					method: 'GET',
					headers: { upgrade: 'WebSocket' },
				}),
			),
		).toBe(true)
		expect(
			isWebSocketUpgradeRequest(
				new Request('https://api.not.muzone.my.id/realtime', {
					method: 'POST',
					headers: { upgrade: 'websocket' },
				}),
			),
		).toBe(false)
		expect(
			isWebSocketUpgradeRequest(
				new Request('https://api.not.muzone.my.id/realtime', {
					method: 'GET',
				}),
			),
		).toBe(false)
	})

	it('broadcasts payload to open sockets and closes broken sockets without throwing', () => {
		const delivered: string[] = []
		let closedBroken = false
		const healthy: WebSocketLike = {
			send: (payload) => {
				delivered.push(payload)
			},
			close: () => {},
		}
		const broken: WebSocketLike = {
			send: () => {
				throw new Error('socket closed')
			},
			close: () => {
				closedBroken = true
			},
		}

		const count = broadcastRealtimePayload([healthy, broken], '{"type":"task.changed"}')
		expect(count).toBe(1)
		expect(delivered).toEqual(['{"type":"task.changed"}'])
		expect(closedBroken).toBe(true)
	})
})
