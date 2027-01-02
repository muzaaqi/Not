import { useQuery } from '@tanstack/react-query'
import { createFileRoute, useNavigate } from '@tanstack/react-router'
import { ClockIcon, FolderKanbanIcon, NotebookPenIcon } from 'lucide-react'
import * as React from 'react'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import {
	InProgressSection,
	ProjectsSection,
	RecentNotesSection,
} from '../../features/overview/overview-sections'
import { activeTasksQueryOptions, recentNotesQueryOptions } from '../../features/overview/queries'
import { SummaryTile } from '../../features/overview/summary-tile'
import { ProjectFormOverlay } from '../../features/projects/project-form-overlay'
import { projectsListQueryOptions } from '../../features/projects/queries'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/')({
	component: OverviewPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

const MAX_PREVIEW_ITEMS = 6

function OverviewPage() {
	const navigate = useNavigate()
	const [showArchived, setShowArchived] = React.useState(false)
	const [createProjectOpen, setCreateProjectOpen] = React.useState(false)
	const projectsQuery = useQuery(projectsListQueryOptions({ includeArchived: showArchived }))
	const activeTasksQuery = useQuery(activeTasksQueryOptions())
	const recentNotesQuery = useQuery(recentNotesQueryOptions())

	if (projectsQuery.isPending) {
		return <RoutePendingSkeleton />
	}

	if (projectsQuery.isError) {
		return (
			<RouteErrorView
				title={WEB_STRINGS.overview.errorTitle}
				error={projectsQuery.error}
				reset={() => void projectsQuery.refetch()}
			/>
		)
	}

	const projects = projectsQuery.data
	const activeProjectsCount = projects.filter((project) => project.archived_at === null).length
	const projectNamesById = new Map(projects.map((project) => [project.id, project.name]))
	const visibleActiveTasks = activeTasksQuery.data?.items.slice(0, MAX_PREVIEW_ITEMS) ?? []
	const visibleNotes = recentNotesQuery.data?.items.slice(0, MAX_PREVIEW_ITEMS) ?? []

	return (
		<main className="flex w-full flex-col gap-8 p-4 sm:p-6 lg:p-8">
			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight sm:text-3xl">{WEB_STRINGS.overview.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.overview.subtitle}</p>
			</div>

			<section className="grid gap-3 sm:grid-cols-3">
				<SummaryTile
					tone="slate"
					label={WEB_STRINGS.overview.inProgressLabel}
					icon={<ClockIcon className="size-4 shrink-0" aria-hidden="true" />}
					count={activeTasksQuery.data?.items.length}
					hasMore={Boolean(activeTasksQuery.data?.next_cursor)}
					isPending={activeTasksQuery.isPending}
					isError={activeTasksQuery.isError}
					errorLabel={WEB_STRINGS.overview.inProgressError}
					onRetry={() => void activeTasksQuery.refetch()}
					showChevron
					to="/app/active"
				/>
				<SummaryTile
					tone="lavender"
					label={WEB_STRINGS.overview.projectCountLabel}
					icon={<FolderKanbanIcon className="size-4 shrink-0" aria-hidden="true" />}
					count={activeProjectsCount}
					href="#projects"
				/>
				<SummaryTile
					tone="sky"
					label={WEB_STRINGS.overview.recentNotesLabel}
					icon={<NotebookPenIcon className="size-4 shrink-0" aria-hidden="true" />}
					count={recentNotesQuery.data?.items.length}
					hasMore={Boolean(recentNotesQuery.data?.next_cursor)}
					isPending={recentNotesQuery.isPending}
					isError={recentNotesQuery.isError}
					errorLabel={WEB_STRINGS.overview.recentNotesError}
					onRetry={() => void recentNotesQuery.refetch()}
					href="#recent-notes"
				/>
			</section>

			<div className="grid items-start gap-8 lg:grid-cols-12">
				<div className="flex flex-col gap-8 lg:col-span-7">
					<ProjectsSection
						projects={projects}
						showArchived={showArchived}
						onToggleArchived={setShowArchived}
						onNewProject={() => setCreateProjectOpen(true)}
					/>
					<InProgressSection
						tasks={visibleActiveTasks}
						isPending={activeTasksQuery.isPending}
						isError={activeTasksQuery.isError}
						onRetry={() => void activeTasksQuery.refetch()}
					/>
				</div>

				<RecentNotesSection
					notes={visibleNotes}
					projectNamesById={projectNamesById}
					isPending={recentNotesQuery.isPending}
					isError={recentNotesQuery.isError}
					onRetry={() => void recentNotesQuery.refetch()}
				/>
			</div>

			<ProjectFormOverlay
				mode="create"
				open={createProjectOpen}
				onOpenChange={setCreateProjectOpen}
				onCreated={(created) => {
					void navigate({
						to: '/app/projects/$projectId',
						params: { projectId: created.id },
					})
				}}
			/>
		</main>
	)
}
