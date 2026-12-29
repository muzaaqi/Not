import { asc, eq, inArray, sql } from 'drizzle-orm'
import type { Db } from '../../db/client'
import {
	accounts,
	agentActivityLog,
	apikeys,
	mcpIdempotencyKeys,
	noteRevisions,
	notes,
	projectMembers,
	projects,
	rateLimits,
	sessions,
	taskNoteLinks,
	tasks,
	users,
} from '../../db/schema'
import { TooManyRequestsError } from '../../utils/errors'
import { buildZipArchive, deduplicateZipPath, sanitizeZipSegment, type ZipEntryInput } from '../../utils/zip'
import type { DeleteAccountResponse } from './model'

const ACCOUNT_ACTION_WINDOW_MS = 15 * 60 * 1000
const ACCOUNT_ACTION_MAX = 3

export async function enforceAccountRateLimit(
	db: Db,
	userId: string,
	action: 'export' | 'delete',
	now: Date = new Date(),
): Promise<void> {
	const nowMs = now.getTime()
	const key = `account:${action}:${userId}`
	const [entry] = await db
		.insert(rateLimits)
		.values({
			id: key,
			key,
			count: 1,
			lastRequest: nowMs,
		})
		.onConflictDoUpdate({
			target: rateLimits.key,
			set: {
				count: sql<number>`CASE WHEN ${nowMs} - ${rateLimits.lastRequest} >= ${ACCOUNT_ACTION_WINDOW_MS} THEN 1 ELSE ${rateLimits.count} + 1 END`,
				lastRequest: sql<number>`CASE WHEN ${nowMs} - ${rateLimits.lastRequest} >= ${ACCOUNT_ACTION_WINDOW_MS} THEN ${nowMs} ELSE ${rateLimits.lastRequest} END`,
			},
		})
		.returning({
			count: rateLimits.count,
			lastRequest: rateLimits.lastRequest,
		})

	if (entry && entry.count > ACCOUNT_ACTION_MAX) {
		const elapsedMs = Math.max(0, nowMs - entry.lastRequest)
		const remainingMs = Math.max(1_000, ACCOUNT_ACTION_WINDOW_MS - elapsedMs)
		throw new TooManyRequestsError('Rate limit exceeded', Math.ceil(remainingMs / 1_000))
	}
}

export const AccountService = {
	exportZip: async (db: Db, userId: string): Promise<{ bytes: Uint8Array; filename: string }> => {
		await enforceAccountRateLimit(db, userId, 'export')

		const memberProjects = await db
			.select({
				id: projects.id,
				name: projects.name,
				isInbox: projects.isInbox,
				pinnedAt: projects.pinnedAt,
				archivedAt: projects.archivedAt,
				createdAt: projects.createdAt,
				updatedAt: projects.updatedAt,
			})
			.from(projects)
			.innerJoin(projectMembers, eq(projectMembers.projectId, projects.id))
			.where(
				andEqualActiveMembership(userId),
			)
			.orderBy(asc(projects.createdAt), asc(projects.id))

		const projectIds = memberProjects.map((project) => project.id)
		const allTasks =
			projectIds.length > 0
				? await db
						.select()
						.from(tasks)
						.where(inArray(tasks.projectId, projectIds))
						.orderBy(asc(tasks.position), asc(tasks.createdAt))
				: []
		const allNotes =
			projectIds.length > 0
				? await db
						.select()
						.from(notes)
						.where(inArray(notes.projectId, projectIds))
						.orderBy(asc(notes.createdAt), asc(notes.id))
				: []

		const usedPaths = new Set<string>()
		const entries: ZipEntryInput[] = []

		for (const project of memberProjects) {
			const folder = sanitizeZipSegment(project.name.toLowerCase(), 'project')
			const activeTasks = allTasks.filter((task) => task.projectId === project.id && task.deletedAt === null)
			const lines: string[] = [`# ${project.name}`, '']
			for (const status of ['doing', 'todo', 'done'] as const) {
				const topLevel = activeTasks.filter((task) => task.parentId === null && task.status === status)
				if (topLevel.length === 0) continue
				lines.push(`## ${status.toUpperCase()}`, '')
				for (const task of topLevel) {
					const marker = status === 'done' ? 'x' : ' '
					lines.push(`- [${marker}] ${task.title}`)
					if (task.description.trim().length > 0) {
						lines.push(`  ${task.description.replaceAll('\n', '\n  ')}`)
					}
					const subtasks = activeTasks.filter((subtask) => subtask.parentId === task.id)
					for (const subtask of subtasks) {
						const subMarker = subtask.status === 'done' ? 'x' : ' '
						lines.push(`  - [${subMarker}] ${subtask.title}`)
					}
				}
				lines.push('')
			}
			const readmePath = deduplicateZipPath(`${folder}/README.md`, usedPaths)
			entries.push({ path: readmePath, content: lines.join('\n') })

			const projectNotes = allNotes.filter((note) => note.projectId === project.id && note.deletedAt === null)
			for (const note of projectNotes) {
				const noteSlug = sanitizeZipSegment(note.title.toLowerCase(), 'note')
				const notePath = deduplicateZipPath(`${folder}/notes/${noteSlug}.md`, usedPaths)
				const frontmatter = [
					'---',
					`id: ${JSON.stringify(note.id)}`,
					`title: ${JSON.stringify(note.title)}`,
					`project: ${JSON.stringify(project.name)}`,
					`pinned: ${note.pinnedAt !== null}`,
					`updated_at: ${JSON.stringify(note.updatedAt.toISOString())}`,
					'---',
					'',
				].join('\n')
				entries.push({ path: notePath, content: `${frontmatter}${note.bodyMarkdown}` })
			}
		}

		entries.push({
			path: 'manifest.json',
			content: JSON.stringify(
				{
					exported_at: new Date().toISOString(),
					projects: memberProjects.length,
					tasks: allTasks.filter((task) => task.deletedAt === null).length,
					notes: allNotes.filter((note) => note.deletedAt === null).length,
				},
				null,
				2,
			),
		})

		const dateStamp = new Date().toISOString().slice(0, 10)
		return {
			bytes: buildZipArchive(entries),
			filename: `not-export-${dateStamp}.zip`,
		}
	},

	deleteAccount: async (db: Db, userId: string): Promise<DeleteAccountResponse> => {
		await enforceAccountRateLimit(db, userId, 'delete')
		return db.transaction(async (transaction) => {
			const ownedProjects = await transaction
				.select({ projectId: projectMembers.projectId })
				.from(projectMembers)
				.where(eq(projectMembers.userId, userId))
			const projectIds = ownedProjects.map((row) => row.projectId)

			await transaction.delete(noteRevisions).where(eq(noteRevisions.createdByUserId, userId))
			if (projectIds.length > 0) {
				await transaction.delete(taskNoteLinks).where(inArray(taskNoteLinks.projectId, projectIds))
				await transaction.delete(notes).where(inArray(notes.projectId, projectIds))
				await transaction.delete(tasks).where(inArray(tasks.projectId, projectIds))
			}
			await transaction.delete(agentActivityLog).where(eq(agentActivityLog.userId, userId))
			await transaction.delete(mcpIdempotencyKeys).where(eq(mcpIdempotencyKeys.userId, userId))
			await transaction.delete(projectMembers).where(eq(projectMembers.userId, userId))
			if (projectIds.length > 0) {
				await transaction.delete(projects).where(inArray(projects.id, projectIds))
			}
			await transaction.delete(apikeys).where(eq(apikeys.referenceId, userId))
			await transaction.delete(sessions).where(eq(sessions.userId, userId))
			await transaction.delete(accounts).where(eq(accounts.userId, userId))
			await transaction.delete(rateLimits).where(sql`${rateLimits.key} LIKE ${`%:${userId}`}`)
			await transaction.delete(users).where(eq(users.id, userId))

			return { deleted: true }
		})
	},
}

function andEqualActiveMembership(userId: string) {
	return sql`${projectMembers.userId} = ${userId} AND ${projectMembers.deletedAt} IS NULL AND ${projects.deletedAt} IS NULL`
}
