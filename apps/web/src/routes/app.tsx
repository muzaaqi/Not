import { Button } from '@not/ui/components/button'
import { ScrollArea } from '@not/ui/components/scroll-area'
import { Separator } from '@not/ui/components/separator'
import { SidebarInset, SidebarProvider, SidebarTrigger } from '@not/ui/components/sidebar'
import { createFileRoute, Outlet, useNavigate, useRouterState } from '@tanstack/react-router'
import { SearchIcon } from 'lucide-react'
import * as React from 'react'
import { AppSidebar } from '../components/app-sidebar'
import { GlobalSearchDialog } from '../components/global-search-dialog'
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
	const authClient = getAuthClient()
	const { data: session, isPending } = authClient.useSession()
	const location = useRouterState({ select: (state) => state.location })
	const [searchOpen, setSearchOpen] = React.useState(false)

	React.useEffect(() => {
		function handleKeyDown(event: KeyboardEvent) {
			if (event.isComposing || event.defaultPrevented) {
				return
			}
			const target = event.target
			if (
				target instanceof HTMLElement &&
				(target.isContentEditable ||
					target.tagName === 'INPUT' ||
					target.tagName === 'TEXTAREA' ||
					target.tagName === 'SELECT')
			) {
				return
			}
			if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') {
				event.preventDefault()
				setSearchOpen((previous) => !previous)
			}
		}
		window.addEventListener('keydown', handleKeyDown)
		return () => window.removeEventListener('keydown', handleKeyDown)
	}, [])

	const hasRedirectedRef = React.useRef(false)

	React.useEffect(() => {
		if (isPending || session) {
			hasRedirectedRef.current = false
			return
		}
		if (hasRedirectedRef.current || !location.pathname.startsWith('/app')) {
			return
		}
		hasRedirectedRef.current = true
		const currentTarget = sanitizeRedirectPath(`${location.pathname}${location.searchStr ?? ''}`, '/app')
		void navigate({
			to: '/login',
			search: { redirect: currentTarget },
			replace: true,
		})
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
					<div className="flex items-center gap-2">
						<Button
							variant="outline"
							size="sm"
							onClick={() => setSearchOpen(true)}
							aria-label={WEB_STRINGS.search.title}
						>
							<SearchIcon className="size-3.5" aria-hidden="true" />
							<span className="hidden sm:inline">{WEB_STRINGS.search.triggerLabel}</span>
							<kbd className="hidden rounded bg-muted px-1.5 py-0.5 font-mono text-xs text-muted-foreground sm:inline">
								{WEB_STRINGS.search.shortcutHint}
							</kbd>
						</Button>
						<ThemeToggle />
					</div>
				</header>
				<ScrollArea className="flex-1">
					<Outlet />
				</ScrollArea>
			</SidebarInset>
			<GlobalSearchDialog open={searchOpen} onOpenChange={setSearchOpen} />
		</SidebarProvider>
	)
}
