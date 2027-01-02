import { Badge } from '@not/ui/components/badge'
import { Card, CardContent, CardHeader, CardTitle } from '@not/ui/components/card'
import { Separator } from '@not/ui/components/separator'
import { BotIcon, CheckCircle2Icon, CircleDotIcon, CircleIcon, FileTextIcon, FolderIcon } from 'lucide-react'
import { WEB_STRINGS } from '../lib/strings'

export function LandingPreview() {
	const { preview } = WEB_STRINGS.landing

	return (
		<Card tone="default" size="sm" aria-label={preview.projectLabel}>
			<CardHeader>
				<div className="flex items-center justify-between gap-3">
					<div className="flex min-w-0 items-center gap-2">
						<FolderIcon className="size-4 shrink-0 text-primary" aria-hidden="true" />
						<CardTitle>{preview.projectLabel}</CardTitle>
					</div>
					<div className="flex flex-wrap items-center gap-1.5">
						<Badge variant="secondary">
							<CircleIcon className="size-3" aria-hidden="true" />
							{preview.statusTodo}
						</Badge>
						<Badge variant="warning">
							<CircleDotIcon className="size-3" aria-hidden="true" />
							{preview.statusDoing}
						</Badge>
						<Badge variant="success">
							<CheckCircle2Icon className="size-3" aria-hidden="true" />
							{preview.statusDone}
						</Badge>
					</div>
				</div>
			</CardHeader>

			<CardContent>
				<div className="flex flex-col">
					<div className="flex items-center justify-between gap-3 py-3">
						<div className="flex min-w-0 items-center gap-2.5">
							<CircleDotIcon className="size-4 shrink-0 text-warning" aria-hidden="true" />
							<span className="truncate text-sm font-medium">{preview.taskHuman}</span>
						</div>
						<Badge variant="warning">{preview.statusDoing}</Badge>
					</div>

					<Separator />

					<div className="flex items-center justify-between gap-3 py-3">
						<div className="flex min-w-0 items-center gap-2.5">
							<CircleIcon className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
							<span className="truncate text-sm font-medium">{preview.taskAgent}</span>
						</div>
						<Badge variant="agent">
							<BotIcon className="size-3" aria-hidden="true" />
							{preview.agentTag}
						</Badge>
					</div>

					<Separator />

					<div className="mt-3 flex items-start gap-2.5 rounded-xl bg-primary-soft p-3 text-primary-soft-foreground">
						<FileTextIcon className="mt-0.5 size-4 shrink-0" aria-hidden="true" />
						<div className="flex min-w-0 flex-col gap-0.5">
							<span className="text-xs font-medium">{preview.contextLabel}</span>
							<span className="truncate text-sm font-semibold">{preview.contextTitle}</span>
							<span className="text-xs">{preview.contextMeta}</span>
						</div>
					</div>
				</div>
			</CardContent>
		</Card>
	)
}
