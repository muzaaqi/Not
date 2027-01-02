import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import {
	BotIcon,
	ChevronRightIcon,
	ClockIcon,
	FileTextIcon,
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
import { stripMarkdownPreview } from '../../lib/markdown-preview'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/')({
	component: OverviewPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

const MAX_PREVIEW_ITEMS = 6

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
				<Link
					to="/app/active"
					className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
				>
					<Card tone="slate" size="sm" className="h-full">
						<CardContent>
							<div className="flex items-center justify-between gap-3">
								<div className="flex min-w-0 items-center gap-3">
									<span className="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground">
										<ClockIcon className="size-4 shrink-0" aria-hidden="true" />
									</span>
									<div className="flex min-w-0 flex-col">
										<CardDescription>{WEB_STRINGS.overview.inProgressLabel}</CardDescription>
										{activeTasksQuery.isPending ? (
											<Skeleton className="mt-1 h-6 w-10" />
										) : activeTasksQuery.isError ? (
											<span className="text-xs font-medium text-tile-foreground">
												{WEB_STRINGS.overview.inProgressError}
											</span>
										) : (
											<span className="text-2xl leading-tight font-bold tabular-nums text-tile-foreground">
												{activeTasksQuery.data.items.length}
											</span>
										)}
									</div>
								</div>
								<ChevronRightIcon
									className="size-4 shrink-0 text-tile-foreground/70 transition-transform duration-150 group-hover:translate-x-0.5"
									aria-hidden="true"
								/>
							</div>
						</CardContent>
					</Card>
				</Link>

				<a
					href="#projects"
					className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
				>
					<Card tone="lavender" size="sm" className="h-full">
						<CardContent>
							<div className="flex items-center justify-between gap-3">
								<div className="flex min-w-0 items-center gap-3">
									<span className="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground">
										<FolderKanbanIcon className="size-4 shrink-0" aria-hidden="true" />
									</span>
									<div className="flex min-w-0 flex-col">
										<CardDescription>{WEB_STRINGS.overview.projectCountLabel}</CardDescription>
										<span className="text-2xl leading-tight font-bold tabular-nums text-tile-foreground">
											{projects.length}
										</span>
									</div>
								</div>
							</div>
						</CardContent>
					</Card>
				</a>

				<a
					href="#recent-notes"
					className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
				>
					<Card tone="sky" size="sm" className="h-full">
						<CardContent>
							<div className="flex items-center justify-between gap-3">
								<div className="flex min-w-0 items-center gap-3">
									<span className="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground">
										<NotebookPenIcon className="size-4 shrink-0" aria-hidden="true" />
									</span>
									<div className="flex min-w-0 flex-col">
										<CardDescription>{WEB_STRINGS.overview.recentNotesLabel}</CardDescription>
										{recentNotesQuery.isPending ? (
											<Skeleton className="mt-1 h-6 w-10" />
										) : recentNotesQuery.isError ? (
											<span className="text-xs font-medium text-tile-foreground">
												{WEB_STRINGS.overview.recentNotesError}
											</span>
										) : (
											<span className="text-2xl leading-tight font-bold tabular-nums text-tile-foreground">
												{recentNotesQuery.data.items.length}
											</span>
										)}
									</div>
								</div>
							</div>
						</CardContent>
					</Card>
				</a>
			</section>

			<div className="grid items-start gap-8 lg:grid-cols-12">
				<div className="flex flex-col gap-8 lg:col-span-7">
					<section id="projects" className="flex flex-col gap-3">
						<h2 className="text-base font-semibold tracking-tight">{WEB_STRINGS.overview.projectsHeading}</h2>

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
							<div className="grid gap-3 sm:grid-cols-2">
								{projects.map((project) => (
									<Link
										key={project.id}
										to="/app/projects/$projectId"
										params={{ projectId: project.id }}
										className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
									>
										<Card tone={project.color ?? 'default'} size="sm" className="h-full">
											<CardHeader>
												<div className="flex items-center justify-between gap-2">
													<div className="flex min-w-0 items-center gap-2.5">
														<span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-muted text-foreground">
															<ProjectIcon project={project} size="md" />
														</span>
														<CardTitle>
															<span className="block truncate">{project.name}</span>
														</CardTitle>
													</div>
													<ChevronRightIcon
														className="size-4 shrink-0 text-muted-foreground transition-transform duration-150 group-hover:translate-x-0.5"
														aria-hidden="true"
													/>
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

					<section id="in-progress" className="flex flex-col gap-3">
						<div className="flex items-center justify-between gap-2">
							<h2 className="text-base font-semibold tracking-tight">
								{WEB_STRINGS.overview.inProgressLabel}
							</h2>
							{visibleActiveTasks.length > 0 ? (
								<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/app/active" />}>
									{WEB_STRINGS.overview.seeAll}
								</Button>
							) : null}
						</div>

						{activeTasksQuery.isPending ? (
							<div className="flex flex-col gap-2">
								<Skeleton className="h-14 w-full" />
								<Skeleton className="h-14 w-full" />
							</div>
						) : activeTasksQuery.isError ? (
							<div className="flex flex-wrap items-center gap-3">
								<span className="text-sm text-muted-foreground">{WEB_STRINGS.overview.inProgressError}</span>
								<Button variant="outline" size="sm" onClick={() => void activeTasksQuery.refetch()}>
									<RefreshCwIcon className="size-3.5" aria-hidden="true" />
									{WEB_STRINGS.sidebar.retry}
								</Button>
							</div>
						) : visibleActiveTasks.length === 0 ? (
							<Card tone="default" size="sm">
								<CardContent>
									<div className="flex items-center gap-3 py-1">
										<span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-muted text-muted-foreground">
											<ClockIcon className="size-4" aria-hidden="true" />
										</span>
										<div className="flex min-w-0 flex-col gap-0.5">
											<span className="text-sm font-medium">{WEB_STRINGS.overview.inProgressEmptyTitle}</span>
											<span className="text-xs text-muted-foreground">
												{WEB_STRINGS.overview.inProgressEmptyDescription}
											</span>
										</div>
									</div>
								</CardContent>
							</Card>
						) : (
							<Card tone="default" size="sm">
								<div className="flex flex-col">
									{visibleActiveTasks.map((task, index) => (
										<div key={task.id}>
											{index > 0 ? <Separator /> : null}
											<Link
												to="/app/projects/$projectId"
												params={{ projectId: task.project_id }}
												className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 transition-colors hover:bg-muted/50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
											>
												<span className="truncate text-sm font-medium">{task.title}</span>
												<div className="flex flex-wrap items-center gap-1.5">
													<Badge variant="secondary">
														<FolderIcon className="size-3" aria-hidden="true" />
														{task.project_name}
													</Badge>
													{task.created_by === 'agent' ? (
														<Badge variant="agent">
															<BotIcon className="size-3" aria-hidden="true" />
															{task.created_by_label ?? WEB_STRINGS.overview.agentBadge}
														</Badge>
													) : null}
												</div>
											</Link>
										</div>
									))}
								</div>
							</Card>
						)}
					</section>
				</div>

				<section id="recent-notes" className="flex flex-col gap-3 lg:col-span-5">
					<h2 className="text-base font-semibold tracking-tight">{WEB_STRINGS.overview.recentNotesLabel}</h2>

					{recentNotesQuery.isPending ? (
						<div className="flex flex-col gap-2">
							<Skeleton className="h-20 w-full" />
							<Skeleton className="h-20 w-full" />
						</div>
					) : recentNotesQuery.isError ? (
						<div className="flex flex-wrap items-center gap-3">
							<span className="text-sm text-muted-foreground">{WEB_STRINGS.overview.recentNotesError}</span>
							<Button variant="outline" size="sm" onClick={() => void recentNotesQuery.refetch()}>
								<RefreshCwIcon className="size-3.5" aria-hidden="true" />
								{WEB_STRINGS.sidebar.retry}
							</Button>
						</div>
					) : visibleNotes.length === 0 ? (
						<Card tone="default" size="sm">
							<CardContent>
								<div className="flex items-center gap-3 py-1">
									<span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-muted text-muted-foreground">
										<FileTextIcon className="size-4" aria-hidden="true" />
									</span>
									<div className="flex min-w-0 flex-col gap-0.5">
										<span className="text-sm font-medium">{WEB_STRINGS.overview.recentNotesEmptyTitle}</span>
										<span className="text-xs text-muted-foreground">
											{WEB_STRINGS.overview.recentNotesEmptyDescription}
										</span>
									</div>
								</div>
							</CardContent>
						</Card>
					) : (
						<Card tone="default" size="sm">
							<div className="flex flex-col">
								{visibleNotes.map((note, index) => {
									const projectName = projectNamesById.get(note.project_id)
									const plainPreview = stripMarkdownPreview(note.body_preview)
									return (
										<div key={note.id}>
											{index > 0 ? <Separator /> : null}
											<Link
												to="/app/projects/$projectId"
												params={{ projectId: note.project_id }}
												className="group flex flex-col gap-1.5 px-4 py-3 transition-colors hover:bg-muted/50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
											>
												<div className="flex items-center justify-between gap-2">
													<span className="truncate text-sm font-medium">{note.title}</span>
													<ChevronRightIcon
														className="size-4 shrink-0 text-muted-foreground transition-transform duration-150 group-hover:translate-x-0.5"
														aria-hidden="true"
													/>
												</div>
												{plainPreview ? (
													<p className="line-clamp-2 text-xs leading-relaxed text-muted-foreground">
														{plainPreview}
													</p>
												) : null}
												<div className="flex flex-wrap items-center gap-1.5 pt-0.5">
													{projectName ? <Badge variant="secondary">{projectName}</Badge> : null}
													{note.is_context ? (
														<Badge variant="primary-soft">{WEB_STRINGS.overview.contextBadge}</Badge>
													) : null}
													{note.created_by === 'agent' ? (
														<Badge variant="agent">
															<BotIcon className="size-3" aria-hidden="true" />
															{note.created_by_label ?? WEB_STRINGS.overview.agentBadge}
														</Badge>
													) : null}
												</div>
											</Link>
										</div>
									)
								})}
							</div>
						</Card>
					)}
				</section>
			</div>
		</main>
	)
}
