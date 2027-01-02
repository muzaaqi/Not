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
import { WEB_STRINGS } from '../lib/strings'
import { createWebQueryClient } from '../router'

import appCss from '../styles.css?url'

const FAVICON_DATA_URL =
	'data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 64 64%22%3E%3Crect width=%2264%22 height=%2264%22 rx=%2216%22 fill=%22%233a5a8c%22/%3E%3Ctext x=%2250%25%22 y=%2254%25%22 text-anchor=%22middle%22 dominant-baseline=%22middle%22 font-family=%22sans-serif%22 font-size=%2236%22 font-weight=%22700%22 fill=%22%23fcfcfc%22%3EN%3C/text%3E%3C/svg%3E'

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
				href: FAVICON_DATA_URL,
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
