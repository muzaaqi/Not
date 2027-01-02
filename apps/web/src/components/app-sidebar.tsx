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
import { Link, useNavigate, useRouterState } from '@tanstack/react-router'
import {
	FolderIcon,
	InboxIcon,
	LayoutGridIcon,
	LogOutIcon,
	MoonIcon,
	RefreshCwIcon,
	SettingsIcon,
	SunIcon,
} from 'lucide-react'
import { projectsListQueryOptions } from '../features/projects/queries'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export function AppSidebar() {
	const navigate = useNavigate()
	const { resolvedTheme, setTheme } = useTheme()
	const authClient = getAuthClient()
	const { data: session } = authClient.useSession()
	const pathname = useRouterState({ select: (state) => state.location.pathname })

	const projectsQuery = useQuery(projectsListQueryOptions())

	const isOverviewActive = pathname === '/app' || pathname === '/app/'
	const isSettingsActive = pathname.startsWith('/app/settings')

	const handleSignOut = async () => {
		await authClient.signOut({
			fetchOptions: {
				onSuccess: () => {
					void navigate({ to: '/login', search: {} })
				},
			},
		})
	}

	const handleToggleTheme = () => {
		setTheme(resolvedTheme === 'dark' ? 'light' : 'dark')
	}

	const userDisplayName =
		session?.user.name?.trim() || session?.user.email || WEB_STRINGS.sidebar.userFallback

	return (
		<Sidebar collapsible="icon">
			<SidebarHeader>
				<SidebarMenu>
					<SidebarMenuItem>
						<SidebarMenuButton size="lg" render={<Link to="/app" />}>
							<span className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-primary text-sm font-bold text-primary-foreground">
								{WEB_STRINGS.brandMark}
							</span>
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
									<LayoutGridIcon />
									<span>{WEB_STRINGS.nav.overview}</span>
								</SidebarMenuButton>
							</SidebarMenuItem>
						</SidebarMenu>
					</SidebarGroupContent>
				</SidebarGroup>

				<SidebarSeparator />

				<SidebarGroup>
					<SidebarGroupLabel>{WEB_STRINGS.nav.projects}</SidebarGroupLabel>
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
											<RefreshCwIcon className="size-3" />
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
												{project.icon ? (
													<span className="shrink-0 text-sm">{project.icon}</span>
												) : project.is_inbox ? (
													<InboxIcon />
												) : (
													<FolderIcon />
												)}
												<span>{project.name}</span>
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
							<SettingsIcon />
							<span>{WEB_STRINGS.nav.settings}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
					<SidebarMenuItem>
						<SidebarMenuButton tooltip={WEB_STRINGS.nav.toggleTheme} onClick={handleToggleTheme}>
							{resolvedTheme === 'dark' ? <SunIcon /> : <MoonIcon />}
							<span>{WEB_STRINGS.nav.toggleTheme}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
					<SidebarMenuItem>
						<SidebarMenuButton tooltip={WEB_STRINGS.nav.signOut} onClick={() => void handleSignOut()}>
							<LogOutIcon />
							<span className="truncate">{userDisplayName}</span>
						</SidebarMenuButton>
					</SidebarMenuItem>
				</SidebarMenu>
			</SidebarFooter>

			<SidebarRail />
		</Sidebar>
	)
}
