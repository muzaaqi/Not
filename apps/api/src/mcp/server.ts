import { createMcpHandler, McpServer } from '@modelcontextprotocol/server'
import type { Db } from '../db/client'
import type { ActorContext } from '../middleware/auth'
import type { PushDispatcher } from '../utils/fcm'
import type { RealtimePublisher } from '../utils/realtime'
import { MCP_TOOL_INSTRUCTIONS, registerReadTools } from './tools'
import { registerWriteTools } from './write-tools'

export function createNotMcpHandler(
	db: Db,
	actor: ActorContext,
	realtimePublisher?: RealtimePublisher,
	pushDispatcher?: PushDispatcher,
) {
	return createMcpHandler(
		() => {
			const server = new McpServer(
				{ name: 'not-api', version: '0.1.0' },
				{
					instructions: MCP_TOOL_INSTRUCTIONS,
					capabilities: { tools: { listChanged: false } },
				},
			)
			registerReadTools(server, db, actor)
			registerWriteTools(server, db, actor, undefined, realtimePublisher, pushDispatcher)
			return server
		},
		{ legacy: 'stateless', maxSubscriptions: 0 },
	)
}
