import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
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
import { useTheme } from '@not/ui/components/theme-provider'
import { useQuery } from '@tanstack/react-query'
import { Link, useRouterState } from '@tanstack/react-router'
import { LayoutGridIcon, LogOutIcon, MoonIcon, RefreshCwIcon, SettingsIcon, SunIcon } from 'lucide-react'
import { projectsListQueryOptions } from '../features/projects/queries'
import { useSignOut } from '../hooks/use-sign-out'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'
import { BrandMark } from './brand-mark'
import { ProjectIcon } from './project-icon'

function getUserInitial(displayName: string): string {
	return displayName.trim().charAt(0).toUpperCase() || 'A'
}

export function AppSidebar() {
	const { resolvedTheme, setTheme } = useTheme()
	const authClient = getAuthClient()
	const { data: session } = authClient.useSession()
	const signOut = useSignOut()
	const pathname = useRouterState({ select: (state) => state.location.pathname })

	const projectsQuery = useQuery(projectsListQueryOptions())

	const isOverviewActive = pathname === '/app' || pathname === '/app/'
	const isSettingsActive = pathname.startsWith('/app/settings')

	const handleToggleTheme = () => {
		setTheme(resolvedTheme === 'dark' ? 'light' : 'dark')
	}

	const userDisplayName =
		session?.user.name?.trim() || session?.user.email || WEB_STRINGS.sidebar.userFallback
	const userEmail = session?.user.email ?? ''
	const userInitial = getUserInitial(userDisplayName)

	return (
		<Sidebar collapsible="icon">
			<SidebarHeader>
				<SidebarMenu>
					<SidebarMenuItem>
						<SidebarMenuButton size="lg" render={<Link to="/app" />}>
							<BrandMark size="sm" />
							<span className="truncate font-semibold">{WEB_STRINGS.appName}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
				</SidebarMenu>
			</SidebarHeader>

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
						</SidebarMenu>
					</SidebarGroupContent>
				</SidebarGroup>

				<SidebarSeparator />

				<SidebarGroup>
					<SidebarGroupLabel>
						<div className="flex w-full items-center justify-between gap-2">
							<span>{WEB_STRINGS.nav.projects}</span>
							{projectsQuery.data ? (
								<span className="tabular-nums text-muted-foreground">{projectsQuery.data.length}</span>
							) : null}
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
						<SidebarMenuButton
							isActive={isSettingsActive}
							tooltip={WEB_STRINGS.nav.settings}
							render={<Link to="/app/settings" />}
						>
							<SettingsIcon aria-hidden="true" />
							<span>{WEB_STRINGS.nav.settings}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
					<SidebarMenuItem>
						<SidebarMenuButton tooltip={WEB_STRINGS.nav.toggleTheme} onClick={handleToggleTheme}>
							{resolvedTheme === 'dark' ? <SunIcon aria-hidden="true" /> : <MoonIcon aria-hidden="true" />}
							<span>{WEB_STRINGS.nav.toggleTheme}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
				</SidebarMenu>
				<SidebarSeparator />
				<div className="flex items-center gap-2.5 px-2 py-1.5 group-data-[collapsible=icon]:hidden">
					{session?.user.image ? (
						<img
							src={session.user.image}
							alt={userDisplayName}
							width={28}
							height={28}
							className="size-7 shrink-0 rounded-full object-cover"
						/>
					) : (
						<span className="flex size-7 shrink-0 items-center justify-center rounded-full bg-primary-soft text-xs font-semibold text-primary-soft-foreground">
							{userInitial}
						</span>
					)}
					<div className="flex min-w-0 flex-col">
						<span className="truncate text-xs font-medium">{userDisplayName}</span>
						{userEmail && userEmail !== userDisplayName ? (
							<span className="truncate text-xs text-muted-foreground">{userEmail}</span>
						) : null}
					</div>
				</div>
				<SidebarMenu>
					<SidebarMenuItem>
						<SidebarMenuButton tooltip={WEB_STRINGS.nav.signOut} onClick={() => void signOut()}>
							<LogOutIcon aria-hidden="true" />
							<span>{WEB_STRINGS.nav.signOut}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
				</SidebarMenu>
			</SidebarFooter>

			<SidebarRail />
		</Sidebar>
	)
}
