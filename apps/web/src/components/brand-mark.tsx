import { WEB_STRINGS } from '../lib/strings'

export function BrandMark({ size = 'md' }: { size?: 'sm' | 'md' | 'lg' }) {
	if (size === 'sm') {
		return (
			<span className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-primary text-sm font-bold text-primary-foreground">
				{WEB_STRINGS.brandMark}
			</span>
		)
	}
	if (size === 'lg') {
		return (
			<span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-primary text-base font-bold text-primary-foreground">
				{WEB_STRINGS.brandMark}
			</span>
		)
	}
	return (
		<span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-primary text-sm font-bold text-primary-foreground">
			{WEB_STRINGS.brandMark}
		</span>
	)
}
