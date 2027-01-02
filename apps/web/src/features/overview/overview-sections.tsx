import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardHeader, CardTitle } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { Link } from '@tanstack/react-router'
import { ChevronRightIcon, ClockIcon, FileTextIcon, FolderIcon, PlusIcon, RefreshCwIcon } from 'lucide-react'
import { AgentBadge, ProjectBadges, TaskProjectBadge } from '../../components/entity-badges'
import { ProjectIcon } from '../../components/project-icon'
import type { WebProject } from '../../lib/api-client'
import { stripMarkdownPreview } from '../../lib/markdown-preview'
import { WEB_STRINGS } from '../../lib/strings'

type ActiveTaskPreview = {
	id: string
	project_id: string
	title: string
	project_name: string
	project_icon: string | null
	created_by: 'human' | 'agent'
	created_by_label: string | null
}

type RecentNotePreview = {
	id: string
	project_id: string
	title: string
	body_preview: string
	is_context: boolean
	created_by: 'human' | 'agent'
	created_by_label: string | null
}

export function ProjectsSection({
	projects,
	showArchived,
	onToggleArchived,
	onNewProject,
}: {
	projects: readonly WebProject[]
	showArchived: boolean
	onToggleArchived: (includeArchived: boolean) => void
	onNewProject: () => void
}) {
	const visibleProjects = showArchived
		? projects.filter((project) => project.archived_at !== null)
		: projects.filter((project) => project.archived_at === null)

	return (
		<section id="projects" className="flex flex-col gap-3">
			<div className="flex flex-wrap items-center justify-between gap-2">
				<h2 className="text-base font-semibold tracking-tight">{WEB_STRINGS.overview.projectsHeading}</h2>
				<div className="flex items-center gap-2">
					<ToggleGroup
						variant="outline"
						size="sm"
						aria-label={WEB_STRINGS.overview.projectsHeading}
						value={[showArchived ? 'archived' : 'active']}
						onValueChange={(nextValues) => {
							const selected = nextValues[0]
							if (selected === 'active' || selected === 'archived') {
								onToggleArchived(selected === 'archived')
							}
						}}
					>
						<ToggleGroupItem value="active">{WEB_STRINGS.projectsManage.filterActive}</ToggleGroupItem>
						<ToggleGroupItem value="archived">{WEB_STRINGS.projectsManage.filterArchived}</ToggleGroupItem>
					</ToggleGroup>
					<Button size="sm" onClick={onNewProject}>
						<PlusIcon className="size-3.5" aria-hidden="true" />
						{WEB_STRINGS.projectsManage.newProject}
					</Button>
				</div>
			</div>

			{visibleProjects.length === 0 ? (
				<Empty>
					<EmptyHeader>
						<EmptyMedia variant="icon">
							<FolderIcon aria-hidden="true" />
						</EmptyMedia>
						<EmptyTitle>
							{showArchived ? WEB_STRINGS.projectsManage.archivedEmptyTitle : WEB_STRINGS.overview.emptyTitle}
						</EmptyTitle>
						<EmptyDescription>
							{showArchived
								? WEB_STRINGS.projectsManage.archivedEmptyDescription
								: WEB_STRINGS.overview.emptyDescription}
						</EmptyDescription>
					</EmptyHeader>
				</Empty>
			) : (
				<div className="grid gap-3 sm:grid-cols-2">
					{visibleProjects.map((project) => (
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
											<span
												className={
													project.color
														? 'flex size-9 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground'
														: 'flex size-9 shrink-0 items-center justify-center rounded-lg bg-muted text-foreground'
												}
											>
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
						</Link>
					))}
				</div>
			)}
		</section>
	)
}

export function InProgressSection({
	tasks,
	isPending,
	isError,
	onRetry,
}: {
	tasks: readonly ActiveTaskPreview[]
	isPending: boolean
	isError: boolean
	onRetry: () => void
}) {
	return (
		<section id="in-progress" className="flex flex-col gap-3">
			<div className="flex items-center justify-between gap-2">
				<h2 className="text-base font-semibold tracking-tight">{WEB_STRINGS.overview.inProgressLabel}</h2>
				{tasks.length > 0 ? (
					<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/app/active" />}>
						{WEB_STRINGS.overview.seeAll}
					</Button>
				) : null}
			</div>

			{isPending ? (
				<div className="flex flex-col gap-2">
					<Skeleton className="h-14 w-full" />
					<Skeleton className="h-14 w-full" />
				</div>
			) : isError ? (
				<div className="flex flex-wrap items-center gap-3">
					<span className="text-sm text-muted-foreground">{WEB_STRINGS.overview.inProgressError}</span>
					<Button variant="outline" size="sm" onClick={onRetry}>
						<RefreshCwIcon className="size-3.5" aria-hidden="true" />
						{WEB_STRINGS.sidebar.retry}
					</Button>
				</div>
			) : tasks.length === 0 ? (
				<Empty>
					<EmptyHeader>
						<EmptyMedia variant="icon">
							<ClockIcon aria-hidden="true" />
						</EmptyMedia>
						<EmptyTitle>{WEB_STRINGS.overview.inProgressEmptyTitle}</EmptyTitle>
						<EmptyDescription>{WEB_STRINGS.overview.inProgressEmptyDescription}</EmptyDescription>
					</EmptyHeader>
				</Empty>
			) : (
				<Card tone="default" size="sm">
					<div className="flex flex-col">
						{tasks.map((task, index) => (
							<div key={task.id}>
								{index > 0 ? <Separator /> : null}
								<Link
									to="/app/projects/$projectId"
									params={{ projectId: task.project_id }}
									search={{ tab: 'board', task: task.id }}
									className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 transition-colors hover:bg-muted/50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
								>
									<span className="truncate text-sm font-medium">{task.title}</span>
									<div className="flex flex-wrap items-center gap-1.5">
										<TaskProjectBadge projectName={task.project_name} projectIcon={task.project_icon} />
										{task.created_by === 'agent' ? <AgentBadge label={task.created_by_label} /> : null}
									</div>
								</Link>
							</div>
						))}
					</div>
				</Card>
			)}
		</section>
	)
}

export function RecentNotesSection({
	notes,
	projectNamesById,
	isPending,
	isError,
	onRetry,
}: {
	notes: readonly RecentNotePreview[]
	projectNamesById: ReadonlyMap<string, string>
	isPending: boolean
	isError: boolean
	onRetry: () => void
}) {
	return (
		<section id="recent-notes" className="flex flex-col gap-3 lg:col-span-5">
			<h2 className="text-base font-semibold tracking-tight">{WEB_STRINGS.overview.recentNotesLabel}</h2>

			{isPending ? (
				<div className="flex flex-col gap-2">
					<Skeleton className="h-20 w-full" />
					<Skeleton className="h-20 w-full" />
				</div>
			) : isError ? (
				<div className="flex flex-wrap items-center gap-3">
					<span className="text-sm text-muted-foreground">{WEB_STRINGS.overview.recentNotesError}</span>
					<Button variant="outline" size="sm" onClick={onRetry}>
						<RefreshCwIcon className="size-3.5" aria-hidden="true" />
						{WEB_STRINGS.sidebar.retry}
					</Button>
				</div>
			) : notes.length === 0 ? (
				<Empty>
					<EmptyHeader>
						<EmptyMedia variant="icon">
							<FileTextIcon aria-hidden="true" />
						</EmptyMedia>
						<EmptyTitle>{WEB_STRINGS.overview.recentNotesEmptyTitle}</EmptyTitle>
						<EmptyDescription>{WEB_STRINGS.overview.recentNotesEmptyDescription}</EmptyDescription>
					</EmptyHeader>
				</Empty>
			) : (
				<Card tone="default" size="sm">
					<div className="flex flex-col">
						{notes.map((note, index) => {
							const projectName = projectNamesById.get(note.project_id)
							const plainPreview = stripMarkdownPreview(note.body_preview)
							return (
								<div key={note.id}>
									{index > 0 ? <Separator /> : null}
									<Link
										to="/app/projects/$projectId"
										params={{ projectId: note.project_id }}
										search={{ tab: 'notes', note: note.id }}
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
											{note.created_by === 'agent' ? <AgentBadge label={note.created_by_label} /> : null}
										</div>
									</Link>
								</div>
							)
						})}
					</div>
				</Card>
			)}
		</section>
	)
}
