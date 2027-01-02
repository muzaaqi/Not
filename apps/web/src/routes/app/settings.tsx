import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { useTheme } from '@not/ui/components/theme-provider'
import { createFileRoute, useNavigate } from '@tanstack/react-router'
import { LogOutIcon, MonitorIcon, MoonIcon, SunIcon } from 'lucide-react'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import { getAuthClient } from '../../lib/auth-client'
import { WEB_STRINGS } from '../../lib/strings'

export const Route = createFileRoute('/app/settings')({
	component: SettingsPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

function SettingsPage() {
	const navigate = useNavigate()
	const { theme, setTheme } = useTheme()
	const authClient = getAuthClient()
	const { data: session } = authClient.useSession()

	const handleSignOut = async () => {
		await authClient.signOut({
			fetchOptions: {
				onSuccess: () => {
					void navigate({ to: '/login', search: {} })
				},
			},
		})
	}

	return (
		<main className="mx-auto flex w-full max-w-3xl flex-col gap-6 p-6">
			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight">{WEB_STRINGS.settings.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.settings.subtitle}</p>
			</div>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.settings.accountTitle}</CardTitle>
					<CardDescription>{session?.user.email ?? ''}</CardDescription>
				</CardHeader>
				<CardContent>
					<div className="flex flex-wrap items-center justify-between gap-4">
						<span className="text-sm font-medium">{session?.user.name ?? ''}</span>
						<Button variant="outline" onClick={() => void handleSignOut()}>
							<LogOutIcon className="size-4" />
							{WEB_STRINGS.settings.signOut}
						</Button>
					</div>
				</CardContent>
			</Card>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.settings.appearanceTitle}</CardTitle>
					<CardDescription>{WEB_STRINGS.settings.appearanceDescription}</CardDescription>
				</CardHeader>
				<CardContent>
					<div className="flex flex-wrap gap-2">
						<Button
							variant={theme === 'system' ? 'default' : 'outline'}
							size="sm"
							onClick={() => setTheme('system')}
						>
							<MonitorIcon className="size-4" />
							{WEB_STRINGS.settings.themeSystem}
						</Button>
						<Button
							variant={theme === 'light' ? 'default' : 'outline'}
							size="sm"
							onClick={() => setTheme('light')}
						>
							<SunIcon className="size-4" />
							{WEB_STRINGS.settings.themeLight}
						</Button>
						<Button
							variant={theme === 'dark' ? 'default' : 'outline'}
							size="sm"
							onClick={() => setTheme('dark')}
						>
							<MoonIcon className="size-4" />
							{WEB_STRINGS.settings.themeDark}
						</Button>
					</div>
				</CardContent>
			</Card>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.settings.agentKeysTitle}</CardTitle>
					<CardDescription>{WEB_STRINGS.settings.agentKeysDescription}</CardDescription>
				</CardHeader>
			</Card>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.settings.connectedAppsTitle}</CardTitle>
					<CardDescription>{WEB_STRINGS.settings.connectedAppsDescription}</CardDescription>
				</CardHeader>
			</Card>
		</main>
	)
}
