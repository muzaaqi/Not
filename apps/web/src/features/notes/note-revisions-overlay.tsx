import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { useQuery } from '@tanstack/react-query'
import { HistoryIcon, RotateCcwIcon } from 'lucide-react'
import * as React from 'react'
import { AgentBadge } from '../../components/entity-badges'
import { ResponsiveOverlay } from '../../components/responsive-overlay'
import { getApiClient, unwrapApiResponse } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'
import { NotMarkdownView } from './not-markdown-view'
import { noteRevisionsQueryOptions, useRestoreNoteRevisionMutation } from './queries'

export function NoteRevisionsOverlay({
	projectId,
	noteId,
	currentVersion,
	projectNotes,
	open,
	onOpenChange,
	onSelectNote,
}: {
	projectId: string
	noteId: string
	currentVersion: number
	projectNotes: readonly { id: string; title: string }[]
	open: boolean
	onOpenChange: (open: boolean) => void
	onSelectNote: (targetNoteId: string) => void
}) {
	const [selectedRevisionId, setSelectedRevisionId] = React.useState<string | null>(null)
	const revisionsQuery = useQuery({
		...noteRevisionsQueryOptions(noteId),
		enabled: open,
	})
	const revisionDetailQuery = useQuery({
		queryKey: [...queryKeys.notes.revisions(noteId), selectedRevisionId ?? 'none'],
		queryFn: async () => {
			const response = await getApiClient()
				.notes({ noteId })
				.revisions({ revisionId: selectedRevisionId ?? '' })
				.get()
			return unwrapApiResponse(response)
		},
		enabled: open && Boolean(selectedRevisionId),
	})
	const restoreMutation = useRestoreNoteRevisionMutation(projectId)

	React.useEffect(() => {
		if (!open) {
			setSelectedRevisionId(null)
		}
	}, [open])

	const revisions = revisionsQuery.data ?? []

	return (
		<ResponsiveOverlay
			open={open}
			onOpenChange={onOpenChange}
			title={WEB_STRINGS.notes.revisionsTitle}
			description={WEB_STRINGS.notes.revisionsDescription}
		>
			{revisionsQuery.isPending ? (
				<div className="flex flex-col gap-2 py-2">
					<Skeleton className="h-12 w-full" />
					<Skeleton className="h-12 w-full" />
				</div>
			) : revisions.length === 0 ? (
				<div className="flex flex-col items-center gap-2 py-6 text-center">
					<HistoryIcon className="size-5 text-muted-foreground" aria-hidden="true" />
					<p className="text-xs text-muted-foreground">{WEB_STRINGS.notes.noRevisions}</p>
				</div>
			) : (
				<div className="flex flex-col gap-4 py-1">
					<div className="flex flex-col gap-1.5">
						{revisions.map((revision) => {
							const isSelected = selectedRevisionId === revision.id
							return (
								<Button
									key={revision.id}
									variant={isSelected ? 'secondary' : 'outline'}
									size="sm"
									onClick={() => setSelectedRevisionId(revision.id)}
								>
									<span className="tabular-nums">
										{WEB_STRINGS.notes.revisionLabel} #{revision.revision_number}
									</span>
									<span className="truncate text-xs text-muted-foreground">{revision.title}</span>
									{revision.created_by === 'agent' ? <AgentBadge label={revision.created_by_label} /> : null}
								</Button>
							)
						})}
					</div>

					{selectedRevisionId ? (
						<>
							<Separator />
							{revisionDetailQuery.isPending ? (
								<Skeleton className="h-32 w-full" />
							) : revisionDetailQuery.data ? (
								<div className="flex flex-col gap-3">
									<div className="flex flex-wrap items-center justify-between gap-2">
										<div className="flex items-center gap-2">
											<span className="text-sm font-semibold">{revisionDetailQuery.data.title}</span>
											<Badge variant="outline">
												<span className="tabular-nums">#{revisionDetailQuery.data.revision_number}</span>
											</Badge>
										</div>
										<Button
											size="sm"
											disabled={restoreMutation.isPending}
											onClick={() =>
												restoreMutation.mutate(
													{
														noteId,
														revisionId: revisionDetailQuery.data.id,
														expected_version: currentVersion,
													},
													{ onSuccess: () => onOpenChange(false) },
												)
											}
										>
											<RotateCcwIcon className="size-3.5" aria-hidden="true" />
											{restoreMutation.isPending
												? WEB_STRINGS.notes.restoring
												: WEB_STRINGS.notes.restoreRevision}
										</Button>
									</div>
									<div className="rounded-xl border bg-muted/30 p-3">
										<NotMarkdownView
											markdown={revisionDetailQuery.data.body_markdown}
											projectNotes={projectNotes}
											onSelectNote={(targetId) => {
												onOpenChange(false)
												onSelectNote(targetId)
											}}
										/>
									</div>
								</div>
							) : null}
						</>
					) : null}
				</div>
			)}
		</ResponsiveOverlay>
	)
}
