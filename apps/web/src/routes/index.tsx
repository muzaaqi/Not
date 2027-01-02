import { Button } from '@not/ui/components/button'
import { Card, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowRightIcon, BotIcon, FileTextIcon, KanbanSquareIcon } from 'lucide-react'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export const Route = createFileRoute('/')({
	component: LandingPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

const FEATURE_ICONS = [KanbanSquareIcon, FileTextIcon, BotIcon] as const

function LandingPage() {
	const { data: session } = getAuthClient().useSession()
	const isAuthenticated = Boolean(session)

	return (
		<div className="flex min-h-screen flex-col bg-background text-foreground">
			<header className="border-b">
				<div className="mx-auto flex h-16 w-full max-w-5xl items-center justify-between px-6">
					<Link to="/" className="flex items-center gap-2.5">
						<span className="flex size-8 items-center justify-center rounded-lg bg-primary text-sm font-bold text-primary-foreground">
							{WEB_STRINGS.brandMark}
						</span>
						<span className="text-base font-semibold tracking-tight">{WEB_STRINGS.appName}</span>
					</Link>
					{isAuthenticated ? (
						<Button size="sm" render={<Link to="/app" />}>
							{WEB_STRINGS.landing.openApp}
							<ArrowRightIcon className="size-4" />
						</Button>
					) : (
						<Button variant="outline" size="sm" render={<Link to="/login" />}>
							{WEB_STRINGS.landing.signIn}
						</Button>
					)}
				</div>
			</header>

			<main className="mx-auto flex w-full max-w-5xl flex-1 flex-col justify-center gap-16 px-6 py-16 md:py-24">
				<section className="flex max-w-2xl flex-col gap-6">
					<h1 className="text-4xl font-semibold tracking-tight text-balance md:text-5xl">
						{WEB_STRINGS.landing.headline}
					</h1>
					<p className="text-base leading-relaxed text-muted-foreground md:text-lg">
						{WEB_STRINGS.landing.subtitle}
					</p>
					<div className="flex flex-wrap items-center gap-3 pt-2">
						{isAuthenticated ? (
							<Button size="lg" render={<Link to="/app" />}>
								{WEB_STRINGS.landing.openApp}
								<ArrowRightIcon className="size-4" />
							</Button>
						) : (
							<Button size="lg" render={<Link to="/login" />}>
								{WEB_STRINGS.landing.getStarted}
								<ArrowRightIcon className="size-4" />
							</Button>
						)}
					</div>
				</section>

				<section className="grid gap-4 md:grid-cols-3">
					{WEB_STRINGS.landing.features.map((feature, index) => {
						const Icon = FEATURE_ICONS[index] ?? KanbanSquareIcon
						return (
							<Card key={feature.title}>
								<CardHeader>
									<div className="mb-2 flex size-10 items-center justify-center rounded-xl bg-muted text-foreground">
										<Icon className="size-5" />
									</div>
									<CardTitle>{feature.title}</CardTitle>
									<CardDescription>{feature.description}</CardDescription>
								</CardHeader>
							</Card>
						)
					})}
				</section>
			</main>

			<footer className="border-t">
				<div className="mx-auto flex h-14 w-full max-w-5xl items-center justify-between px-6 text-xs text-muted-foreground">
					<span>{WEB_STRINGS.appName}</span>
					<span>{WEB_STRINGS.landing.footer}</span>
				</div>
			</footer>
		</div>
	)
}
