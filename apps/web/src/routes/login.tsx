import { Alert, AlertDescription } from '@not/ui/components/alert'
import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { createFileRoute, Link, useNavigate } from '@tanstack/react-router'
import { AlertCircleIcon, ArrowLeftIcon } from 'lucide-react'
import * as React from 'react'
import { BrandMark } from '../components/brand-mark'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
import { ThemeToggle } from '../components/theme-toggle'
import { buildAuthCallbackUrl, getAuthClient, sanitizeRedirectPath } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

type LoginSearch = {
	redirect?: string
	error?: string
}

export const Route = createFileRoute('/login')({
	validateSearch: (search: Record<string, unknown>): LoginSearch => ({
		redirect: typeof search.redirect === 'string' ? search.redirect : undefined,
		error: typeof search.error === 'string' ? search.error : undefined,
	}),
	component: LoginPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function LoginPage() {
	const search = Route.useSearch()
	const navigate = useNavigate()
	const authClient = getAuthClient()
	const { data: session, isPending } = authClient.useSession()
	const [isSubmitting, setIsSubmitting] = React.useState(false)
	const [submitError, setSubmitError] = React.useState<string | null>(null)

	const targetPath = sanitizeRedirectPath(search.redirect, '/app')

	React.useEffect(() => {
		if (!isPending && session) {
			void navigate({ href: targetPath, replace: true })
		}
	}, [isPending, navigate, session, targetPath])

	const handleGoogleSignIn = async () => {
		setSubmitError(null)
		setIsSubmitting(true)
		try {
			const origin = window.location.origin
			await authClient.signIn.social({
				provider: 'google',
				callbackURL: buildAuthCallbackUrl(origin, targetPath),
				errorCallbackURL: buildAuthCallbackUrl(origin, '/login?error=auth_failed'),
			})
		} catch {
			setSubmitError(WEB_STRINGS.login.errorGeneric)
			setIsSubmitting(false)
		}
	}

	const errorMessage = submitError ?? (search.error ? WEB_STRINGS.login.errorGeneric : null)

	return (
		<div className="flex min-h-screen flex-col bg-background text-foreground">
			<header className="border-b">
				<div className="mx-auto flex h-16 w-full max-w-6xl items-center justify-between px-4 sm:px-6 lg:px-8">
					<Link to="/" className="flex items-center gap-2.5">
						<BrandMark size="sm" />
						<span className="text-base font-semibold tracking-tight">{WEB_STRINGS.appName}</span>
					</Link>
					<ThemeToggle />
				</div>
			</header>

			<main className="flex flex-1 flex-col items-center justify-center px-4 py-12 sm:px-6">
				<div className="flex w-full max-w-md flex-col gap-4">
					<Card tone="default">
						<CardHeader>
							<div className="mb-2 flex justify-center">
								<BrandMark size="lg" />
							</div>
							<CardTitle>
								<h1 className="text-center text-xl font-semibold tracking-tight">
									{WEB_STRINGS.login.title}
								</h1>
							</CardTitle>
							<CardDescription>
								<p className="text-center">{WEB_STRINGS.login.subtitle}</p>
							</CardDescription>
						</CardHeader>
						<CardContent>
							<div className="flex flex-col gap-4">
								{errorMessage ? (
									<Alert variant="destructive">
										<AlertCircleIcon className="size-4" aria-hidden="true" />
										<AlertDescription>{errorMessage}</AlertDescription>
									</Alert>
								) : null}
								<Button
									size="lg"
									className="w-full"
									disabled={isSubmitting || isPending}
									onClick={() => void handleGoogleSignIn()}
								>
									{isSubmitting ? WEB_STRINGS.login.signingIn : WEB_STRINGS.login.continueWithGoogle}
								</Button>
							</div>
						</CardContent>
					</Card>

					<div className="flex justify-center">
						<Button variant="ghost" size="sm" nativeButton={false} render={<Link to="/" />}>
							<ArrowLeftIcon className="size-4" aria-hidden="true" />
							{WEB_STRINGS.login.backToHome}
						</Button>
					</div>
				</div>
			</main>
		</div>
	)
}
