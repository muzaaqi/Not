import { describe, expect, it } from 'bun:test'
import {
	CreateProjectBodySchema,
	DeleteProjectQuerySchema,
	ListProjectsQuerySchema,
	UpdateProjectBodySchema,
} from '../../src/modules/projects/model'

describe('projects schemas', () => {
	it('accepts valid update payloads with expected_version and at least one mutable field', () => {
		expect(UpdateProjectBodySchema.parse({ expected_version: 1, name: '  Basis Data  ' })).toEqual({
			expected_version: 1,
			name: 'Basis Data',
		})
		expect(UpdateProjectBodySchema.parse({ expected_version: 2, icon: null })).toEqual({
			expected_version: 2,
			icon: null,
		})
		expect(UpdateProjectBodySchema.parse({ expected_version: 3, pinned: true })).toEqual({
			expected_version: 3,
			pinned: true,
		})
		expect(UpdateProjectBodySchema.parse({ expected_version: 4, archived: false })).toEqual({
			expected_version: 4,
			archived: false,
		})
		expect(UpdateProjectBodySchema.parse({ expected_version: 5, color: 'lavender' })).toEqual({
			expected_version: 5,
			color: 'lavender',
		})
		expect(UpdateProjectBodySchema.parse({ expected_version: 6, color: null })).toEqual({
			expected_version: 6,
			color: null,
		})
	})

	it('rejects missing or invalid expected_version, no-op patches, and whitespace fields', () => {
		expect(UpdateProjectBodySchema.safeParse({ name: 'Rename' }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 0, name: 'Rename' }).success).toBe(false)
		expect(
			UpdateProjectBodySchema.safeParse({ expected_version: 2_147_483_647, name: 'Rename' }).success,
		).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1 }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1, name: '   ' }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1, icon: '   ' }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1, color: 'teal' }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1, color: '#ff0000' }).success).toBe(false)
		expect(UpdateProjectBodySchema.safeParse({ expected_version: 1, color: '' }).success).toBe(false)
		expect(CreateProjectBodySchema.safeParse({ name: 'Ok', color: 'teal' }).success).toBe(false)
		expect(CreateProjectBodySchema.safeParse({ name: 'Ok', color: '#ff0000' }).success).toBe(false)
	})

	it('coerces DeleteProjectQuerySchema expected_version to a positive integer', () => {
		expect(DeleteProjectQuerySchema.parse({ expected_version: '3' })).toEqual({ expected_version: 3 })
		expect(DeleteProjectQuerySchema.safeParse({ expected_version: '0' }).success).toBe(false)
		expect(DeleteProjectQuerySchema.safeParse({ expected_version: '2147483647' }).success).toBe(false)
		expect(DeleteProjectQuerySchema.safeParse({ expected_version: '-1' }).success).toBe(false)
		expect(DeleteProjectQuerySchema.safeParse({ expected_version: 'abc' }).success).toBe(false)
		expect(DeleteProjectQuerySchema.safeParse({}).success).toBe(false)
	})

	it('parses ListProjectsQuerySchema include_archived flag strictly', () => {
		expect(ListProjectsQuerySchema.parse({})).toEqual({})
		expect(ListProjectsQuerySchema.parse({ include_archived: 'true' })).toEqual({ include_archived: 'true' })
		expect(ListProjectsQuerySchema.parse({ include_archived: 'false' })).toEqual({
			include_archived: 'false',
		})
		expect(ListProjectsQuerySchema.safeParse({ include_archived: 'invalid' }).success).toBe(false)
	})
})
