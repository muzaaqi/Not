import { Button } from '@not/ui/components/button'
import { useTheme } from '@not/ui/components/theme-provider'
import { MoonIcon, SunIcon } from 'lucide-react'
import { WEB_STRINGS } from '../lib/strings'

export function ThemeToggle() {
	const { resolvedTheme, setTheme } = useTheme()
	const isDark = resolvedTheme === 'dark'
	const label = isDark ? WEB_STRINGS.nav.switchToLight : WEB_STRINGS.nav.switchToDark

	return (
		<Button
			variant="ghost"
			size="icon"
			aria-label={label}
			onClick={() => setTheme(isDark ? 'light' : 'dark')}
		>
			{isDark ? (
				<SunIcon className="size-4" aria-hidden="true" />
			) : (
				<MoonIcon className="size-4" aria-hidden="true" />
			)}
		</Button>
	)
}
