import { WEB_STRINGS } from '../lib/strings'

export function BrandMark({ size = 'md' }: { size?: 'sm' | 'md' | 'lg' }) {
	const dimension = size === 'sm' ? 28 : size === 'lg' ? 40 : 36
	const sizeClass = size === 'sm' ? 'size-7 shrink-0' : size === 'lg' ? 'size-10 shrink-0' : 'size-9 shrink-0'

	return (
		<svg
			xmlns="http://www.w3.org/2000/svg"
			viewBox="0 0 1024 1024"
			width={dimension}
			height={dimension}
			fill="none"
			role="img"
			aria-label={WEB_STRINGS.appName}
			className={sizeClass}
		>
			<rect width="1024" height="1024" rx="224" className="fill-primary" />
			<rect x="256" y="248" width="126" height="528" rx="63" className="fill-primary-foreground" />
			<rect x="642" y="248" width="126" height="528" rx="63" className="fill-primary-foreground" />
			<path
				d="M319 250 C348 250 374 264 391 288 L748 706 C766 729 750 776 705 776 C676 776 650 762 633 738 L276 320 C258 297 274 250 319 250 Z"
				className="fill-primary-soft opacity-90 dark:fill-accent"
			/>
		</svg>
	)
}
