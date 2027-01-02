import { Button } from '@not/ui/components/button'
import { Card, CardHeader } from '@not/ui/components/card'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@not/ui/components/tabs'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowLeftIcon, FileTextIcon, KanbanSquareIcon } from 'lucide-react'
import { ProjectBadges } from '../../../components/entity-badges'
import { ProjectIcon } from '../../../components/project-icon'
import { RouteErrorView, RouteNotFoundView, RoutePendingSkeleton } from '../../../components/route-states'
import { NotesWorkspace } from '../../../features/notes/notes-workspace'
import { projectDetailQueryOptions } from '../../../features/projects/queries'
import { parseProjectWorkspaceSearch } from '../../../features/tasks/board-utils'
import { KanbanBoard } from '../../../features/tasks/kanban-board'
import { TaskDetailOverlay } from '../../../features/tasks/task-detail-overlay'
import { ApiError } from '../../../lib/api-client'
import { WEB_STRINGS } from '../../../lib/strings'
import { isValidUuid } from '../../../lib/validation'

export const Route = createFileRoute('/app/projects/$projectId')({
	validateSearch: parseProjectWorkspaceSearch,
	component: ProjectDetailPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function ProjectDetailPage() {
	const { projectId } = Route.useParams()
	const search = Route.useSearch()
	const navigate = Route.useNavigate()
	const isValidProject = isValidUuid(projectId)
	const projectQuery = useQuery({
		...projectDetailQueryOptions(projectId),
		enabled: isValidProject,
	})

	if (!isValidProject) {
		return (
			<RouteNotFoundView
				title={WEB_STRINGS.project.notFoundTitle}
				description={WEB_STRINGS.project.notFoundDescription}
				actionLabel={WEB_STRINGS.project.backToOverview}
				actionTo="/app"
			/>
		)
	}

	if (projectQuery.isPending) {
		return <RoutePendingSkeleton />
	}

	if (projectQuery.isError) {
		if (projectQuery.error instanceof ApiError && projectQuery.error.status === 404) {
			return (
				<RouteNotFoundView
					title={WEB_STRINGS.project.notFoundTitle}
					description={WEB_STRINGS.project.notFoundDescription}
					actionLabel={WEB_STRINGS.project.backToOverview}
					actionTo="/app"
				/>
			)
		}
		return (
			<RouteErrorView
				title={WEB_STRINGS.project.errorTitle}
				error={projectQuery.error}
				reset={() => void projectQuery.refetch()}
			/>
		)
	}

	const project = projectQuery.data
	const iconBoxClassName = project.color
		? 'flex size-10 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground'
		: 'flex size-10 shrink-0 items-center justify-center rounded-lg bg-muted text-foreground'

	const activeTab = search.tab ?? 'board'

	return (
		<main className="flex w-full flex-col gap-6 p-4 sm:p-6 lg:p-8">
			<div>
				<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/app" />}>
					<ArrowLeftIcon className="size-4" aria-hidden="true" />
					{WEB_STRINGS.project.backToOverview}
				</Button>
			</div>

			<Card tone={project.color ?? 'default'} size="sm">
				<CardHeader>
					<div className="flex flex-wrap items-center justify-between gap-3">
						<div className="flex min-w-0 items-center gap-3">
							<span className={iconBoxClassName}>
								<ProjectIcon project={project} size="lg" />
							</span>
							<h1 className="truncate text-2xl font-semibold tracking-tight">{project.name}</h1>
						</div>
						<div className="flex flex-wrap items-center gap-2">
							<ProjectBadges
								isInbox={project.is_inbox}
								pinnedAt={project.pinned_at}
								archivedAt={project.archived_at}
								createdBy={project.created_by}
								createdByLabel={project.created_by_label}
							/>
						</div>
					</div>
				</CardHeader>
			</Card>

			<Tabs
				value={activeTab}
				onValueChange={(nextTab) => {
					const resolvedTab = nextTab === 'notes' ? 'notes' : 'board'
					void navigate({
						search: (previous) => ({
							tab: resolvedTab,
							note: resolvedTab === 'notes' ? previous.note : undefined,
						}),
					})
				}}
			>
				<TabsList>
					<TabsTrigger value="board">
						<KanbanSquareIcon className="size-4" aria-hidden="true" />
						{WEB_STRINGS.project.tabBoard}
					</TabsTrigger>
					<TabsTrigger value="notes">
						<FileTextIcon className="size-4" aria-hidden="true" />
						{WEB_STRINGS.project.tabNotes}
					</TabsTrigger>
				</TabsList>

				<TabsContent value="board">
					<KanbanBoard
						projectId={projectId}
						onSelectTask={(taskId) => {
							void navigate({
								search: (previous) => ({ ...previous, tab: 'board', task: taskId }),
							})
						}}
					/>
				</TabsContent>

				<TabsContent value="notes">
					<NotesWorkspace
						projectId={projectId}
						selectedNoteId={search.note}
						onSelectNote={(noteId) => {
							void navigate({
								search: { tab: 'notes', note: noteId },
							})
						}}
						onClearNote={() => {
							void navigate({
								search: { tab: 'notes' },
							})
						}}
						onOpenTask={(taskId) => {
							void navigate({
								search: { tab: 'board', task: taskId },
							})
						}}
					/>
				</TabsContent>
			</Tabs>

			<TaskDetailOverlay
				projectId={projectId}
				taskId={search.task ?? null}
				open={Boolean(search.task)}
				onOpenChange={(open) => {
					if (!open) {
						void navigate({
							search: (previous) => ({ tab: previous.tab, note: previous.note }),
						})
					}
				}}
				onOpenNote={(noteId) => {
					void navigate({
						search: { tab: 'notes', note: noteId },
					})
				}}
			/>
		</main>
	)
}
