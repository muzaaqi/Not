export type RealtimeEventType = 'project.changed' | 'task.changed' | 'note.changed' | 'link.changed'

export type RealtimeEventAction = 'created' | 'updated' | 'deleted' | 'moved' | 'reordered' | 'reverted'

export type RealtimeEvent = {
	type: RealtimeEventType
	action: RealtimeEventAction
	project_id: string
	entity_id: string
	version?: number
	timestamp: string
}

export type RealtimePublisher = {
	publishToUser: (userId: string, event: RealtimeEvent) => Promise<void> | void
}

export type RealtimeEntityKind = 'project' | 'task' | 'note' | 'link'

const ENTITY_TO_EVENT_TYPE: Record<RealtimeEntityKind, RealtimeEventType> = {
	project: 'project.changed',
	task: 'task.changed',
	note: 'note.changed',
	link: 'link.changed',
}

export function resolveRealtimeEventType(entityType: RealtimeEntityKind): RealtimeEventType {
	return ENTITY_TO_EVENT_TYPE[entityType]
}

export function createRealtimeEvent(input: {
	type: RealtimeEventType
	action: RealtimeEventAction
	projectId: string
	entityId: string
	version?: number
	now?: Date
}): RealtimeEvent {
	return {
		type: input.type,
		action: input.action,
		project_id: input.projectId,
		entity_id: input.entityId,
		...(input.version !== undefined ? { version: input.version } : {}),
		timestamp: (input.now ?? new Date()).toISOString(),
	}
}

export function publishRealtimeChange(
	publisher: RealtimePublisher | undefined,
	userId: string,
	input: {
		type: RealtimeEventType
		action: RealtimeEventAction
		projectId: string
		entityId: string
		version?: number
		now?: Date
	},
): void {
	if (!publisher) return
	safePublishRealtime(publisher, userId, createRealtimeEvent(input))
}

export function safePublishRealtime(
	publisher: RealtimePublisher | undefined,
	userId: string,
	event: RealtimeEvent,
): void {
	if (!publisher) return
	try {
		const outcome = publisher.publishToUser(userId, event)
		if (outcome && typeof outcome.then === 'function') {
			outcome.catch((error: unknown) => {
				console.error(
					'[Realtime Publish Error]:',
					error instanceof Error ? error.stack || error.message : error,
				)
			})
		}
	} catch (error) {
		console.error('[Realtime Publish Error]:', error instanceof Error ? error.stack || error.message : error)
	}
}
