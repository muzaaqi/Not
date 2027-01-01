import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { SearchQuerySchema } from '../../src/modules/search/model'
import { escapeLikePattern, mergeAndSortSearchResults, SearchService } from '../../src/modules/search/service'

const dummyAuthConfig = {
	secret: 'test-secret-value-at-least-32-chars',
	baseUrl: 'http://localhost:3001',
	googleClientId: 'google-client-id',
	googleClientSecret: 'google-client-secret',
}

const dummyDb = {} as unknown as Db
const dummyProvider: DbProvider = async () => ({
	db: dummyDb,
	release: async () => {},
})

function buildAppWithActor(actor: ActorContext) {
	return createApp(dummyProvider, {
		authConfig: dummyAuthConfig,
		corsOrigins: ['http://localhost:3000'],
		resolveActorOverride: async () => actor,
	})
}

describe('SearchQuerySchema', () => {
	it('trims valid queries and defaults type and limit', () => {
		const parsed = SearchQuerySchema.parse({ q: '  roadmap  ' })
		expect(parsed).toEqual({ q: 'roadmap', type: 'all', limit: 20 })
	})

	it('rejects blank queries or limits above 50', () => {
		expect(SearchQuerySchema.safeParse({ q: '   ' }).success).toBe(false)
		expect(SearchQuerySchema.safeParse({ q: 'a'.repeat(121) }).success).toBe(false)
		expect(SearchQuerySchema.safeParse({ q: 'ok', limit: 51 }).success).toBe(false)
	})
})

describe('escapeLikePattern', () => {
	it('escapes percent, underscore, and backslash characters', () => {
		expect(escapeLikePattern('100%_test\\path')).toBe('100\\%\\_test\\\\path')
	})
})

describe('mergeAndSortSearchResults', () => {
	it('sorts combined tasks and notes by rank descending then updated_at descending and caps by limit', () => {
		const merged = mergeAndSortSearchResults(
			[
				{
					entity_type: 'task',
					id: '11111111-1111-4111-8111-111111111111',
					project_id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
					project_name: 'Not',
					project_icon: null,
					title: 'Task low rank',
					description_preview: 'desc',
					status: 'todo',
					version: 1,
					updated_at: '2026-12-29T10:00:00.000Z',
					rank: 0.3,
				},
				{
					entity_type: 'task',
					id: '22222222-2222-4222-8222-222222222222',
					project_id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
					project_name: 'Not',
					project_icon: null,
					title: 'Task tie newer',
					description_preview: 'desc',
					status: 'doing',
					version: 2,
					updated_at: '2026-12-29T12:00:00.000Z',
					rank: 0.8,
				},
			],
			[
				{
					entity_type: 'note',
					id: '33333333-3333-4333-8333-333333333333',
					project_id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
					project_name: 'Not',
					project_icon: null,
					title: 'Note tie older',
					body_preview: 'body',
					pinned_at: null,
					version: 3,
					updated_at: '2026-12-29T11:00:00.000Z',
					rank: 0.8,
				},
			],
			2,
		)

		expect(merged.map((item) => item.id)).toEqual([
			'22222222-2222-4222-8222-222222222222',
			'33333333-3333-4333-8333-333333333333',
		])
	})
})

describe('GET /search route authorization and validation', () => {
	it('returns 401 when unauthenticated', async () => {
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => null,
		})
		const response = await app.handle(new Request('http://localhost/search?q=test'))
		expect(response.status).toBe(401)
	})

	it('returns 422 for missing or blank q', async () => {
		const app = buildAppWithActor({
			userId: 'user-1',
			kind: 'human',
			apiKeyId: null,
			label: null,
		})
		const response = await app.handle(new Request('http://localhost/search?q=%20%20'))
		expect(response.status).toBe(422)
	})

	it('returns 403 when an agent key lacks permission for the requested type', async () => {
		const app = buildAppWithActor({
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-1',
			label: 'tasks-only',
			permissions: { tasks: ['read'] },
		})
		const response = await app.handle(new Request('http://localhost/search?q=spec&type=notes'))
		expect(response.status).toBe(403)
	})

	it('exposes search on SearchService', () => {
		expect(typeof SearchService.search).toBe('function')
	})
})
