import { Badge } from '@not/ui/components/badge'
import { BotIcon, FolderIcon, InboxIcon, PinIcon } from 'lucide-react'
import { WEB_STRINGS } from '../lib/strings'

export function AgentBadge({ label }: { label: string | null }) {
	return (
		<Badge variant="agent">
			<BotIcon className="size-3" aria-hidden="true" />
			{label ?? WEB_STRINGS.overview.agentBadge}
		</Badge>
	)
}

export function ProjectBadges({
	isInbox,
	pinnedAt,
	archivedAt,
	createdBy,
	createdByLabel,
}: {
	isInbox: boolean
	pinnedAt: string | null
	archivedAt?: string | null
	createdBy: 'human' | 'agent'
	createdByLabel: string | null
}) {
	return (
		<>
			{isInbox ? (
				<Badge variant="secondary">
					<InboxIcon className="size-3" aria-hidden="true" />
					{WEB_STRINGS.overview.inboxBadge}
				</Badge>
			) : null}
			{pinnedAt ? (
				<Badge variant="primary-soft">
					<PinIcon className="size-3" aria-hidden="true" />
					{WEB_STRINGS.overview.pinnedBadge}
				</Badge>
			) : null}
			{archivedAt ? <Badge variant="outline">{WEB_STRINGS.project.archivedBadge}</Badge> : null}
			{createdBy === 'agent' ? <AgentBadge label={createdByLabel} /> : null}
		</>
	)
}

export function TaskProjectBadge({
	projectName,
	projectIcon,
}: {
	projectName: string
	projectIcon?: string | null
}) {
	return (
		<Badge variant="secondary">
			{projectIcon ? (
				<span aria-hidden="true">{projectIcon}</span>
			) : (
				<FolderIcon className="size-3" aria-hidden="true" />
			)}
			{projectName}
		</Badge>
	)
}
