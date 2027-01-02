import { Alert, AlertDescription } from '@not/ui/components/alert'
import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { createFileRoute, Link, useNavigate } from '@tanstack/react-router'
import { AlertCircleIcon, ArrowLeftIcon } from 'lucide-react'
import * as React from 'react'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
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
		<main className="flex min-h-screen flex-col items-center justify-center bg-background p-6">
			<div className="flex w-full max-w-sm flex-col gap-4">
				<Card>
					<CardHeader className="items-center text-center">
						<div className="mb-2 flex size-10 items-center justify-center rounded-xl bg-primary text-base font-bold text-primary-foreground">
							{WEB_STRINGS.brandMark}
						</div>
						<CardTitle>{WEB_STRINGS.login.title}</CardTitle>
						<CardDescription>{WEB_STRINGS.login.subtitle}</CardDescription>
					</CardHeader>
					<CardContent>
						<div className="flex flex-col gap-4">
							{errorMessage ? (
								<Alert variant="destructive">
									<AlertCircleIcon className="size-4" />
									<AlertDescription>{errorMessage}</AlertDescription>
								</Alert>
							) : null}
							<Button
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
					<Button variant="ghost" size="sm" render={<Link to="/" />}>
						<ArrowLeftIcon className="size-4" />
						{WEB_STRINGS.login.backToHome}
					</Button>
				</div>
			</div>
		</main>
	)
}
