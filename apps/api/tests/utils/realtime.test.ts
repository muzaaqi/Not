import { describe, expect, it } from 'bun:test'
import {
	createRealtimeEvent,
	publishRealtimeChange,
	type RealtimeEvent,
	resolveRealtimeEventType,
	safePublishRealtime,
} from '../../src/utils/realtime'

describe('realtime utilities', () => {
	it('creates bounded snake_case invalidation events with ISO UTC timestamps', () => {
		const now = new Date('2026-12-31T00:00:00.000Z')
		const event = createRealtimeEvent({
			type: 'task.changed',
			action: 'updated',
			projectId: '11111111-1111-4111-8111-111111111111',
			entityId: '22222222-2222-4222-8222-222222222222',
			version: 4,
			now,
		})

		expect(event).toEqual({
			type: 'task.changed',
			action: 'updated',
			project_id: '11111111-1111-4111-8111-111111111111',
			entity_id: '22222222-2222-4222-8222-222222222222',
			version: 4,
			timestamp: '2026-12-31T00:00:00.000Z',
		})
		expect(Object.keys(event).sort()).toEqual([
			'action',
			'entity_id',
			'project_id',
			'timestamp',
			'type',
			'version',
		])
	})

	it('swallows synchronous and asynchronous publisher errors cleanly', async () => {
		const originalConsoleError = console.error
		let logged = 0
		console.error = () => {
			logged += 1
		}
		try {
			const published: RealtimeEvent[] = []
			const event = createRealtimeEvent({
				type: 'note.changed',
				action: 'created',
				projectId: '11111111-1111-4111-8111-111111111111',
				entityId: '33333333-3333-4333-8333-333333333333',
			})

			safePublishRealtime(undefined, 'user-1', event)
			safePublishRealtime(
				{
					publishToUser: (_userId, incoming) => {
						published.push(incoming)
					},
				},
				'user-1',
				event,
			)
			safePublishRealtime(
				{
					publishToUser: () => {
						throw new Error('sync boom')
					},
				},
				'user-1',
				event,
			)
			safePublishRealtime(
				{
					publishToUser: async () => {
						throw new Error('async boom')
					},
				},
				'user-1',
				event,
			)
			await new Promise((resolve) => setTimeout(resolve, 10))
			expect(published).toHaveLength(1)
			expect(logged).toBe(2)
		} finally {
			console.error = originalConsoleError
		}
	})

	it('maps entity kinds to realtime event types and publishes via helper', () => {
		expect(resolveRealtimeEventType('project')).toBe('project.changed')
		expect(resolveRealtimeEventType('task')).toBe('task.changed')
		expect(resolveRealtimeEventType('note')).toBe('note.changed')
		expect(resolveRealtimeEventType('link')).toBe('link.changed')

		const published: RealtimeEvent[] = []
		publishRealtimeChange(
			{
				publishToUser: (_userId, incoming) => {
					published.push(incoming)
				},
			},
			'user-1',
			{
				type: resolveRealtimeEventType('task'),
				action: 'updated',
				projectId: '11111111-1111-4111-8111-111111111111',
				entityId: '22222222-2222-4222-8222-222222222222',
				version: 2,
			},
		)
		expect(published).toHaveLength(1)
		expect(published[0]?.type).toBe('task.changed')
	})
})
