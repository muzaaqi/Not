import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowLeftIcon, BotIcon, ClockIcon, FolderIcon } from 'lucide-react'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import { activeTasksQueryOptions } from '../../features/overview/queries'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/active')({
	component: ActiveTasksPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function ActiveTasksPage() {
	const activeTasksQuery = useQuery(activeTasksQueryOptions())

	if (activeTasksQuery.isPending) {
		return <RoutePendingSkeleton />
	}

	if (activeTasksQuery.isError) {
		return (
			<RouteErrorView
				title={WEB_STRINGS.active.errorTitle}
				error={activeTasksQuery.error}
				reset={() => void activeTasksQuery.refetch()}
			/>
		)
	}

	const tasks = activeTasksQuery.data.items

	return (
		<main className="flex w-full max-w-5xl flex-col gap-6 p-4 sm:p-6 lg:p-8">
			<div>
				<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/app" />}>
					<ArrowLeftIcon className="size-4" aria-hidden="true" />
					{WEB_STRINGS.active.backToOverview}
				</Button>
			</div>

			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight sm:text-3xl">{WEB_STRINGS.active.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.active.subtitle}</p>
			</div>

			{tasks.length === 0 ? (
				<Empty>
					<EmptyHeader>
						<EmptyMedia variant="icon">
							<ClockIcon aria-hidden="true" />
						</EmptyMedia>
						<EmptyTitle>{WEB_STRINGS.active.emptyTitle}</EmptyTitle>
						<EmptyDescription>{WEB_STRINGS.active.emptyDescription}</EmptyDescription>
					</EmptyHeader>
				</Empty>
			) : (
				<div className="flex flex-col gap-3">
					{tasks.map((task) => (
						<Link
							key={task.id}
							to="/app/projects/$projectId"
							params={{ projectId: task.project_id }}
							className="block rounded-4xl focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
						>
							<Card tone={task.color ?? 'default'} size="sm">
								<CardHeader>
									<div className="flex flex-wrap items-center justify-between gap-2">
										<CardTitle>
											<span className="block truncate">{task.title}</span>
										</CardTitle>
										<div className="flex flex-wrap items-center gap-1.5">
											<Badge variant="secondary">
												{task.project_icon ? (
													<span>{task.project_icon}</span>
												) : (
													<FolderIcon className="size-3" aria-hidden="true" />
												)}
												{task.project_name}
											</Badge>
											{task.created_by === 'agent' ? (
												<Badge variant="agent">
													<BotIcon className="size-3" aria-hidden="true" />
													{task.created_by_label ?? WEB_STRINGS.overview.agentBadge}
												</Badge>
											) : null}
										</div>
									</div>
									{task.description ? <CardDescription>{task.description}</CardDescription> : null}
								</CardHeader>
							</Card>
						</Link>
					))}
				</div>
			)}
		</main>
	)
}
