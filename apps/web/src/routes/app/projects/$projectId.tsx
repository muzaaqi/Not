import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { useQuery } from '@tanstack/react-query'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowLeftIcon, FolderIcon, InboxIcon } from 'lucide-react'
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

	return (
		<main className="mx-auto flex w-full max-w-5xl flex-col gap-6 p-6">
			<div>
				<Button variant="ghost" size="sm" render={<Link to="/app" />}>
					<ArrowLeftIcon className="size-4" />
					{WEB_STRINGS.project.backToOverview}
				</Button>
			</div>

			<div className="flex flex-wrap items-center gap-3">
				<span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-muted text-foreground">
					{project.icon ? (
						<span className="text-lg">{project.icon}</span>
					) : project.is_inbox ? (
						<InboxIcon className="size-5" />
					) : (
						<FolderIcon className="size-5" />
					)}
				</span>
				<h1 className="text-2xl font-semibold tracking-tight">{project.name}</h1>
				{project.is_inbox ? <Badge variant="secondary">{WEB_STRINGS.project.inboxBadge}</Badge> : null}
				{project.pinned_at ? <Badge variant="secondary">{WEB_STRINGS.project.pinnedBadge}</Badge> : null}
				{project.archived_at ? <Badge variant="outline">{WEB_STRINGS.project.archivedBadge}</Badge> : null}
			</div>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.project.phasePlaceholderTitle}</CardTitle>
					<CardDescription>{WEB_STRINGS.project.phasePlaceholderDescription}</CardDescription>
				</CardHeader>
			</Card>
		</main>
	)
}
