import { DurableObject } from 'cloudflare:workers'
import { broadcastRealtimePayload, isWebSocketUpgradeRequest } from './hub-helpers'

const MAX_CLIENT_MESSAGE_BYTES = 1_024
const MAX_SOCKETS_PER_USER = 10

export class RealtimeHub extends DurableObject {
	constructor(ctx: DurableObjectState, env: unknown) {
		super(ctx, env)
		this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'))
	}

	override async fetch(request: Request): Promise<Response> {
		if (!isWebSocketUpgradeRequest(request)) {
			return new Response('Expected WebSocket upgrade', { status: 426 })
		}
		if (this.ctx.getWebSockets().length >= MAX_SOCKETS_PER_USER) {
			return new Response(JSON.stringify({ error: 'Too many connections' }), {
				status: 429,
				headers: { 'content-type': 'application/json' },
			})
		}
		const pair = new WebSocketPair()
		const clientSocket = pair[0]
		const serverSocket = pair[1]
		this.ctx.acceptWebSocket(serverSocket)
		return new Response(null, { status: 101, webSocket: clientSocket })
	}

	async broadcast(payload: string): Promise<number> {
		return broadcastRealtimePayload(this.ctx.getWebSockets(), payload)
	}

	async hasActiveConnections(): Promise<boolean> {
		return this.ctx.getWebSockets().length > 0
	}

	override async webSocketMessage(socket: WebSocket, message: string | ArrayBuffer): Promise<void> {
		const byteLength =
			typeof message === 'string' ? new TextEncoder().encode(message).byteLength : message.byteLength
		if (byteLength > MAX_CLIENT_MESSAGE_BYTES) {
			socket.close(1009, 'Message too large')
		}
	}

	override async webSocketClose(socket: WebSocket, code: number, reason: string): Promise<void> {
		try {
			socket.close(code, reason)
		} catch {}
	}

	override async webSocketError(socket: WebSocket): Promise<void> {
		try {
			socket.close(1011, 'WebSocket error')
		} catch {}
	}
}
