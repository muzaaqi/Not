import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card } from '@not/ui/components/card'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Input } from '@not/ui/components/input'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { useQuery } from '@tanstack/react-query'
import { FileTextIcon, PinIcon, PlusIcon, RefreshCwIcon, SearchIcon } from 'lucide-react'
import * as React from 'react'
import { AgentBadge } from '../../components/entity-badges'
import { stripMarkdownPreview } from '../../lib/markdown-preview'
import { WEB_STRINGS } from '../../lib/strings'
import { filterProjectNotes, type NoteCreatorFilter, type NoteScopeFilter } from './filter-utils'
import { NoteEditor } from './note-editor'
import { projectNotesQueryOptions, useCreateNoteMutation } from './queries'

export function NotesWorkspace({
	projectId,
	selectedNoteId,
	onSelectNote,
	onClearNote,
	onOpenTask,
}: {
	projectId: string
	selectedNoteId: string | undefined
	onSelectNote: (noteId: string) => void
	onClearNote: () => void
	onOpenTask: (taskId: string) => void
}) {
	const notesQuery = useQuery(projectNotesQueryOptions(projectId))
	const createNoteMutation = useCreateNoteMutation(projectId)
	const [filterQuery, setFilterQuery] = React.useState('')
	const [scopeFilter, setScopeFilter] = React.useState<NoteScopeFilter>('all')
	const [creatorFilter, setCreatorFilter] = React.useState<NoteCreatorFilter>('all')

	if (notesQuery.isPending) {
		return (
			<div className="grid gap-4 lg:grid-cols-12">
				<div className="flex flex-col gap-2 lg:col-span-4">
					<Skeleton className="h-16 w-full" />
					<Skeleton className="h-16 w-full" />
				</div>
				<div className="lg:col-span-8">
					<Skeleton className="h-64 w-full" />
				</div>
			</div>
		)
	}

	if (notesQuery.isError) {
		return (
			<div className="flex flex-wrap items-center gap-3 py-6">
				<span className="text-sm text-muted-foreground">{WEB_STRINGS.notes.errorTitle}</span>
				<Button variant="outline" size="sm" onClick={() => void notesQuery.refetch()}>
					<RefreshCwIcon className="size-3.5" aria-hidden="true" />
					{WEB_STRINGS.sidebar.retry}
				</Button>
			</div>
		)
	}

	const notes = notesQuery.data
	const filteredNotes = filterProjectNotes(notes, {
		query: filterQuery,
		scope: scopeFilter,
		creator: creatorFilter,
	})
	const hasActiveFilter = filterQuery.trim().length > 0 || scopeFilter !== 'all' || creatorFilter !== 'all'
	const projectNotes = notes.map((note) => ({ id: note.id, title: note.title }))

	function handleCreateNote() {
		createNoteMutation.mutate(
			{ title: WEB_STRINGS.notes.defaultTitle, body_markdown: '' },
			{
				onSuccess: (created) => onSelectNote(created.id),
			},
		)
	}

	return (
		<div className="grid items-start gap-6 lg:grid-cols-12">
			<aside
				className={
					selectedNoteId ? 'hidden flex-col gap-3 lg:col-span-4 lg:flex' : 'flex flex-col gap-3 lg:col-span-4'
				}
			>
				<div className="flex items-center justify-between gap-2">
					<Badge variant="secondary">
						<span className="tabular-nums">{filteredNotes.length}</span>
					</Badge>
					<Button size="sm" onClick={handleCreateNote} disabled={createNoteMutation.isPending}>
						<PlusIcon className="size-4" aria-hidden="true" />
						{WEB_STRINGS.notes.newNote}
					</Button>
				</div>

				{notes.length > 0 ? (
					<div className="flex flex-col gap-2">
						<div className="flex items-center gap-2">
							<SearchIcon className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
							<Input
								value={filterQuery}
								onChange={(event) => setFilterQuery(event.target.value)}
								placeholder={WEB_STRINGS.filters.searchNotesPlaceholder}
								aria-label={WEB_STRINGS.filters.searchNotesPlaceholder}
							/>
						</div>
						<ToggleGroup
							variant="outline"
							size="sm"
							aria-label={WEB_STRINGS.filters.scopeAriaLabel}
							value={[scopeFilter]}
							onValueChange={(nextValues) => {
								const selected = nextValues[0]
								if (selected === 'all' || selected === 'pinned' || selected === 'context') {
									setScopeFilter(selected)
								}
							}}
						>
							<ToggleGroupItem value="all">{WEB_STRINGS.filters.scopeAll}</ToggleGroupItem>
							<ToggleGroupItem value="pinned">{WEB_STRINGS.filters.scopePinned}</ToggleGroupItem>
							<ToggleGroupItem value="context">{WEB_STRINGS.filters.scopeContext}</ToggleGroupItem>
						</ToggleGroup>
						<ToggleGroup
							variant="outline"
							size="sm"
							aria-label={WEB_STRINGS.filters.creatorAriaLabel}
							value={[creatorFilter]}
							onValueChange={(nextValues) => {
								const selected = nextValues[0]
								if (selected === 'all' || selected === 'human' || selected === 'agent') {
									setCreatorFilter(selected)
								}
							}}
						>
							<ToggleGroupItem value="all">{WEB_STRINGS.filters.creatorAll}</ToggleGroupItem>
							<ToggleGroupItem value="human">{WEB_STRINGS.filters.creatorHuman}</ToggleGroupItem>
							<ToggleGroupItem value="agent">{WEB_STRINGS.filters.creatorAgent}</ToggleGroupItem>
						</ToggleGroup>
					</div>
				) : null}

				{filteredNotes.length === 0 ? (
					<Empty>
						<EmptyHeader>
							<EmptyMedia variant="icon">
								<FileTextIcon aria-hidden="true" />
							</EmptyMedia>
							<EmptyTitle>
								{hasActiveFilter ? WEB_STRINGS.filters.noMatches : WEB_STRINGS.notes.emptyListTitle}
							</EmptyTitle>
							{hasActiveFilter ? null : (
								<EmptyDescription>{WEB_STRINGS.notes.emptyListDescription}</EmptyDescription>
							)}
						</EmptyHeader>
					</Empty>
				) : (
					<Card tone="default" size="sm">
						<div className="flex flex-col">
							{filteredNotes.map((note, index) => {
								const isSelected = note.id === selectedNoteId
								const preview = stripMarkdownPreview(note.body_preview)
								return (
									<div key={note.id}>
										{index > 0 ? <Separator /> : null}
										<div
											className={isSelected ? 'bg-accent/60 p-3' : 'p-3 transition-colors hover:bg-muted/50'}
										>
											<Button variant="ghost" size="sm" onClick={() => onSelectNote(note.id)}>
												<span className="truncate font-medium">{note.title}</span>
											</Button>
											{preview ? (
												<p className="mt-1 line-clamp-2 px-2 text-xs text-muted-foreground">{preview}</p>
											) : null}
											<div className="mt-1.5 flex flex-wrap items-center gap-1.5 px-2">
												{note.is_context ? (
													<Badge variant="primary-soft">{WEB_STRINGS.overview.contextBadge}</Badge>
												) : null}
												{note.pinned_at ? (
													<Badge variant="secondary">
														<PinIcon className="size-3" aria-hidden="true" />
														{WEB_STRINGS.overview.pinnedBadge}
													</Badge>
												) : null}
												{note.created_by === 'agent' ? <AgentBadge label={note.created_by_label} /> : null}
											</div>
										</div>
									</div>
								)
							})}
						</div>
					</Card>
				)}
			</aside>

			<div className={selectedNoteId ? 'lg:col-span-8' : 'hidden lg:col-span-8 lg:block'}>
				{selectedNoteId ? (
					<NoteEditor
						projectId={projectId}
						noteId={selectedNoteId}
						projectNotes={projectNotes}
						onSelectNote={onSelectNote}
						onOpenTask={onOpenTask}
						onDeleted={onClearNote}
						onBackToList={onClearNote}
					/>
				) : (
					<Empty>
						<EmptyHeader>
							<EmptyMedia variant="icon">
								<FileTextIcon aria-hidden="true" />
							</EmptyMedia>
							<EmptyTitle>{WEB_STRINGS.notes.emptySelectionTitle}</EmptyTitle>
							<EmptyDescription>{WEB_STRINGS.notes.emptySelectionDescription}</EmptyDescription>
						</EmptyHeader>
					</Empty>
				)}
			</div>
		</div>
	)
}
