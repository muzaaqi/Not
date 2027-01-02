import { Button } from '@not/ui/components/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import {
	Empty,
	EmptyContent,
	EmptyDescription,
	EmptyHeader,
	EmptyMedia,
	EmptyTitle,
} from '@not/ui/components/empty'
import { Skeleton } from '@not/ui/components/skeleton'
import { Link } from '@tanstack/react-router'
import { AlertCircleIcon, CompassIcon, RefreshCwIcon } from 'lucide-react'
import { ApiError } from '../lib/api-client'
import { WEB_STRINGS } from '../lib/strings'

function getSafeErrorMessage(error: unknown): string {
	if (error instanceof ApiError) {
		return error.message
	}
	return WEB_STRINGS.errors.genericMessage
}

export function RoutePendingSkeleton() {
	return (
		<div className="mx-auto flex w-full max-w-5xl flex-col gap-6 p-6">
			<div className="flex flex-col gap-2">
				<Skeleton className="h-8 w-48" />
				<Skeleton className="h-4 w-72" />
			</div>
			<div className="grid gap-4 md:grid-cols-2 lg:grid-cols-3">
				<Skeleton className="h-28 w-full" />
				<Skeleton className="h-28 w-full" />
				<Skeleton className="h-28 w-full" />
			</div>
		</div>
	)
}

export function RouteErrorView({
	error,
	reset,
	title = WEB_STRINGS.errors.genericTitle,
}: {
	error: unknown
	reset?: () => void
	title?: string
}) {
	return (
		<div className="mx-auto flex min-h-64 w-full max-w-lg items-center justify-center p-6">
			<Card className="w-full">
				<CardHeader>
					<div className="flex items-center gap-2 text-destructive">
						<AlertCircleIcon className="size-5 shrink-0" aria-hidden="true" />
						<CardTitle>{title}</CardTitle>
					</div>
					<CardDescription>{getSafeErrorMessage(error)}</CardDescription>
				</CardHeader>
				{reset ? (
					<CardContent>
						<Button variant="outline" onClick={() => reset()}>
							<RefreshCwIcon className="size-4" aria-hidden="true" />
							{WEB_STRINGS.errors.retry}
						</Button>
					</CardContent>
				) : null}
			</Card>
		</div>
	)
}

export function RouteNotFoundView({
	title = WEB_STRINGS.errors.notFoundTitle,
	description = WEB_STRINGS.errors.notFoundDescription,
	actionLabel = WEB_STRINGS.errors.goHome,
	actionTo = '/app',
}: {
	title?: string
	description?: string
	actionLabel?: string
	actionTo?: '/' | '/app' | '/login'
}) {
	return (
		<div className="mx-auto flex min-h-64 w-full max-w-lg items-center justify-center p-6">
			<Empty>
				<EmptyHeader>
					<EmptyMedia variant="icon">
						<CompassIcon aria-hidden="true" />
					</EmptyMedia>
					<EmptyTitle>{title}</EmptyTitle>
					<EmptyDescription>{description}</EmptyDescription>
				</EmptyHeader>
				<EmptyContent>
					<Button nativeButton={false} render={<Link to={actionTo} />}>
						{actionLabel}
					</Button>
				</EmptyContent>
			</Empty>
		</div>
	)
}
