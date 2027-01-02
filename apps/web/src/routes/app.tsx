import { ScrollArea } from '@not/ui/components/scroll-area'
import { Separator } from '@not/ui/components/separator'
import { SidebarInset, SidebarProvider, SidebarTrigger } from '@not/ui/components/sidebar'
import { useQueryClient } from '@tanstack/react-query'
import { createFileRoute, Outlet, useNavigate, useRouterState } from '@tanstack/react-router'
import * as React from 'react'
import { AppSidebar } from '../components/app-sidebar'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
import { ThemeToggle } from '../components/theme-toggle'
import { getAuthClient, sanitizeRedirectPath } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export const Route = createFileRoute('/app')({
	component: AppLayout,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function getSectionTitle(pathname: string): string | null {
	if (pathname.startsWith('/app/settings')) {
		return WEB_STRINGS.nav.sectionSettings
	}
	if (pathname.startsWith('/app/active')) {
		return WEB_STRINGS.nav.sectionActive
	}
	if (pathname.startsWith('/app/projects/')) {
		return WEB_STRINGS.nav.sectionProject
	}
	return null
}

function AppLayout() {
	const navigate = useNavigate()
	const queryClient = useQueryClient()
	const authClient = getAuthClient()
	const { data: session, isPending } = authClient.useSession()
	const location = useRouterState({ select: (state) => state.location })
	const previousUserIdRef = React.useRef<string | undefined>(undefined)

	React.useEffect(() => {
		const currentUserId = session?.user.id
		if (previousUserIdRef.current && previousUserIdRef.current !== currentUserId) {
			queryClient.clear()
		}
		previousUserIdRef.current = currentUserId
	}, [queryClient, session?.user.id])

	React.useEffect(() => {
		if (!isPending && !session) {
			const currentTarget = sanitizeRedirectPath(`${location.pathname}${location.searchStr ?? ''}`, '/app')
			void navigate({
				to: '/login',
				search: { redirect: currentTarget },
				replace: true,
			})
		}
	}, [isPending, location.pathname, location.searchStr, navigate, session])

	if (isPending || !session) {
		return <RoutePendingSkeleton />
	}

	const sectionTitle = getSectionTitle(location.pathname)

	return (
		<SidebarProvider>
			<AppSidebar />
			<SidebarInset>
				<header className="flex h-14 shrink-0 items-center justify-between gap-2 border-b px-4">
					<div className="flex min-w-0 items-center gap-2">
						<SidebarTrigger aria-label={WEB_STRINGS.nav.toggleSidebar} />
						{sectionTitle ? (
							<>
								<Separator orientation="vertical" className="mr-1 h-4" />
								<span className="truncate text-sm font-medium text-foreground">{sectionTitle}</span>
							</>
						) : null}
					</div>
					<ThemeToggle />
				</header>
				<ScrollArea className="flex-1">
					<Outlet />
				</ScrollArea>
			</SidebarInset>
		</SidebarProvider>
	)
}
