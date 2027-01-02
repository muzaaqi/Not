import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Skeleton } from '@not/ui/components/skeleton'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import {
	BotIcon,
	ClockIcon,
	FolderIcon,
	FolderKanbanIcon,
	InboxIcon,
	NotebookPenIcon,
	PinIcon,
	RefreshCwIcon,
} from 'lucide-react'
import { ProjectIcon } from '../../components/project-icon'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import { activeTasksQueryOptions, recentNotesQueryOptions } from '../../features/overview/queries'
import { projectsListQueryOptions } from '../../features/projects/queries'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/')({
	component: OverviewPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function OverviewPage() {
	const projectsQuery = useQuery(projectsListQueryOptions())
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

	return (
		<main className="mx-auto flex w-full max-w-6xl flex-col gap-8 p-4 sm:p-6 lg:p-8">
			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight sm:text-3xl">{WEB_STRINGS.overview.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.overview.subtitle}</p>
			</div>

			<section className="grid gap-3 md:grid-cols-2">
				<Card tone="slate" className="h-full justify-between">
					<CardHeader>
						<div className="flex items-center justify-between gap-2">
							<CardDescription>{WEB_STRINGS.overview.inProgressLabel}</CardDescription>
							<ClockIcon className="size-4 shrink-0" aria-hidden="true" />
						</div>
						<CardTitle>
							{activeTasksQuery.isPending ? (
								<Skeleton className="h-10 w-16" />
							) : activeTasksQuery.isError ? (
								<div className="flex flex-wrap items-center gap-3 pt-1">
									<span className="text-sm font-normal">{WEB_STRINGS.overview.inProgressError}</span>
									<Button variant="secondary" size="sm" onClick={() => void activeTasksQuery.refetch()}>
										<RefreshCwIcon className="size-3.5" aria-hidden="true" />
										{WEB_STRINGS.sidebar.retry}
									</Button>
								</div>
							) : (
								<span className="text-4xl font-semibold tabular-nums">
									{activeTasksQuery.data.items.length}
								</span>
							)}
						</CardTitle>
						<CardDescription>{WEB_STRINGS.overview.inProgressHint}</CardDescription>
					</CardHeader>
				</Card>

				<div className="grid gap-3">
					<Card tone="lavender" size="sm">
						<CardHeader>
							<div className="flex items-center justify-between gap-2">
								<CardDescription>{WEB_STRINGS.overview.projectCountLabel}</CardDescription>
								<FolderKanbanIcon className="size-4 shrink-0" aria-hidden="true" />
							</div>
							<CardTitle>
								<span className="text-3xl font-semibold tabular-nums">{projects.length}</span>
							</CardTitle>
						</CardHeader>
					</Card>

					<Card tone="sky" size="sm">
						<CardHeader>
							<div className="flex items-center justify-between gap-2">
								<CardDescription>{WEB_STRINGS.overview.recentNotesLabel}</CardDescription>
								<NotebookPenIcon className="size-4 shrink-0" aria-hidden="true" />
							</div>
							<CardTitle>
								{recentNotesQuery.isPending ? (
									<Skeleton className="h-9 w-12" />
								) : recentNotesQuery.isError ? (
									<div className="flex flex-wrap items-center gap-2 pt-1">
										<span className="text-xs font-normal">{WEB_STRINGS.overview.recentNotesError}</span>
										<Button variant="secondary" size="sm" onClick={() => void recentNotesQuery.refetch()}>
											<RefreshCwIcon className="size-3" aria-hidden="true" />
											{WEB_STRINGS.sidebar.retry}
										</Button>
									</div>
								) : (
									<span className="text-3xl font-semibold tabular-nums">
										{recentNotesQuery.data.items.length}
									</span>
								)}
							</CardTitle>
						</CardHeader>
					</Card>
				</div>
			</section>

			<section className="flex flex-col gap-4">
				<h2 className="text-lg font-semibold tracking-tight">{WEB_STRINGS.overview.projectsHeading}</h2>

				{projects.length === 0 ? (
					<Empty>
						<EmptyHeader>
							<EmptyMedia variant="icon">
								<FolderIcon aria-hidden="true" />
							</EmptyMedia>
							<EmptyTitle>{WEB_STRINGS.overview.emptyTitle}</EmptyTitle>
							<EmptyDescription>{WEB_STRINGS.overview.emptyDescription}</EmptyDescription>
						</EmptyHeader>
					</Empty>
				) : (
					<div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
						{projects.map((project) => (
							<Link
								key={project.id}
								to="/app/projects/$projectId"
								params={{ projectId: project.id }}
								className="block rounded-2xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
							>
								<Card tone={project.color ?? 'default'} className="h-full">
									<CardHeader>
										<div className="flex items-start justify-between gap-2">
											<div className="flex min-w-0 items-center gap-2.5">
												<span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-background/70 text-foreground">
													<ProjectIcon project={project} size="md" />
												</span>
												<CardTitle>
													<span className="block truncate">{project.name}</span>
												</CardTitle>
											</div>
										</div>
										<div className="flex flex-wrap items-center gap-1.5 pt-2">
											{project.is_inbox ? (
												<Badge variant="secondary">
													<InboxIcon className="size-3" aria-hidden="true" />
													{WEB_STRINGS.overview.inboxBadge}
												</Badge>
											) : null}
											{project.pinned_at ? (
												<Badge variant="primary-soft">
													<PinIcon className="size-3" aria-hidden="true" />
													{WEB_STRINGS.overview.pinnedBadge}
												</Badge>
											) : null}
											{project.created_by === 'agent' ? (
												<Badge variant="agent">
													<BotIcon className="size-3" aria-hidden="true" />
													{project.created_by_label ?? WEB_STRINGS.overview.agentBadge}
												</Badge>
											) : null}
										</div>
									</CardHeader>
								</Card>
							</Link>
						))}
					</div>
				)}
			</section>
		</main>
	)
}
