import { cva, type VariantProps } from 'class-variance-authority'
import { cn } from 'cn'
import type * as React from 'react'

const cardVariants = cva(
	'group/card flex flex-col gap-(--card-spacing) overflow-hidden rounded-2xl border py-(--card-spacing) text-sm transition-colors duration-150 [--card-spacing:--spacing(6)] has-[>img:first-child]:pt-0 data-[size=sm]:[--card-spacing:--spacing(4)] *:[img:first-child]:rounded-t-2xl *:[img:last-child]:rounded-b-2xl',
	{
		variants: {
			tone: {
				default: 'border-border bg-card text-card-foreground',
				hero: 'border-primary bg-primary text-primary-foreground',
				slate: 'border-transparent bg-tile-1 text-tile-foreground',
				lavender: 'border-transparent bg-tile-2 text-tile-foreground',
				sky: 'border-transparent bg-tile-3 text-tile-foreground',
				sage: 'border-transparent bg-success-soft text-success-soft-foreground',
				amber: 'border-transparent bg-warning-soft text-warning-soft-foreground',
				rose: 'border-transparent bg-rose-soft text-rose-soft-foreground',
			},
		},
		defaultVariants: {
			tone: 'default',
		},
	},
)

export type CardTone = NonNullable<VariantProps<typeof cardVariants>['tone']>

function Card({
	className,
	size = 'default',
	tone = 'default',
	...props
}: React.ComponentProps<'div'> & { size?: 'default' | 'sm' } & VariantProps<typeof cardVariants>) {
	return (
		<div
			data-slot="card"
			data-size={size}
			data-tone={tone}
			className={cn(cardVariants({ tone }), className)}
			{...props}
		/>
	)
}

function CardHeader({ className, ...props }: React.ComponentProps<'div'>) {
	return (
		<div
			data-slot="card-header"
			className={cn(
				'group/card-header @container/card-header grid auto-rows-min items-start gap-1.5 rounded-t-2xl px-(--card-spacing) has-data-[slot=card-action]:grid-cols-[1fr_auto] has-data-[slot=card-description]:grid-rows-[auto_auto] [.border-b]:pb-(--card-spacing)',
				className,
			)}
			{...props}
		/>
	)
}

function CardTitle({ className, ...props }: React.ComponentProps<'div'>) {
	return (
		<div data-slot="card-title" className={cn('font-heading text-base font-medium', className)} {...props} />
	)
}

function CardDescription({ className, ...props }: React.ComponentProps<'div'>) {
	return (
		<div
			data-slot="card-description"
			className={cn(
				'text-sm text-muted-foreground group-data-[tone=amber]/card:text-warning-soft-foreground/85 group-data-[tone=hero]/card:text-primary-foreground/85 group-data-[tone=lavender]/card:text-tile-foreground/80 group-data-[tone=rose]/card:text-rose-soft-foreground/85 group-data-[tone=sage]/card:text-success-soft-foreground/85 group-data-[tone=sky]/card:text-tile-foreground/80 group-data-[tone=slate]/card:text-tile-foreground/80',
				className,
			)}
			{...props}
		/>
	)
}

function CardAction({ className, ...props }: React.ComponentProps<'div'>) {
	return (
		<div
			data-slot="card-action"
			className={cn('col-start-2 row-span-2 row-start-1 self-start justify-self-end', className)}
			{...props}
		/>
	)
}

function CardContent({ className, ...props }: React.ComponentProps<'div'>) {
	return <div data-slot="card-content" className={cn('px-(--card-spacing)', className)} {...props} />
}

function CardFooter({ className, ...props }: React.ComponentProps<'div'>) {
	return (
		<div
			data-slot="card-footer"
			className={cn(
				'flex items-center rounded-b-2xl px-(--card-spacing) [.border-t]:pt-(--card-spacing)',
				className,
			)}
			{...props}
		/>
	)
}

export {
	Card,
	CardAction,
	CardContent,
	CardDescription,
	CardFooter,
	CardHeader,
	CardTitle,
	cardVariants,
}
