import {
	Dialog,
	DialogContent,
	DialogDescription,
	DialogFooter,
	DialogHeader,
	DialogTitle,
} from '@not/ui/components/dialog'
import {
	Drawer,
	DrawerContent,
	DrawerDescription,
	DrawerFooter,
	DrawerHeader,
	DrawerTitle,
} from '@not/ui/components/drawer'
import { ScrollArea } from '@not/ui/components/scroll-area'
import { useIsMobile } from '@not/ui/hooks/use-mobile'
import type * as React from 'react'

type ResponsiveOverlayProps = {
	open: boolean
	onOpenChange: (open: boolean) => void
	title: string
	description?: string
	children: React.ReactNode
	footer?: React.ReactNode
}

export function ResponsiveOverlay({
	open,
	onOpenChange,
	title,
	description,
	children,
	footer,
}: ResponsiveOverlayProps) {
	const isMobile = useIsMobile()

	if (isMobile) {
		return (
			<Drawer open={open} onOpenChange={onOpenChange}>
				<DrawerContent>
					<DrawerHeader>
						<DrawerTitle>{title}</DrawerTitle>
						{description ? <DrawerDescription>{description}</DrawerDescription> : null}
					</DrawerHeader>
					<ScrollArea className="max-h-96 min-w-0">
						<div className="min-w-0 px-4 py-1.5">{children}</div>
					</ScrollArea>
					{footer ? <DrawerFooter>{footer}</DrawerFooter> : null}
				</DrawerContent>
			</Drawer>
		)
	}

	return (
		<Dialog open={open} onOpenChange={onOpenChange}>
			<DialogContent>
				<DialogHeader>
					<DialogTitle>{title}</DialogTitle>
					{description ? <DialogDescription>{description}</DialogDescription> : null}
				</DialogHeader>
				<ScrollArea className="max-h-128 min-w-0">
					<div className="min-w-0 py-1.5 pl-1.5 pr-3">{children}</div>
				</ScrollArea>
				{footer ? <DialogFooter>{footer}</DialogFooter> : null}
			</DialogContent>
		</Dialog>
	)
}
