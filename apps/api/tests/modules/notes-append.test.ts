import { describe, expect, it } from 'bun:test'
import type { Db } from '../../src/db/client'
import type { ActorContext } from '../../src/middleware/auth'
import { AppendNoteBodySchema, MAX_NOTE_BODY_CHARS } from '../../src/modules/notes/model'
import { buildAppendedMarkdown, NotesService } from '../../src/modules/notes/service'
import { ProjectArchivedError } from '../../src/modules/projects/access'
import { ConflictError, ForbiddenError, UnprocessableError } from '../../src/utils/errors'
import { baseRow } from '../helpers'

const projectA = '11111111-1111-4111-8111-111111111111'
const projectB = '22222222-2222-4222-8222-222222222222'
const noteId = '44444444-4444-4444-8444-444444444444'

const agentActor: ActorContext = {
	userId: 'user-1',
	kind: 'agent',
	apiKeyId: 'key-rw',
	label: 'claude-rw',
	permissions: { projects: ['read'], tasks: ['read'], notes: ['read', 'write'] },
	allowedProjectIds: [projectA],
}

function makeNoteRow(bodyMarkdown = '# Initial', version = 2) {
	return {
		id: noteId,
		projectId: projectA,
		title: 'Spec note',
		bodyMarkdown,
		pinnedAt: null,
		createdBy: 'human' as const,
		createdByLabel: null,
		createdAt: baseRow.createdAt,
		updatedAt: baseRow.updatedAt,
		version,
	}
}

function createFakeAppendDb(options: {
	noteRow?: ReturnType<typeof makeNoteRow>
	archivedAt?: Date | null
	maxRevision?: number
}) {
	const noteRow = options.noteRow ?? makeNoteRow()
	const insertedRevisions: Array<Record<string, unknown>> = []
	let updatedPayload: Record<string, unknown> | null = null

	const makeSelectChain = (result: unknown[], isLocked = false) => {
		const whereResult = {
			limit: () => {
				const limited = Promise.resolve(result) as Promise<unknown[]> & {
					for: () => Promise<unknown[]>
				}
				limited.for = async () => result
				return limited
			},
			then: (
				onFulfilled: (value: unknown[]) => unknown,
				onRejected?: (reason: unknown) => unknown,
			) => Promise.resolve(result).then(onFulfilled, onRejected),
		}
		void isLocked
		return {
			from: () => ({
				innerJoin: () => ({
					innerJoin: () => ({ where: () => whereResult }),
					where: () => whereResult,
				}),
				where: () => whereResult,
			}),
		}
	}

	let selectCallIndex = 0
	const transaction = {
		select: () => {
			selectCallIndex += 1
			if (selectCallIndex === 1) {
				return makeSelectChain([
					{
						projectId: noteRow.projectId,
						userId: 'user-1',
						role: 'owner',
						archivedAt: options.archivedAt ?? null,
					},
				])
			}
			if (selectCallIndex === 2) {
				return makeSelectChain([noteRow], true)
			}
			return makeSelectChain([{ maxRevision: options.maxRevision ?? 3 }])
		},
		insert: () => ({
			values: async (values: Record<string, unknown>) => {
				insertedRevisions.push(values)
			},
		}),
		update: () => ({
			set: (values: Record<string, unknown>) => {
				updatedPayload = values
				return {
					where: () => ({
						returning: async () => [
							{
								...noteRow,
								bodyMarkdown: String(values.bodyMarkdown),
								version: noteRow.version + 1,
							},
						],
					}),
				}
			},
		}),
	} as unknown as Db

	const db = {
		select: () => makeSelectChain([noteRow]),
		transaction: async <Result>(work: (transactionDb: Db) => Promise<Result>) => work(transaction),
	} as unknown as Db

	return {
		db,
		insertedRevisions,
		getUpdatedPayload: () => updatedPayload,
	}
}

describe('AppendNoteBodySchema', () => {
	it('accepts valid append payload with optional separator', () => {
		const parsed = AppendNoteBodySchema.parse({
			expected_version: 2,
			content: '## Agent update\n\nAdded summary.',
		})
		expect(parsed.expected_version).toBe(2)
		expect(parsed.content).toBe('## Agent update\n\nAdded summary.')
		expect(parsed.separator).toBeUndefined()
	})

	it('rejects empty content or invalid version', () => {
		expect(() => AppendNoteBodySchema.parse({ expected_version: 1, content: '' })).toThrow()
		expect(() => AppendNoteBodySchema.parse({ expected_version: 0, content: 'text' })).toThrow()
	})
})

describe('buildAppendedMarkdown', () => {
	it('omits separator when existing body is empty and uses default double newline otherwise', () => {
		expect(buildAppendedMarkdown('', 'First section')).toBe('First section')
		expect(buildAppendedMarkdown('# Title', 'Second section')).toBe('# Title\n\nSecond section')
		expect(buildAppendedMarkdown('Line 1', 'Line 2', '\n')).toBe('Line 1\nLine 2')
	})

	it('throws UnprocessableError when combined body exceeds MAX_NOTE_BODY_CHARS', () => {
		const nearLimit = 'a'.repeat(MAX_NOTE_BODY_CHARS - 2)
		expect(() => buildAppendedMarkdown(nearLimit, 'extra')).toThrow('exceeds maximum length')
	})
})

describe('NotesService.append', () => {
	it('appends content, inserts a note_revisions snapshot, and returns before snapshot', async () => {
		const { db, insertedRevisions, getUpdatedPayload } = createFakeAppendDb({
			noteRow: makeNoteRow('# Initial', 2),
			maxRevision: 3,
		})

		const result = await NotesService.append(
			db,
			'user-1',
			noteId,
			{ expected_version: 2, content: '## Added' },
			agentActor,
		)

		expect(result.before).toEqual({ title: 'Spec note', body_markdown: '# Initial' })
		expect(result.note.body_markdown).toBe('# Initial\n\n## Added')
		expect(result.note.version).toBe(3)
		expect(insertedRevisions).toHaveLength(1)
		expect(insertedRevisions[0]?.revisionNumber).toBe(4)
		expect(insertedRevisions[0]?.createdBy).toBe('agent')
		expect(insertedRevisions[0]?.createdByLabel).toBe('claude-rw')
		expect(getUpdatedPayload()?.bodyMarkdown).toBe('# Initial\n\n## Added')
	})

	it('rejects stale expected_version with ConflictError without inserting a revision', async () => {
		const { db, insertedRevisions } = createFakeAppendDb({
			noteRow: makeNoteRow('# Initial', 5),
		})

		await expect(
			NotesService.append(db, 'user-1', noteId, { expected_version: 2, content: 'More' }, agentActor),
		).rejects.toBeInstanceOf(ConflictError)
		expect(insertedRevisions).toHaveLength(0)
	})

	it('rejects archived projects with ProjectArchivedError', async () => {
		const { db, insertedRevisions } = createFakeAppendDb({
			archivedAt: new Date('2026-12-20T00:00:00.000Z'),
		})

		await expect(
			NotesService.append(db, 'user-1', noteId, { expected_version: 2, content: 'More' }, agentActor),
		).rejects.toBeInstanceOf(ProjectArchivedError)
		expect(insertedRevisions).toHaveLength(0)
	})

	it('rejects out-of-scope allowedProjectIds with ForbiddenError', async () => {
		const { db, insertedRevisions } = createFakeAppendDb({})
		const scopedElsewhereActor: ActorContext = {
			...agentActor,
			allowedProjectIds: [projectB],
		}

		await expect(
			NotesService.append(
				db,
				'user-1',
				noteId,
				{ expected_version: 2, content: 'More' },
				scopedElsewhereActor,
			),
		).rejects.toBeInstanceOf(ForbiddenError)
		expect(insertedRevisions).toHaveLength(0)
	})

	it('rejects appended content exceeding MAX_NOTE_BODY_CHARS with UnprocessableError', async () => {
		const { db, insertedRevisions } = createFakeAppendDb({
			noteRow: makeNoteRow('a'.repeat(MAX_NOTE_BODY_CHARS - 2), 2),
		})

		await expect(
			NotesService.append(
				db,
				'user-1',
				noteId,
				{ expected_version: 2, content: 'overflow' },
				agentActor,
			),
		).rejects.toBeInstanceOf(UnprocessableError)
		expect(insertedRevisions).toHaveLength(0)
	})
})
