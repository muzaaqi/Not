import { describe, expect, it } from 'bun:test'
import {
	CreateNoteBodySchema,
	DeleteNoteQuerySchema,
	ListGlobalNotesQuerySchema,
	ListProjectNotesQuerySchema,
	MoveNoteBodySchema,
	NOTE_BODY_PREVIEW_LENGTH,
	NoteSummarySchema,
	UpdateNoteBodySchema,
} from '../../src/modules/notes/model'

const PROJECT_ID = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0201'

describe('notes schemas', () => {
	it('trims title while preserving body_markdown whitespace verbatim on create', () => {
		const rawMarkdown = '  # Heading\n\n```mermaid\ngraph TD\n  A-->B\n```\n'
		expect(CreateNoteBodySchema.parse({ title: '  My Note  ', body_markdown: rawMarkdown })).toEqual({
			title: 'My Note',
			body_markdown: rawMarkdown,
		})
		expect(CreateNoteBodySchema.safeParse({ title: '   ' }).success).toBe(false)
		expect(
			CreateNoteBodySchema.safeParse({ title: 'Huge', body_markdown: 'a'.repeat(200_001) }).success,
		).toBe(false)
		expect(CreateNoteBodySchema.parse({ title: 'Ok', color: 'rose' })).toEqual({
			title: 'Ok',
			color: 'rose',
		})
		expect(CreateNoteBodySchema.safeParse({ title: 'Ok', color: 'teal' }).success).toBe(false)
		expect(CreateNoteBodySchema.safeParse({ title: 'Ok', color: '#ff0000' }).success).toBe(false)
	})

	it('validates UpdateNoteBodySchema bounds, rejects no-op patches, and preserves markdown', () => {
		const rawMarkdown = '  keep leading\ntrailing\n'
		expect(
			UpdateNoteBodySchema.parse({ expected_version: 1, body_markdown: rawMarkdown, pinned: true }),
		).toEqual({
			expected_version: 1,
			body_markdown: rawMarkdown,
			pinned: true,
		})
		expect(UpdateNoteBodySchema.parse({ expected_version: 2, color: null })).toEqual({
			expected_version: 2,
			color: null,
		})
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 1 }).success).toBe(false)
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 0, title: 'X' }).success).toBe(false)
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 2_147_483_647, title: 'X' }).success).toBe(
			false,
		)
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 1, title: '   ' }).success).toBe(false)
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 1, color: 'teal' }).success).toBe(false)
		expect(UpdateNoteBodySchema.safeParse({ expected_version: 1, color: '' }).success).toBe(false)
	})

	it('validates MoveNoteBodySchema, DeleteNoteQuerySchema, and ListGlobalNotesQuerySchema', () => {
		expect(MoveNoteBodySchema.parse({ expected_version: 2, target_project_id: PROJECT_ID })).toEqual({
			expected_version: 2,
			target_project_id: PROJECT_ID,
		})
		expect(MoveNoteBodySchema.safeParse({ expected_version: 1, target_project_id: 'bad' }).success).toBe(
			false,
		)
		expect(DeleteNoteQuerySchema.parse({ expected_version: '5' })).toEqual({ expected_version: 5 })
		expect(DeleteNoteQuerySchema.safeParse({ expected_version: '0' }).success).toBe(false)
		expect(DeleteNoteQuerySchema.safeParse({ expected_version: '2147483647' }).success).toBe(false)
		expect(ListGlobalNotesQuerySchema.parse({})).toEqual({})
		expect(ListGlobalNotesQuerySchema.parse({ include_archived_projects: 'true' })).toEqual({
			include_archived_projects: 'true',
		})
		expect(ListGlobalNotesQuerySchema.parse({ include_archived_projects: 'false' })).toEqual({
			include_archived_projects: 'false',
		})
		expect(ListGlobalNotesQuerySchema.safeParse({ include_archived_projects: 'yes' }).success).toBe(false)
		expect(ListGlobalNotesQuerySchema.parse({ limit: '15', cursor: 'abc' })).toEqual({
			limit: 15,
			cursor: 'abc',
		})
		expect(ListProjectNotesQuerySchema.safeParse({ limit: '0' }).success).toBe(false)
		expect(NOTE_BODY_PREVIEW_LENGTH).toBe(240)
		expect(
			NoteSummarySchema.safeParse({
				id: PROJECT_ID,
				project_id: PROJECT_ID,
				title: 'Title',
				body_preview: 'short',
				color: null,
				pinned_at: null,
				is_context: false,
				created_by: 'human',
				created_by_label: null,
				created_at: '2026-12-20T10:00:00.000Z',
				updated_at: '2026-12-20T10:00:00.000Z',
				version: 1,
			}).success,
		).toBe(true)
	})
})
