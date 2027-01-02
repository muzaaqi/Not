import { Toaster } from '@not/ui/components/sonner'
import { ThemeProvider } from '@not/ui/components/theme-provider'
import { TooltipProvider } from '@not/ui/components/tooltip'
import { TanStackDevtools } from '@tanstack/react-devtools'
import { QueryClientProvider } from '@tanstack/react-query'
import { ReactQueryDevtoolsPanel } from '@tanstack/react-query-devtools'
import { createRootRoute, HeadContent, Outlet, Scripts } from '@tanstack/react-router'
import { TanStackRouterDevtoolsPanel } from '@tanstack/react-router-devtools'
import * as React from 'react'
import { RouteErrorView, RouteNotFoundView, RoutePendingSkeleton } from '../components/route-states'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'
import { createWebQueryClient } from '../router'

import appCss from '../styles.css?url'

export const Route = createRootRoute({
	head: () => ({
		meta: [
			{
				charSet: 'utf-8',
			},
			{
				name: 'viewport',
				content: 'width=device-width, initial-scale=1',
			},
			{
				title: WEB_STRINGS.appName,
			},
		],
		links: [
			{
				rel: 'icon',
				type: 'image/svg+xml',
				href: '/favicon.svg',
			},
			{
				rel: 'icon',
				type: 'image/png',
				sizes: '32x32',
				href: '/favicon-32x32.png',
			},
			{
				rel: 'icon',
				href: '/favicon.ico',
			},
			{
				rel: 'apple-touch-icon',
				href: '/apple-touch-icon.png',
			},
			{
				rel: 'stylesheet',
				href: appCss,
			},
		],
	}),
	shellComponent: RootDocument,
	component: RootComponent,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
	notFoundComponent: () => <RouteNotFoundView />,
})

function RootComponent() {
	const [queryClient] = React.useState(() => createWebQueryClient())
	const authClient = getAuthClient()
	const { data: session, isPending } = authClient.useSession()
	const previousUserIdRef = React.useRef<string | undefined>(undefined)

	React.useEffect(() => {
		if (isPending) {
			return
		}
		const currentUserId = session?.user.id
		if (previousUserIdRef.current && previousUserIdRef.current !== currentUserId) {
			queryClient.clear()
		}
		previousUserIdRef.current = currentUserId
	}, [isPending, queryClient, session?.user.id])

	return (
		<QueryClientProvider client={queryClient}>
			<ThemeProvider attribute="class" defaultTheme="system" enableSystem disableTransitionOnChange>
				<TooltipProvider>
					<Outlet />
					<Toaster />
				</TooltipProvider>
			</ThemeProvider>
			{import.meta.env.DEV ? (
				<TanStackDevtools
					config={{
						position: 'bottom-right',
					}}
					plugins={[
						{
							name: 'Tanstack Router',
							render: <TanStackRouterDevtoolsPanel />,
						},
						{
							name: 'Tanstack Query',
							render: <ReactQueryDevtoolsPanel />,
						},
					]}
				/>
			) : null}
		</QueryClientProvider>
	)
}

function RootDocument({ children }: { children: React.ReactNode }) {
	return (
		<html lang="en" suppressHydrationWarning>
			<head>
				<HeadContent />
			</head>
			<body>
				{children}
				<Scripts />
			</body>
		</html>
	)
}
