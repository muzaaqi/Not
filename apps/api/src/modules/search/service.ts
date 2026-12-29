import { and, desc, eq, isNull, or, type SQL, sql } from 'drizzle-orm'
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

export const SearchService = {
	search: async (
		db: Db,
		userId: string,
		query: SearchQuery,
		options: {
			allowedProjectIds?: string[] | null
			includeTasks?: boolean
			includeNotes?: boolean
		} = {},
	): Promise<SearchResponse> => {
		const includeTasks = (options.includeTasks ?? true) && (query.type === 'all' || query.type === 'tasks')
		const includeNotes = (options.includeNotes ?? true) && (query.type === 'all' || query.type === 'notes')

		if (query.project_id !== undefined) {
			await assertProjectMember(db, userId, query.project_id, {
				allowedProjectIds: options.allowedProjectIds,
			})
		}

		const escapedPattern = `%${escapeLikePattern(query.q)}%`
		const taskItems: TaskSearchResult[] = []
		const noteItems: NoteSearchResult[] = []

		if (includeTasks) {
			const conditions: SQL[] = [
				eq(projectMembers.userId, userId),
				isNull(tasks.deletedAt),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			]
			if (query.project_id !== undefined) {
				conditions.push(eq(tasks.projectId, query.project_id))
			} else {
				conditions.push(isNull(projects.archivedAt))
			}
			const scopeCondition = buildAllowedProjectIdsCondition(tasks.projectId, options.allowedProjectIds)
			if (scopeCondition) {
				conditions.push(scopeCondition)
			}
			const matchCondition = or(
				sql`${tasks.title} ILIKE ${escapedPattern} ESCAPE '\\'`,
				sql`${tasks.description} ILIKE ${escapedPattern} ESCAPE '\\'`,
				sql`similarity(${tasks.title}, ${query.q}) >= 0.2`,
				sql`similarity(${tasks.description}, ${query.q}) >= 0.2`,
			)
			if (matchCondition) {
				conditions.push(matchCondition)
			}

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
					project_name: row.projectName,
					project_icon: row.projectIcon,
					title: row.title,
					description_preview: row.descriptionPreview,
					status: row.status,
					updated_at: row.updatedAt.toISOString(),
					rank: Number(row.rank),
				})
			}
		}

		if (includeNotes) {
			const conditions: SQL[] = [
				eq(projectMembers.userId, userId),
				isNull(notes.deletedAt),
				isNull(projectMembers.deletedAt),
				isNull(projects.deletedAt),
			]
			if (query.project_id !== undefined) {
				conditions.push(eq(notes.projectId, query.project_id))
			} else {
				conditions.push(isNull(projects.archivedAt))
			}
			const scopeCondition = buildAllowedProjectIdsCondition(notes.projectId, options.allowedProjectIds)
			if (scopeCondition) {
				conditions.push(scopeCondition)
			}
			const matchCondition = or(
				sql`${notes.title} ILIKE ${escapedPattern} ESCAPE '\\'`,
				sql`${notes.bodyMarkdown} ILIKE ${escapedPattern} ESCAPE '\\'`,
				sql`similarity(${notes.title}, ${query.q}) >= 0.2`,
				sql`similarity(${notes.bodyMarkdown}, ${query.q}) >= 0.2`,
			)
			if (matchCondition) {
				conditions.push(matchCondition)
			}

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
					project_name: row.projectName,
					project_icon: row.projectIcon,
					title: row.title,
					body_preview: row.bodyPreview,
					pinned_at: row.pinnedAt ? row.pinnedAt.toISOString() : null,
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
