import { describe, expect, it } from 'bun:test'
import { createApp } from '../../src/app'
import type { Db, DbProvider } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { RestoreNoteRevisionBodySchema } from '../../src/modules/notes/model'
import { NotesService } from '../../src/modules/notes/service'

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

const noteId = '44444444-4444-4444-8444-444444444444'
const revisionId = '55555555-5555-4555-8555-555555555555'

describe('RestoreNoteRevisionBodySchema', () => {
	it('accepts valid expected_version >= 1 and rejects 0 or negative', () => {
		expect(RestoreNoteRevisionBodySchema.parse({ expected_version: 3 })).toEqual({
			expected_version: 3,
		})
		expect(RestoreNoteRevisionBodySchema.safeParse({ expected_version: 0 }).success).toBe(false)
	})
})

describe('note revisions endpoints and service surface', () => {
	it('rejects agent keys without notes:write on restore with 403', async () => {
		const readOnlyAgent: ActorContext = {
			userId: 'user-1',
			kind: 'agent',
			apiKeyId: 'key-ro',
			label: 'reader',
			permissions: { projects: ['read'], tasks: ['read'], notes: ['read'] },
		}
		const app = createApp(dummyProvider, {
			authConfig: dummyAuthConfig,
			corsOrigins: ['http://localhost:3000'],
			resolveActorOverride: async () => readOnlyAgent,
		})

		const response = await app.handle(
			new Request(`http://localhost/notes/${noteId}/revisions/${revisionId}/restore`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ expected_version: 1 }),
			}),
		)
		expect(response.status).toBe(403)
	})

	it('exposes listRevisions, getRevisionById, and restoreRevision on NotesService', () => {
		expect(typeof NotesService.listRevisions).toBe('function')
		expect(typeof NotesService.getRevisionById).toBe('function')
		expect(typeof NotesService.restoreRevision).toBe('function')
	})
})
