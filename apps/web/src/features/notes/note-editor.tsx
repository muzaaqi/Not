import { Alert, AlertDescription, AlertTitle } from '@not/ui/components/alert'
import {
	AlertDialog,
	AlertDialogAction,
	AlertDialogCancel,
	AlertDialogContent,
	AlertDialogDescription,
	AlertDialogFooter,
	AlertDialogHeader,
	AlertDialogTitle,
} from '@not/ui/components/alert-dialog'
import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardContent } from '@not/ui/components/card'
import {
	DropdownMenu,
	DropdownMenuContent,
	DropdownMenuItem,
	DropdownMenuSeparator,
	DropdownMenuTrigger,
} from '@not/ui/components/dropdown-menu'
import { Input } from '@not/ui/components/input'
import { Label } from '@not/ui/components/label'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { Textarea } from '@not/ui/components/textarea'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import {
	AlertTriangleIcon,
	ArrowLeftIcon,
	BookOpenIcon,
	Columns2Icon,
	HistoryIcon,
	Link2Icon,
	MoreHorizontalIcon,
	PencilIcon,
	PinIcon,
	RefreshCwIcon,
	SaveIcon,
	Trash2Icon,
	XIcon,
} from 'lucide-react'
import * as React from 'react'
import { CardColorPicker, type CardColorValue } from '../../components/card-color-picker'
import { AgentBadge } from '../../components/entity-badges'
import { ApiError } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'
import {
	projectTasksQueryOptions,
	useLinkTaskNoteMutation,
	useUnlinkTaskNoteMutation,
} from '../tasks/queries'
import { NotMarkdownView } from './not-markdown-view'
import { NoteRevisionsOverlay } from './note-revisions-overlay'
import {
	noteDetailQueryOptions,
	noteTasksQueryOptions,
	useDeleteNoteMutation,
	useUpdateNoteMutation,
} from './queries'

type EditorMode = 'read' | 'edit' | 'split'

export function NoteEditor({
	projectId,
	noteId,
	projectNotes,
	onSelectNote,
	onOpenTask,
	onDeleted,
	onBackToList,
}: {
	projectId: string
	noteId: string
	projectNotes: readonly { id: string; title: string }[]
	onSelectNote: (targetNoteId: string) => void
	onOpenTask: (taskId: string) => void
	onDeleted: () => void
	onBackToList?: () => void
}) {
	const queryClient = useQueryClient()
	const noteQuery = useQuery(noteDetailQueryOptions(noteId))
	const linkedTasksQuery = useQuery(noteTasksQueryOptions(noteId))
	const projectTasksQuery = useQuery(projectTasksQueryOptions(projectId))
	const updateNoteMutation = useUpdateNoteMutation(projectId)
	const deleteNoteMutation = useDeleteNoteMutation(projectId)
	const linkTaskNoteMutation = useLinkTaskNoteMutation(projectId)
	const unlinkTaskNoteMutation = useUnlinkTaskNoteMutation(projectId)

	const [mode, setMode] = React.useState<EditorMode>('read')
	const [draftTitle, setDraftTitle] = React.useState('')
	const [draftBody, setDraftBody] = React.useState('')
	const [draftColor, setDraftColor] = React.useState<CardColorValue>(null)
	const [hasConflict, setHasConflict] = React.useState(false)
	const [revisionsOpen, setRevisionsOpen] = React.useState(false)
	const [deleteDialogOpen, setDeleteDialogOpen] = React.useState(false)

	const loadedNote = noteQuery.data
	const isWrongProject = Boolean(loadedNote && loadedNote.project_id !== projectId)
	const lastSyncedNoteIdRef = React.useRef<string | null>(null)
	const lastSyncedVersionRef = React.useRef<number | null>(null)

	const isDirty = Boolean(
		loadedNote &&
			(draftTitle !== loadedNote.title ||
				draftBody !== loadedNote.body_markdown ||
				draftColor !== loadedNote.color),
	)

	React.useEffect(() => {
		if (!loadedNote || loadedNote.project_id !== projectId) {
			return
		}
		if (lastSyncedNoteIdRef.current !== loadedNote.id) {
			lastSyncedNoteIdRef.current = loadedNote.id
			lastSyncedVersionRef.current = loadedNote.version
			setDraftTitle(loadedNote.title)
			setDraftBody(loadedNote.body_markdown)
			setDraftColor(loadedNote.color)
			setHasConflict(false)
			return
		}
		if (lastSyncedVersionRef.current !== loadedNote.version) {
			if (isDirty) {
				setHasConflict(true)
			} else {
				lastSyncedVersionRef.current = loadedNote.version
				setDraftTitle(loadedNote.title)
				setDraftBody(loadedNote.body_markdown)
				setDraftColor(loadedNote.color)
				setHasConflict(false)
			}
		}
	}, [isDirty, loadedNote, projectId])

	if (noteQuery.isPending) {
		return (
			<div className="flex flex-col gap-3">
				<Skeleton className="h-10 w-full" />
				<Skeleton className="h-64 w-full" />
			</div>
		)
	}

	if (noteQuery.isError || !loadedNote || isWrongProject) {
		return (
			<div className="flex flex-col gap-2 py-8">
				<p className="text-sm font-medium">{WEB_STRINGS.notes.notFoundTitle}</p>
				<p className="text-xs text-muted-foreground">{WEB_STRINGS.notes.notFoundDescription}</p>
			</div>
		)
	}

	const linkedTaskIds = new Set((linkedTasksQuery.data ?? []).map((task) => task.id))
	const availableTasks = (projectTasksQuery.data ?? []).filter(
		(task) => task.parent_id === null && !linkedTaskIds.has(task.id),
	)

	async function handleSave() {
		if (!loadedNote || !draftTitle.trim()) {
			return
		}
		try {
			await updateNoteMutation.mutateAsync({
				noteId: loadedNote.id,
				expected_version: loadedNote.version,
				title: draftTitle.trim(),
				body_markdown: draftBody,
				color: draftColor,
				suppressConflictToast: true,
			})
			setHasConflict(false)
		} catch (error) {
			if (error instanceof ApiError && error.status === 409) {
				setHasConflict(true)
			}
		}
	}

	async function handleReloadLatest() {
		lastSyncedNoteIdRef.current = null
		lastSyncedVersionRef.current = null
		setHasConflict(false)
		await queryClient.invalidateQueries({ queryKey: queryKeys.notes.detail(noteId) })
	}

	return (
		<div className="flex flex-col gap-4">
			<div className="flex flex-wrap items-center justify-between gap-2">
				<div className="flex min-w-0 flex-1 items-center gap-2">
					{onBackToList ? (
						<div className="lg:hidden">
							<Button variant="ghost" size="icon-sm" onClick={onBackToList}>
								<ArrowLeftIcon className="size-4" aria-hidden="true" />
								<span className="sr-only">{WEB_STRINGS.notes.backToList}</span>
							</Button>
						</div>
					) : null}
					<Input
						value={draftTitle}
						onChange={(event) => setDraftTitle(event.target.value)}
						placeholder={WEB_STRINGS.notes.titlePlaceholder}
						aria-label={WEB_STRINGS.notes.titlePlaceholder}
					/>
				</div>

				<div className="flex flex-wrap items-center gap-2">
					<ToggleGroup
						variant="outline"
						size="sm"
						value={[mode]}
						onValueChange={(nextValues) => {
							const nextMode = nextValues[0]
							if (nextMode === 'read' || nextMode === 'edit' || nextMode === 'split') {
								setMode(nextMode)
							}
						}}
					>
						<ToggleGroupItem value="read" aria-label={WEB_STRINGS.notes.modeRead}>
							<BookOpenIcon className="size-3.5" aria-hidden="true" />
							<span>{WEB_STRINGS.notes.modeRead}</span>
						</ToggleGroupItem>
						<ToggleGroupItem value="edit" aria-label={WEB_STRINGS.notes.modeEdit}>
							<PencilIcon className="size-3.5" aria-hidden="true" />
							<span>{WEB_STRINGS.notes.modeEdit}</span>
						</ToggleGroupItem>
						<ToggleGroupItem value="split" aria-label={WEB_STRINGS.notes.modeSplit}>
							<Columns2Icon className="size-3.5" aria-hidden="true" />
							<span className="hidden lg:inline">{WEB_STRINGS.notes.modeSplit}</span>
						</ToggleGroupItem>
					</ToggleGroup>

					<Button
						size="sm"
						disabled={!isDirty || !draftTitle.trim() || updateNoteMutation.isPending}
						onClick={() => void handleSave()}
					>
						<SaveIcon className="size-3.5" aria-hidden="true" />
						{updateNoteMutation.isPending ? WEB_STRINGS.notes.statusSaving : WEB_STRINGS.notes.save}
					</Button>

					<Button variant="outline" size="sm" onClick={() => setRevisionsOpen(true)}>
						<HistoryIcon className="size-3.5" aria-hidden="true" />
						{WEB_STRINGS.notes.revisions}
					</Button>

					<DropdownMenu>
						<DropdownMenuTrigger
							render={<Button variant="ghost" size="icon-sm" aria-label={WEB_STRINGS.notes.moreActions} />}
						>
							<MoreHorizontalIcon className="size-4" aria-hidden="true" />
						</DropdownMenuTrigger>
						<DropdownMenuContent align="end">
							<DropdownMenuItem
								onClick={() =>
									updateNoteMutation.mutate({
										noteId: loadedNote.id,
										expected_version: loadedNote.version,
										pinned: loadedNote.pinned_at === null,
									})
								}
							>
								<PinIcon className="size-3.5" aria-hidden="true" />
								<span>{loadedNote.pinned_at ? WEB_STRINGS.notes.unpinNote : WEB_STRINGS.notes.pinNote}</span>
							</DropdownMenuItem>
							<DropdownMenuItem
								onClick={() =>
									updateNoteMutation.mutate({
										noteId: loadedNote.id,
										expected_version: loadedNote.version,
										is_context: !loadedNote.is_context,
									})
								}
							>
								<span>
									{loadedNote.is_context
										? WEB_STRINGS.notes.unsetContextNote
										: WEB_STRINGS.notes.setContextNote}
								</span>
							</DropdownMenuItem>
							<DropdownMenuSeparator />
							<DropdownMenuItem variant="destructive" onClick={() => setDeleteDialogOpen(true)}>
								<Trash2Icon className="size-3.5" aria-hidden="true" />
								<span>{WEB_STRINGS.notes.deleteNote}</span>
							</DropdownMenuItem>
						</DropdownMenuContent>
					</DropdownMenu>
				</div>
			</div>

			<div className="flex flex-wrap items-center gap-2">
				<Badge variant="outline">
					<span className="tabular-nums">v{loadedNote.version}</span>
				</Badge>
				<Badge variant={isDirty ? 'secondary' : 'outline'}>
					{updateNoteMutation.isPending
						? WEB_STRINGS.notes.statusSaving
						: isDirty
							? WEB_STRINGS.notes.statusUnsaved
							: WEB_STRINGS.notes.statusSaved}
				</Badge>
				{loadedNote.is_context ? (
					<Badge variant="primary-soft">{WEB_STRINGS.overview.contextBadge}</Badge>
				) : null}
				{loadedNote.pinned_at ? <Badge variant="secondary">{WEB_STRINGS.overview.pinnedBadge}</Badge> : null}
				{loadedNote.created_by === 'agent' ? <AgentBadge label={loadedNote.created_by_label} /> : null}
			</div>

			<div className="flex flex-col gap-2">
				<Label>{WEB_STRINGS.taskDetail.colorLabel}</Label>
				<CardColorPicker
					value={draftColor}
					disabled={updateNoteMutation.isPending}
					onChange={setDraftColor}
				/>
			</div>

			{hasConflict ? (
				<Alert variant="destructive">
					<AlertTriangleIcon className="size-4" aria-hidden="true" />
					<AlertTitle>{WEB_STRINGS.notes.conflictTitle}</AlertTitle>
					<AlertDescription>
						<div className="flex flex-col gap-2">
							<span>{WEB_STRINGS.notes.conflictDescription}</span>
							<div>
								<Button variant="outline" size="xs" onClick={() => void handleReloadLatest()}>
									<RefreshCwIcon className="size-3" aria-hidden="true" />
									{WEB_STRINGS.notes.reloadLatest}
								</Button>
							</div>
						</div>
					</AlertDescription>
				</Alert>
			) : null}

			{mode === 'read' ? (
				<Card tone={draftColor ?? 'default'} size="sm">
					<CardContent>
						<div className="min-h-64 py-2">
							<NotMarkdownView markdown={draftBody} projectNotes={projectNotes} onSelectNote={onSelectNote} />
						</div>
					</CardContent>
				</Card>
			) : mode === 'edit' ? (
				<Textarea
					rows={18}
					value={draftBody}
					onChange={(event) => setDraftBody(event.target.value)}
					placeholder={WEB_STRINGS.notes.bodyPlaceholder}
				/>
			) : (
				<div className="grid gap-4 lg:grid-cols-2">
					<Textarea
						rows={18}
						value={draftBody}
						onChange={(event) => setDraftBody(event.target.value)}
						placeholder={WEB_STRINGS.notes.bodyPlaceholder}
					/>
					<Card tone={draftColor ?? 'default'} size="sm">
						<CardContent>
							<div className="min-h-64 py-2">
								<NotMarkdownView
									markdown={draftBody}
									projectNotes={projectNotes}
									onSelectNote={onSelectNote}
								/>
							</div>
						</CardContent>
					</Card>
				</div>
			)}

			<Separator />

			<section className="flex flex-col gap-2.5">
				<div className="flex flex-wrap items-center justify-between gap-2">
					<h3 className="text-sm font-semibold">{WEB_STRINGS.notes.linkedTasksHeading}</h3>
					{availableTasks.length > 0 ? (
						<DropdownMenu>
							<DropdownMenuTrigger render={<Button variant="outline" size="xs" />}>
								<Link2Icon className="size-3" aria-hidden="true" />
								{WEB_STRINGS.notes.linkTask}
							</DropdownMenuTrigger>
							<DropdownMenuContent align="end">
								{availableTasks.map((task) => (
									<DropdownMenuItem
										key={task.id}
										onClick={() =>
											linkTaskNoteMutation.mutate({
												task_id: task.id,
												note_id: loadedNote.id,
											})
										}
									>
										<span className="truncate">{task.title}</span>
									</DropdownMenuItem>
								))}
							</DropdownMenuContent>
						</DropdownMenu>
					) : null}
				</div>

				{(linkedTasksQuery.data ?? []).length === 0 ? (
					<p className="text-xs text-muted-foreground">{WEB_STRINGS.notes.noLinkedTasks}</p>
				) : (
					<div className="flex flex-wrap gap-2">
						{(linkedTasksQuery.data ?? []).map((task) => (
							<div key={task.id} className="inline-flex items-center gap-0.5 rounded-lg border pr-0.5">
								<Button variant="ghost" size="xs" onClick={() => onOpenTask(task.id)}>
									{task.title}
								</Button>
								<Button
									variant="ghost"
									size="icon-sm"
									aria-label={`${WEB_STRINGS.notes.unlinkTask}: ${task.title}`}
									disabled={unlinkTaskNoteMutation.isPending}
									onClick={() =>
										unlinkTaskNoteMutation.mutate({
											link_id: task.link_id,
											expected_version: task.link_version,
											task_id: task.id,
											note_id: loadedNote.id,
										})
									}
								>
									<XIcon className="size-3" aria-hidden="true" />
								</Button>
							</div>
						))}
					</div>
				)}
			</section>

			<NoteRevisionsOverlay
				projectId={projectId}
				noteId={loadedNote.id}
				currentVersion={loadedNote.version}
				projectNotes={projectNotes}
				open={revisionsOpen}
				onOpenChange={setRevisionsOpen}
				onSelectNote={onSelectNote}
			/>

			<AlertDialog open={deleteDialogOpen} onOpenChange={setDeleteDialogOpen}>
				<AlertDialogContent>
					<AlertDialogHeader>
						<AlertDialogTitle>{WEB_STRINGS.notes.deleteConfirmTitle}</AlertDialogTitle>
						<AlertDialogDescription>{WEB_STRINGS.notes.deleteConfirmDescription}</AlertDialogDescription>
					</AlertDialogHeader>
					<AlertDialogFooter>
						<AlertDialogCancel>{WEB_STRINGS.notes.cancel}</AlertDialogCancel>
						<AlertDialogAction
							onClick={() =>
								deleteNoteMutation.mutate(
									{ noteId: loadedNote.id, expected_version: loadedNote.version },
									{ onSuccess: onDeleted },
								)
							}
						>
							{WEB_STRINGS.notes.confirmDelete}
						</AlertDialogAction>
					</AlertDialogFooter>
				</AlertDialogContent>
			</AlertDialog>
		</div>
	)
}
