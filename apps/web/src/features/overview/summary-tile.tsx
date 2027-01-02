import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription } from '@not/ui/components/card'
import { Skeleton } from '@not/ui/components/skeleton'
import { Link } from '@tanstack/react-router'
import { ChevronRightIcon, RefreshCwIcon } from 'lucide-react'
import type * as React from 'react'
import { WEB_STRINGS } from '../../lib/strings'

type SummaryTileProps = {
	tone: 'slate' | 'lavender' | 'sky'
	label: string
	icon: React.ReactNode
	count?: number
	hasMore?: boolean
	isPending?: boolean
	isError?: boolean
	errorLabel?: string
	onRetry?: () => void
	showChevron?: boolean
	to?: '/app/active'
	href?: string
}

function SummaryTileBody({
	label,
	icon,
	count,
	hasMore,
	isPending,
	isError,
	errorLabel,
	onRetry,
	showChevron,
}: Pick<
	SummaryTileProps,
	'label' | 'icon' | 'count' | 'hasMore' | 'isPending' | 'isError' | 'errorLabel' | 'onRetry' | 'showChevron'
>) {
	const formattedCount = count !== undefined ? (hasMore ? `${count}+` : String(count)) : '0'

	return (
		<CardContent>
			<div className="flex items-center justify-between gap-3">
				<div className="flex min-w-0 items-center gap-3">
					<span className="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-foreground/8 text-tile-foreground">
						{icon}
					</span>
					<div className="flex min-w-0 flex-col">
						<CardDescription>{label}</CardDescription>
						{isPending ? (
							<Skeleton className="mt-1 h-6 w-10" />
						) : isError ? (
							<div className="flex flex-wrap items-center gap-2 pt-0.5">
								<span className="text-xs font-medium text-tile-foreground">{errorLabel}</span>
								{onRetry ? (
									<Button variant="outline" size="xs" onClick={onRetry}>
										<RefreshCwIcon className="size-3" aria-hidden="true" />
										{WEB_STRINGS.sidebar.retry}
									</Button>
								) : null}
							</div>
						) : (
							<span className="text-2xl leading-tight font-bold tabular-nums text-tile-foreground">
								{formattedCount}
							</span>
						)}
					</div>
				</div>
				{showChevron && !isError ? (
					<ChevronRightIcon
						className="size-4 shrink-0 text-tile-foreground/70 transition-transform duration-150 group-hover:translate-x-0.5"
						aria-hidden="true"
					/>
				) : null}
			</div>
		</CardContent>
	)
}

export function SummaryTile(props: SummaryTileProps) {
	const card = (
		<Card tone={props.tone} size="sm" className="h-full">
			<SummaryTileBody
				label={props.label}
				icon={props.icon}
				count={props.count}
				hasMore={props.hasMore}
				isPending={props.isPending}
				isError={props.isError}
				errorLabel={props.errorLabel}
				onRetry={props.onRetry}
				showChevron={props.showChevron}
			/>
		</Card>
	)

	if (props.isError) {
		return card
	}

	if (props.to) {
		return (
			<Link
				to={props.to}
				className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
			>
				{card}
			</Link>
		)
	}

	return (
		<a
			href={props.href}
			className="group block rounded-4xl transition-transform duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring active:scale-99"
		>
			{card}
		</a>
	)
}
