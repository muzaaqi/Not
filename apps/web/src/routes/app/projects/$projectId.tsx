import { Button } from '@not/ui/components/button'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowLeftIcon } from 'lucide-react'
import { ProjectBadges } from '../../../components/entity-badges'
import { ProjectIcon } from '../../../components/project-icon'
import { RouteErrorView, RouteNotFoundView, RoutePendingSkeleton } from '../../../components/route-states'
import { projectDetailQueryOptions } from '../../../features/projects/queries'
import { ApiError } from '../../../lib/api-client'
import { WEB_STRINGS } from '../../../lib/strings'

export const Route = createFileRoute('/app/projects/$projectId')({
	component: ProjectDetailPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function ProjectDetailPage() {
	const { projectId } = Route.useParams()
	const projectQuery = useQuery(projectDetailQueryOptions(projectId))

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

	return (
		<main className="flex w-full flex-col gap-6 p-4 sm:p-6 lg:p-8">
			<div>
				<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/app" />}>
					<ArrowLeftIcon className="size-4" aria-hidden="true" />
					{WEB_STRINGS.project.backToOverview}
				</Button>
			</div>

			<Card tone={project.color ?? 'default'}>
				<CardHeader>
					<div className="flex flex-wrap items-center gap-3">
						<span className={iconBoxClassName}>
							<ProjectIcon project={project} size="lg" />
						</span>
						<h1 className="text-2xl font-semibold tracking-tight">{project.name}</h1>
					</div>
					<div className="flex flex-wrap items-center gap-2 pt-2">
						<ProjectBadges
							isInbox={project.is_inbox}
							pinnedAt={project.pinned_at}
							archivedAt={project.archived_at}
							createdBy={project.created_by}
							createdByLabel={project.created_by_label}
						/>
					</div>
				</CardHeader>
			</Card>

			<Card tone="default">
				<CardHeader>
					<CardTitle>{WEB_STRINGS.project.phasePlaceholderTitle}</CardTitle>
					<CardDescription>{WEB_STRINGS.project.phasePlaceholderDescription}</CardDescription>
				</CardHeader>
			</Card>
		</main>
	)
}
