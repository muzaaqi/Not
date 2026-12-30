declare module 'cloudflare:workers' {
	export class DurableObject<Env = unknown> {
		protected ctx: DurableObjectState
		protected env: Env
		constructor(ctx: DurableObjectState, env: Env)
		fetch(request: Request): Response | Promise<Response>
		webSocketMessage(socket: WebSocket, message: string | ArrayBuffer): void | Promise<void>
		webSocketClose(
			socket: WebSocket,
			code: number,
			reason: string,
			wasClean: boolean,
		): void | Promise<void>
		webSocketError(socket: WebSocket, error: unknown): void | Promise<void>
	}
}

interface DurableObjectState {
	acceptWebSocket(socket: WebSocket, tags?: string[]): void
	getWebSockets(tag?: string): WebSocket[]
	setWebSocketAutoResponse(pair?: WebSocketRequestResponsePair): void
}

declare class WebSocketRequestResponsePair {
	constructor(request: string, response: string)
}

declare class WebSocketPair {
	0: WebSocket
	1: WebSocket
}

interface ResponseInit {
	webSocket?: WebSocket
}
