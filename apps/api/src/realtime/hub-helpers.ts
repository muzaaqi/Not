export type WebSocketLike = {
	send: (payload: string) => void
	close: (code?: number, reason?: string) => void
}

export function isWebSocketUpgradeRequest(request: Request): boolean {
	if (request.method !== 'GET') return false
	const upgradeHeader = request.headers.get('upgrade')
	return upgradeHeader?.toLowerCase() === 'websocket'
}

export function broadcastRealtimePayload(sockets: Iterable<WebSocketLike>, payload: string): number {
	let deliveredCount = 0
	for (const socket of sockets) {
		try {
			socket.send(payload)
			deliveredCount += 1
		} catch {
			try {
				socket.close(1011, 'Send failed')
			} catch {}
		}
	}
	return deliveredCount
}
