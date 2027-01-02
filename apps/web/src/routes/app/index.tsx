import { Badge } from '@not/ui/components/badge'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Skeleton } from '@not/ui/components/skeleton'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import { FolderIcon, InboxIcon } from 'lucide-react'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import { projectsListQueryOptions } from '../../features/projects/queries'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/')({
	component: OverviewPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function OverviewPage() {
	const projectsQuery = useQuery(projectsListQueryOptions())

	if (projectsQuery.isPending) {
		return (
			<div className="mx-auto flex w-full max-w-5xl flex-col gap-6 p-6">
				<div className="flex flex-col gap-2">
					<Skeleton className="h-8 w-40" />
					<Skeleton className="h-4 w-64" />
				</div>
				<div className="grid gap-4 md:grid-cols-2 lg:grid-cols-3">
					<Skeleton className="h-28 w-full" />
					<Skeleton className="h-28 w-full" />
					<Skeleton className="h-28 w-full" />
				</div>
			</div>
		)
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
		<main className="mx-auto flex w-full max-w-5xl flex-col gap-6 p-6">
			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight">{WEB_STRINGS.overview.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.overview.subtitle}</p>
			</div>

			<div className="grid gap-4 md:grid-cols-3">
				<Card>
					<CardHeader>
						<CardDescription>{WEB_STRINGS.overview.projectCountLabel}</CardDescription>
						<CardTitle>
							<span className="text-3xl">{projects.length}</span>
						</CardTitle>
					</CardHeader>
				</Card>
			</div>

			{projects.length === 0 ? (
				<Empty>
					<EmptyHeader>
						<EmptyMedia variant="icon">
							<FolderIcon />
						</EmptyMedia>
						<EmptyTitle>{WEB_STRINGS.overview.emptyTitle}</EmptyTitle>
						<EmptyDescription>{WEB_STRINGS.overview.emptyDescription}</EmptyDescription>
					</EmptyHeader>
				</Empty>
			) : (
				<section className="grid gap-4 md:grid-cols-2 lg:grid-cols-3">
					{projects.map((project) => (
						<Link
							key={project.id}
							to="/app/projects/$projectId"
							params={{ projectId: project.id }}
							className="block rounded-2xl focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
						>
							<Card className="h-full">
								<CardHeader>
									<div className="flex items-center justify-between gap-2">
										<div className="flex min-w-0 items-center gap-2.5">
											<span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-muted text-foreground">
												{project.icon ? (
													<span className="text-base">{project.icon}</span>
												) : project.is_inbox ? (
													<InboxIcon className="size-4" />
												) : (
													<FolderIcon className="size-4" />
												)}
											</span>
											<CardTitle>
												<span className="block truncate">{project.name}</span>
											</CardTitle>
										</div>
										{project.is_inbox ? (
											<Badge variant="secondary">{WEB_STRINGS.overview.inboxBadge}</Badge>
										) : project.pinned_at ? (
											<Badge variant="secondary">{WEB_STRINGS.overview.pinnedBadge}</Badge>
										) : null}
									</div>
								</CardHeader>
							</Card>
						</Link>
					))}
				</section>
			)}
		</main>
	)
}
