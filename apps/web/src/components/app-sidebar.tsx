import { Avatar, AvatarFallback, AvatarImage } from '@not/ui/components/avatar'
import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import {
	DropdownMenu,
	DropdownMenuContent,
	DropdownMenuGroup,
	DropdownMenuItem,
	DropdownMenuLabel,
	DropdownMenuSeparator,
	DropdownMenuTrigger,
} from '@not/ui/components/dropdown-menu'
import {
	Sidebar,
	SidebarContent,
	SidebarFooter,
	SidebarGroup,
	SidebarGroupContent,
	SidebarGroupLabel,
	SidebarHeader,
	SidebarMenu,
	SidebarMenuButton,
	SidebarMenuItem,
	SidebarMenuSkeleton,
	SidebarRail,
	SidebarSeparator,
} from '@not/ui/components/sidebar'
import { useQuery } from '@tanstack/react-query'
import { Link, useNavigate, useRouterState } from '@tanstack/react-router'
import {
	ChevronsUpDownIcon,
	ClockIcon,
	LayoutGridIcon,
	LogOutIcon,
	PlusIcon,
	RefreshCwIcon,
	SettingsIcon,
} from 'lucide-react'
import * as React from 'react'
import { ProjectFormOverlay } from '../features/projects/project-form-overlay'
import { projectsListQueryOptions } from '../features/projects/queries'
import { useSignOut } from '../hooks/use-sign-out'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'
import { getUserDisplayName, getUserInitial } from '../lib/user-display'
import { BrandMark } from './brand-mark'
import { ProjectIcon } from './project-icon'

export function AppSidebar() {
	const navigate = useNavigate()
	const authClient = getAuthClient()
	const { data: session } = authClient.useSession()
	const signOut = useSignOut()
	const pathname = useRouterState({ select: (state) => state.location.pathname })
	const [createProjectOpen, setCreateProjectOpen] = React.useState(false)

	const projectsQuery = useQuery(projectsListQueryOptions())

	const isOverviewActive = pathname === '/app' || pathname === '/app/'
	const isActiveTasksActive = pathname.startsWith('/app/active')
	const userDisplayName = getUserDisplayName(session?.user)
	const userEmail = session?.user.email ?? ''
	const userInitial = getUserInitial(userDisplayName)

	return (
		<Sidebar collapsible="icon">
			<SidebarHeader className="flex h-14 justify-center">
				<SidebarMenu>
					<SidebarMenuItem>
						<SidebarMenuButton size="lg" render={<Link to="/app" />}>
							<BrandMark size="sm" />
							<span className="truncate font-semibold">{WEB_STRINGS.appName}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
				</SidebarMenu>
			</SidebarHeader>
			<SidebarSeparator />

			<SidebarContent>
				<SidebarGroup>
					<SidebarGroupContent>
						<SidebarMenu>
							<SidebarMenuItem>
								<SidebarMenuButton
									isActive={isOverviewActive}
									tooltip={WEB_STRINGS.nav.overview}
									render={<Link to="/app" />}
								>
									<LayoutGridIcon aria-hidden="true" />
									<span>{WEB_STRINGS.nav.overview}</span>
								</SidebarMenuButton>
							</SidebarMenuItem>
							<SidebarMenuItem>
								<SidebarMenuButton
									isActive={isActiveTasksActive}
									tooltip={WEB_STRINGS.nav.active}
									render={<Link to="/app/active" />}
								>
									<ClockIcon aria-hidden="true" />
									<span>{WEB_STRINGS.nav.active}</span>
								</SidebarMenuButton>
							</SidebarMenuItem>
						</SidebarMenu>
					</SidebarGroupContent>
				</SidebarGroup>

				<SidebarSeparator />

				<SidebarGroup>
					<SidebarGroupLabel>
						<div className="flex w-full items-center justify-between gap-2">
							<span>{WEB_STRINGS.nav.projects}</span>
							<div className="flex items-center gap-1">
								{projectsQuery.data ? (
									<span className="tabular-nums text-muted-foreground">{projectsQuery.data.length}</span>
								) : null}
								<Button
									variant="ghost"
									size="icon-xs"
									aria-label={WEB_STRINGS.projectsManage.newProject}
									onClick={() => setCreateProjectOpen(true)}
								>
									<PlusIcon className="size-3.5" aria-hidden="true" />
								</Button>
							</div>
						</div>
					</SidebarGroupLabel>
					<SidebarGroupContent>
						<SidebarMenu>
							{projectsQuery.isPending ? (
								<>
									<SidebarMenuItem>
										<SidebarMenuSkeleton showIcon />
									</SidebarMenuItem>
									<SidebarMenuItem>
										<SidebarMenuSkeleton showIcon />
									</SidebarMenuItem>
									<SidebarMenuItem>
										<SidebarMenuSkeleton showIcon />
									</SidebarMenuItem>
									<SidebarMenuItem>
										<SidebarMenuSkeleton showIcon />
									</SidebarMenuItem>
								</>
							) : projectsQuery.isError ? (
								<SidebarMenuItem>
									<div className="flex flex-col gap-2 px-2 py-1 text-xs text-muted-foreground">
										<span>{WEB_STRINGS.sidebar.errorProjects}</span>
										<Button variant="outline" size="sm" onClick={() => void projectsQuery.refetch()}>
											<RefreshCwIcon className="size-3" aria-hidden="true" />
											{WEB_STRINGS.sidebar.retry}
										</Button>
									</div>
								</SidebarMenuItem>
							) : projectsQuery.data.length === 0 ? (
								<SidebarMenuItem>
									<span className="block px-2 py-1 text-xs text-muted-foreground">
										{WEB_STRINGS.sidebar.emptyProjects}
									</span>
								</SidebarMenuItem>
							) : (
								projectsQuery.data.map((project) => {
									const isActive = pathname === `/app/projects/${project.id}`
									return (
										<SidebarMenuItem key={project.id}>
											<SidebarMenuButton
												isActive={isActive}
												tooltip={project.name}
												render={<Link to="/app/projects/$projectId" params={{ projectId: project.id }} />}
											>
												<ProjectIcon project={project} size="sm" />
												<span className="truncate">{project.name}</span>
												{project.created_by === 'agent' ? (
													<Badge variant="agent">{WEB_STRINGS.overview.agentBadge}</Badge>
												) : null}
											</SidebarMenuButton>
										</SidebarMenuItem>
									)
								})
							)}
						</SidebarMenu>
					</SidebarGroupContent>
				</SidebarGroup>
			</SidebarContent>

			<SidebarFooter>
				<SidebarMenu>
					<SidebarMenuItem>
						<DropdownMenu>
							<DropdownMenuTrigger render={<SidebarMenuButton size="lg" tooltip={userDisplayName} />}>
								<Avatar size="sm">
									{session?.user.image ? (
										<AvatarImage src={session.user.image} alt={userDisplayName} />
									) : null}
									<AvatarFallback>{userInitial}</AvatarFallback>
								</Avatar>
								<div className="grid flex-1 text-left text-xs leading-tight">
									<span className="truncate font-medium">{userDisplayName}</span>
									{userEmail && userEmail !== userDisplayName ? (
										<span className="truncate text-muted-foreground">{userEmail}</span>
									) : null}
								</div>
								<ChevronsUpDownIcon className="ml-auto size-4" aria-hidden="true" />
							</DropdownMenuTrigger>
							<DropdownMenuContent side="top" align="start" sideOffset={8}>
								<DropdownMenuGroup>
									<DropdownMenuLabel>
										<div className="flex flex-col gap-0.5">
											<span className="font-medium text-foreground">{userDisplayName}</span>
											{userEmail && userEmail !== userDisplayName ? (
												<span className="text-muted-foreground">{userEmail}</span>
											) : null}
										</div>
									</DropdownMenuLabel>
								</DropdownMenuGroup>
								<DropdownMenuSeparator />
								<DropdownMenuItem render={<Link to="/app/settings" />}>
									<SettingsIcon aria-hidden="true" />
									<span>{WEB_STRINGS.nav.settings}</span>
								</DropdownMenuItem>
								<DropdownMenuSeparator />
								<DropdownMenuItem variant="destructive" onClick={() => void signOut()}>
									<LogOutIcon aria-hidden="true" />
									<span>{WEB_STRINGS.nav.signOut}</span>
								</DropdownMenuItem>
							</DropdownMenuContent>
						</DropdownMenu>
					</SidebarMenuItem>
				</SidebarMenu>
			</SidebarFooter>

			<SidebarRail />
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
		</Sidebar>
	)
}
