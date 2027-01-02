import { FolderIcon, InboxIcon } from 'lucide-react'
import type { WebProject } from '../lib/api-client'

export function ProjectIcon({
	project,
	size = 'sm',
}: {
	project: Pick<WebProject, 'icon' | 'is_inbox'>
	size?: 'sm' | 'md' | 'lg'
}) {
	if (project.icon) {
		if (size === 'lg') {
			return <span className="shrink-0 text-lg">{project.icon}</span>
		}
		if (size === 'md') {
			return <span className="shrink-0 text-base">{project.icon}</span>
		}
		return <span className="shrink-0 text-sm">{project.icon}</span>
	}
	if (size === 'lg') {
		return project.is_inbox ? (
			<InboxIcon className="size-5 shrink-0" />
		) : (
			<FolderIcon className="size-5 shrink-0" />
		)
	}
	return project.is_inbox ? (
		<InboxIcon className="size-4 shrink-0" />
	) : (
		<FolderIcon className="size-4 shrink-0" />
	)
}
