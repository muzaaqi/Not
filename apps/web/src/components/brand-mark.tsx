import { WEB_STRINGS } from '../lib/strings'

export function BrandMark({ size = 'md' }: { size?: 'sm' | 'md' | 'lg' }) {
	if (size === 'sm') {
		return (
			<img
				src="/favicon.svg"
				alt={WEB_STRINGS.appName}
				width={32}
				height={32}
				className="size-8 shrink-0 rounded-lg"
			/>
		)
	}
	if (size === 'lg') {
		return (
			<img
				src="/favicon.svg"
				alt={WEB_STRINGS.appName}
				width={40}
				height={40}
				className="size-10 shrink-0 rounded-xl"
			/>
		)
	}
	return (
		<img
			src="/favicon.svg"
			alt={WEB_STRINGS.appName}
			width={36}
			height={36}
			className="size-9 shrink-0 rounded-xl"
		/>
	)
}
