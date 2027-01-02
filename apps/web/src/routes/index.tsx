import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Separator } from '@not/ui/components/separator'
import { createFileRoute, Link } from '@tanstack/react-router'
import { ArrowRightIcon, BotIcon, CheckIcon } from 'lucide-react'
import { BrandMark } from '../components/brand-mark'
import { LandingPreview } from '../components/landing-preview'
import { RouteErrorView, RoutePendingSkeleton } from '../components/route-states'
import { ThemeToggle } from '../components/theme-toggle'
import { getAuthClient } from '../lib/auth-client'
import { WEB_STRINGS } from '../lib/strings'

export const Route = createFileRoute('/')({
	component: LandingPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function LandingPage() {
	const { data: session } = getAuthClient().useSession()
	const isAuthenticated = Boolean(session)

	return (
		<div className="flex min-h-screen flex-col bg-background text-foreground">
			<header className="sticky top-0 z-10 border-b bg-background/95">
				<div className="mx-auto flex h-16 w-full max-w-6xl items-center justify-between gap-4 px-4 sm:px-6 lg:px-8">
					<Link to="/" className="flex items-center gap-2.5">
						<BrandMark size="sm" />
						<span className="text-base font-semibold tracking-tight">{WEB_STRINGS.appName}</span>
					</Link>
					<nav className="flex items-center gap-2">
						<ThemeToggle />
						{isAuthenticated ? (
							<Button size="sm" nativeButton={false} render={<Link to="/app" />}>
								{WEB_STRINGS.landing.openApp}
								<ArrowRightIcon className="size-4" aria-hidden="true" />
							</Button>
						) : (
							<Button variant="outline" size="sm" nativeButton={false} render={<Link to="/login" />}>
								{WEB_STRINGS.landing.signIn}
							</Button>
						)}
					</nav>
				</div>
			</header>

			<main className="mx-auto flex w-full max-w-6xl flex-1 flex-col gap-16 px-4 py-12 sm:px-6 md:gap-24 md:py-20 lg:px-8">
				<section className="grid items-center gap-10 lg:grid-cols-12 lg:gap-12">
					<div className="flex flex-col gap-6 lg:col-span-6">
						<h1 className="text-3xl font-semibold tracking-tight text-balance sm:text-4xl lg:text-5xl">
							{WEB_STRINGS.landing.headline}
						</h1>
						<p className="max-w-xl text-base leading-relaxed text-muted-foreground sm:text-lg">
							{WEB_STRINGS.landing.subtitle}
						</p>
						<div className="flex flex-wrap items-center gap-3 pt-1">
							{isAuthenticated ? (
								<Button size="lg" nativeButton={false} render={<Link to="/app" />}>
									{WEB_STRINGS.landing.openApp}
									<ArrowRightIcon className="size-4" aria-hidden="true" />
								</Button>
							) : (
								<Button size="lg" nativeButton={false} render={<Link to="/login" />}>
									{WEB_STRINGS.landing.signInWithGoogle}
								</Button>
							)}
							<a
								href="#workflow"
								className="inline-flex h-11 items-center rounded-lg px-3 text-sm font-medium text-muted-foreground underline-offset-4 transition-colors hover:text-foreground hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
							>
								{WEB_STRINGS.landing.howItWorks}
							</a>
						</div>
					</div>

					<div className="lg:col-span-6">
						<LandingPreview />
					</div>
				</section>

				<Separator />

				<section id="workflow" className="flex flex-col gap-10">
					<div className="flex max-w-2xl flex-col gap-2">
						<h2 className="text-2xl font-semibold tracking-tight sm:text-3xl">
							{WEB_STRINGS.landing.workflowTitle}
						</h2>
						<p className="text-base text-muted-foreground">{WEB_STRINGS.landing.workflowSubtitle}</p>
					</div>

					<div className="grid gap-10 md:grid-cols-2 md:gap-12">
						<div className="flex flex-col gap-4">
							<h3 className="text-lg font-semibold">{WEB_STRINGS.landing.humanColumnTitle}</h3>
							<ul className="flex flex-col gap-3">
								{WEB_STRINGS.landing.humanPoints.map((point) => (
									<li
										key={point}
										className="flex items-start gap-2.5 text-sm leading-relaxed text-muted-foreground"
									>
										<CheckIcon className="mt-0.5 size-4 shrink-0 text-primary" aria-hidden="true" />
										<span>{point}</span>
									</li>
								))}
							</ul>
						</div>

						<div className="flex flex-col gap-4">
							<div className="flex items-center gap-2.5">
								<h3 className="text-lg font-semibold">{WEB_STRINGS.landing.agentColumnTitle}</h3>
								<Badge variant="agent">
									<BotIcon className="size-3" aria-hidden="true" />
									{WEB_STRINGS.landing.agentTag}
								</Badge>
							</div>
							<ul className="flex flex-col gap-3">
								{WEB_STRINGS.landing.agentPoints.map((point) => (
									<li
										key={point}
										className="flex items-start gap-2.5 text-sm leading-relaxed text-muted-foreground"
									>
										<CheckIcon className="mt-0.5 size-4 shrink-0 text-agent" aria-hidden="true" />
										<span>{point}</span>
									</li>
								))}
							</ul>
						</div>
					</div>
				</section>

				<Separator />

				<section className="flex flex-col gap-6">
					<h2 className="text-xl font-semibold tracking-tight sm:text-2xl">
						{WEB_STRINGS.landing.platformsTitle}
					</h2>
					<div className="flex flex-col">
						<Separator />
						{WEB_STRINGS.landing.platforms.map((platform) => (
							<div key={platform.name}>
								<div className="grid gap-2 py-5 sm:grid-cols-12 sm:items-baseline sm:gap-4">
									<div className="flex items-center gap-2.5 sm:col-span-4">
										<span className="text-base font-medium">{platform.name}</span>
										<Badge variant={platform.status === 'Live' ? 'agent' : 'secondary'}>
											{platform.status}
										</Badge>
									</div>
									<p className="text-sm leading-relaxed text-muted-foreground sm:col-span-8">
										{platform.detail}
									</p>
								</div>
								<Separator />
							</div>
						))}
					</div>
				</section>
			</main>

			<footer className="border-t">
				<div className="mx-auto flex w-full max-w-6xl flex-col gap-3 px-4 py-6 text-xs text-muted-foreground sm:flex-row sm:items-center sm:justify-between sm:px-6 lg:px-8">
					<div className="flex items-center gap-2">
						<span className="font-semibold text-foreground">{WEB_STRINGS.appName}</span>
						<span>{WEB_STRINGS.landing.footer}</span>
					</div>
					<Link
						to={isAuthenticated ? '/app' : '/login'}
						className="font-medium text-foreground underline-offset-4 hover:underline"
					>
						{isAuthenticated ? WEB_STRINGS.landing.openApp : WEB_STRINGS.landing.signIn}
					</Link>
				</div>
			</footer>
		</div>
	)
}
