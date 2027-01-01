import { and, desc, eq, isNull, or, type SQL, sql } from 'drizzle-orm'
import type { PgColumn } from 'drizzle-orm/pg-core'
import type { Db } from '../../db/client'
import { notes, projectMembers, projects, tasks } from '../../db/schema'
import { NOTE_BODY_PREVIEW_LENGTH } from '../notes/model'
import { assertProjectMember, buildAllowedProjectIdsCondition } from '../projects/access'
import type {
	NoteSearchResult,
	SearchQuery,
	SearchResponse,
	SearchResultItem,
	TaskSearchResult,
} from './model'

export function escapeLikePattern(raw: string): string {
	return raw.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')
}

export function mergeAndSortSearchResults(
	taskItems: TaskSearchResult[],
	noteItems: NoteSearchResult[],
	limit: number,
): SearchResultItem[] {
	return [...taskItems, ...noteItems]
		.sort((left, right) => {
			if (right.rank !== left.rank) {
				return right.rank - left.rank
			}
			return right.updated_at.localeCompare(left.updated_at)
		})
		.slice(0, limit)
}

function buildSearchConditions(params: {
	userId: string
	query: SearchQuery
	escapedPattern: string
	projectIdColumn: PgColumn
	deletedAtColumn: PgColumn
	titleColumn: PgColumn
	bodyColumn: PgColumn
	allowedProjectIds?: string[] | null
}): SQL[] {
	const conditions: SQL[] = [
		eq(projectMembers.userId, params.userId),
		isNull(params.deletedAtColumn),
		isNull(projectMembers.deletedAt),
		isNull(projects.deletedAt),
	]
	if (params.query.project_id !== undefined) {
		conditions.push(eq(params.projectIdColumn, params.query.project_id))
	} else {
		conditions.push(isNull(projects.archivedAt))
	}
	const scopeCondition = buildAllowedProjectIdsCondition(params.projectIdColumn, params.allowedProjectIds)
	if (scopeCondition) {
		conditions.push(scopeCondition)
	}
	const predicates: SQL[] = [
		sql`${params.titleColumn} ILIKE ${params.escapedPattern} ESCAPE '\\'`,
		sql`${params.bodyColumn} ILIKE ${params.escapedPattern} ESCAPE '\\'`,
	]
	if (params.query.q.length >= 3) {
		predicates.push(sql`${params.titleColumn} % ${params.query.q}`)
		predicates.push(sql`${params.bodyColumn} % ${params.query.q}`)
	}
	const matchCondition = or(...predicates)
	if (matchCondition) {
		conditions.push(matchCondition)
	}
	return conditions
}

export const SearchService = {
	search: async (
		db: Db,
		userId: string,
		query: SearchQuery,
		options: {
			allowedProjectIds?: string[] | null
			includeTasks?: boolean
			includeNotes?: boolean
			includeProjectMetadata?: boolean
		} = {},
	): Promise<SearchResponse> => {
		const includeTasks = (options.includeTasks ?? true) && (query.type === 'all' || query.type === 'tasks')
		const includeNotes = (options.includeNotes ?? true) && (query.type === 'all' || query.type === 'notes')
		const includeProjectMetadata = options.includeProjectMetadata ?? true

		if (query.project_id !== undefined) {
			await assertProjectMember(db, userId, query.project_id, {
				allowedProjectIds: options.allowedProjectIds,
			})
		}

		const escapedPattern = `%${escapeLikePattern(query.q)}%`
		const taskItems: TaskSearchResult[] = []
		const noteItems: NoteSearchResult[] = []

		if (includeTasks) {
			const conditions = buildSearchConditions({
				userId,
				query,
				escapedPattern,
				projectIdColumn: tasks.projectId,
				deletedAtColumn: tasks.deletedAt,
				titleColumn: tasks.title,
				bodyColumn: tasks.description,
				allowedProjectIds: options.allowedProjectIds,
			})
			const rankExpression = sql<number>`greatest(similarity(${tasks.title}, ${query.q}) * 1.5, similarity(${tasks.description}, ${query.q}), CASE WHEN ${tasks.title} ILIKE ${escapedPattern} ESCAPE '\\' THEN 0.9 ELSE 0.4 END)::float8`
			const rows = await db
				.select({
					id: tasks.id,
					projectId: tasks.projectId,
					projectName: projects.name,
					projectIcon: projects.icon,
					title: tasks.title,
					descriptionPreview: sql<string>`left(${tasks.description}, ${NOTE_BODY_PREVIEW_LENGTH})`,
					status: tasks.status,
					version: tasks.version,
					updatedAt: tasks.updatedAt,
					rank: rankExpression,
				})
				.from(tasks)
				.innerJoin(projectMembers, eq(projectMembers.projectId, tasks.projectId))
				.innerJoin(projects, eq(projects.id, tasks.projectId))
				.where(and(...conditions))
				.orderBy(desc(rankExpression), desc(tasks.updatedAt), desc(tasks.id))
				.limit(query.limit)

			for (const row of rows) {
				taskItems.push({
					entity_type: 'task',
					id: row.id,
					project_id: row.projectId,
					project_name: includeProjectMetadata ? row.projectName : '',
					project_icon: includeProjectMetadata ? row.projectIcon : null,
					title: row.title,
					description_preview: row.descriptionPreview,
					status: row.status,
					version: row.version,
					updated_at: row.updatedAt.toISOString(),
					rank: Number(row.rank),
				})
			}
		}

		if (includeNotes) {
			const conditions = buildSearchConditions({
				userId,
				query,
				escapedPattern,
				projectIdColumn: notes.projectId,
				deletedAtColumn: notes.deletedAt,
				titleColumn: notes.title,
				bodyColumn: notes.bodyMarkdown,
				allowedProjectIds: options.allowedProjectIds,
			})
			const rankExpression = sql<number>`greatest(similarity(${notes.title}, ${query.q}) * 1.5, similarity(${notes.bodyMarkdown}, ${query.q}), CASE WHEN ${notes.title} ILIKE ${escapedPattern} ESCAPE '\\' THEN 0.9 ELSE 0.4 END)::float8`
			const rows = await db
				.select({
					id: notes.id,
					projectId: notes.projectId,
					projectName: projects.name,
					projectIcon: projects.icon,
					title: notes.title,
					bodyPreview: sql<string>`left(${notes.bodyMarkdown}, ${NOTE_BODY_PREVIEW_LENGTH})`,
					pinnedAt: notes.pinnedAt,
					version: notes.version,
					updatedAt: notes.updatedAt,
					rank: rankExpression,
				})
				.from(notes)
				.innerJoin(projectMembers, eq(projectMembers.projectId, notes.projectId))
				.innerJoin(projects, eq(projects.id, notes.projectId))
				.where(and(...conditions))
				.orderBy(desc(rankExpression), desc(notes.updatedAt), desc(notes.id))
				.limit(query.limit)

			for (const row of rows) {
				noteItems.push({
					entity_type: 'note',
					id: row.id,
					project_id: row.projectId,
					project_name: includeProjectMetadata ? row.projectName : '',
					project_icon: includeProjectMetadata ? row.projectIcon : null,
					title: row.title,
					body_preview: row.bodyPreview,
					pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
					version: row.version,
					updated_at: row.updatedAt.toISOString(),
					rank: Number(row.rank),
				})
			}
		}

		return {
			items: mergeAndSortSearchResults(taskItems, noteItems, query.limit),
		}
	},
}
