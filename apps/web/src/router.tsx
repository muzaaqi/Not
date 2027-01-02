import { QueryClient } from '@tanstack/react-query'
import { createRouter as createTanStackRouter } from '@tanstack/react-router'
import { RouteErrorView, RouteNotFoundView, RoutePendingSkeleton } from './components/route-states'
import { routeTree } from './routeTree.gen'

export function createWebQueryClient(): QueryClient {
	return new QueryClient({
		defaultOptions: {
			queries: {
				staleTime: 30_000,
				retry: 1,
				refetchOnWindowFocus: false,
			},
		},
	})
}

export function getRouter() {
	const router = createTanStackRouter({
		routeTree,
		scrollRestoration: true,
		defaultPreload: 'intent',
		defaultPreloadStaleTime: 0,
		defaultPendingComponent: RoutePendingSkeleton,
		defaultErrorComponent: RouteErrorView,
		defaultNotFoundComponent: () => <RouteNotFoundView />,
	})

	return router
}

declare module '@tanstack/react-router' {
	interface Register {
		router: ReturnType<typeof getRouter>
	}
}
