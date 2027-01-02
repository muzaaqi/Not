import { Avatar, AvatarFallback, AvatarImage } from '@not/ui/components/avatar'
import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { useTheme } from '@not/ui/components/theme-provider'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { createFileRoute } from '@tanstack/react-router'
import { CheckIcon, LogOutIcon, MonitorIcon, MoonIcon, SunIcon } from 'lucide-react'
import { RouteErrorView, RoutePendingSkeleton } from '../../components/route-states'
import { useSignOut } from '../../hooks/use-sign-out'
import { getAuthClient } from '../../lib/auth-client'
import { WEB_STRINGS } from '../../lib/strings'
import { getUserDisplayName, getUserInitial } from '../../lib/user-display'

export const Route = createFileRoute('/app/settings')({
	component: SettingsPage,
	pendingComponent: RoutePendingSkeleton,
	errorComponent: RouteErrorView,
})

const THEME_OPTIONS = [
	{ value: 'system', label: WEB_STRINGS.settings.themeSystem, Icon: MonitorIcon },
	{ value: 'light', label: WEB_STRINGS.settings.themeLight, Icon: SunIcon },
	{ value: 'dark', label: WEB_STRINGS.settings.themeDark, Icon: MoonIcon },
] as const

function SettingsPage() {
	const { theme, setTheme } = useTheme()
	const authClient = getAuthClient()
	const { data: session } = authClient.useSession()
	const signOut = useSignOut()

	const userDisplayName = getUserDisplayName(session?.user)
	const userEmail = session?.user.email || WEB_STRINGS.sidebar.userFallback
	const userInitial = getUserInitial(userDisplayName)
	const activeTheme = theme ?? 'system'

	return (
		<main className="flex w-full max-w-3xl flex-col gap-6 p-4 sm:p-6 lg:p-8">
			<div className="flex flex-col gap-1">
				<h1 className="text-2xl font-semibold tracking-tight">{WEB_STRINGS.settings.title}</h1>
				<p className="text-sm text-muted-foreground">{WEB_STRINGS.settings.subtitle}</p>
			</div>

			<Card>
				<CardHeader>
					<CardTitle>{WEB_STRINGS.settings.accountTitle}</CardTitle>
					<CardDescription>{userEmail}</CardDescription>
				</CardHeader>
				<CardContent>
					<div className="flex flex-wrap items-center justify-between gap-4">
						<div className="flex min-w-0 items-center gap-3">
							<Avatar>
								{session?.user.image ? <AvatarImage src={session.user.image} alt={userDisplayName} /> : null}
								<AvatarFallback>{userInitial}</AvatarFallback>
							</Avatar>
							<span className="truncate text-sm font-medium">{userDisplayName}</span>
						</div>
						<Button variant="outline" onClick={() => void signOut()}>
							<LogOutIcon className="size-4" aria-hidden="true" />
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
					<ToggleGroup
						variant="outline"
						value={[activeTheme]}
						onValueChange={(nextValues) => {
							const nextTheme = nextValues[0]
							if (nextTheme === 'system' || nextTheme === 'light' || nextTheme === 'dark') {
								setTheme(nextTheme)
							}
						}}
					>
						{THEME_OPTIONS.map((option) => {
							const isSelected = activeTheme === option.value
							const OptionIcon = option.Icon
							return (
								<ToggleGroupItem key={option.value} value={option.value} aria-label={option.label}>
									<OptionIcon className="size-4" aria-hidden="true" />
									{option.label}
									{isSelected ? <CheckIcon className="size-4" aria-hidden="true" /> : null}
								</ToggleGroupItem>
							)
						})}
					</ToggleGroup>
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
