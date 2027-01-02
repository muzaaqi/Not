import { Separator } from '@not/ui/components/separator'
import { SidebarInset, SidebarProvider, SidebarTrigger } from '@not/ui/components/sidebar'
import { useQueryClient } from '@tanstack/react-query'
import { createFileRoute, Outlet, useNavigate, useRouterState } from '@tanstack/react-router'
import * as React from 'react'
import { AppSidebar } from '../components/app-sidebar'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
import { getAuthClient, sanitizeRedirectPath } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export const Route = createFileRoute('/app')({
	component: AppLayout,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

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

	return (
		<SidebarProvider>
			<AppSidebar />
			<SidebarInset>
				<header className="flex h-14 shrink-0 items-center gap-2 border-b px-4">
					<SidebarTrigger aria-label={WEB_STRINGS.nav.toggleSidebar} />
					<Separator orientation="vertical" className="mr-2 h-4" />
					<span className="text-sm font-medium text-muted-foreground">{WEB_STRINGS.appName}</span>
				</header>
				<div className="flex-1 overflow-auto">
					<Outlet />
				</div>
			</SidebarInset>
		</SidebarProvider>
	)
}
