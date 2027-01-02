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
	AlertDialogTrigger,
} from '@not/ui/components/alert-dialog'
import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Checkbox } from '@not/ui/components/checkbox'
import {
	DropdownMenu,
	DropdownMenuContent,
	DropdownMenuItem,
	DropdownMenuTrigger,
} from '@not/ui/components/dropdown-menu'
import { Input } from '@not/ui/components/input'
import { Label } from '@not/ui/components/label'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@not/ui/components/select'
import { Separator } from '@not/ui/components/separator'
import { Skeleton } from '@not/ui/components/skeleton'
import { toast } from '@not/ui/components/sonner'
import { Textarea } from '@not/ui/components/textarea'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import {
	AlertTriangleIcon,
	CopyIcon,
	FileTextIcon,
	Link2Icon,
	PlusIcon,
	RefreshCwIcon,
	Trash2Icon,
	XIcon,
} from 'lucide-react'
import * as React from 'react'
import { CardColorPicker, type CardColorValue } from '../../components/card-color-picker'
import { AgentBadge } from '../../components/entity-badges'
import { ResponsiveOverlay } from '../../components/responsive-overlay'
import { ApiError } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'
import { isTaskStatus } from '../../lib/validation'
import { projectNotesQueryOptions } from '../notes/queries'
import { splitTopLevelAndSubtasks } from './board-utils'
import {
	projectTasksQueryOptions,
	taskDetailQueryOptions,
	taskNotesQueryOptions,
	useCreateNoteFromTaskMutation,
	useCreateTaskMutation,
	useDeleteTaskMutation,
	useDuplicateTaskMutation,
	useLinkTaskNoteMutation,
	useUnlinkTaskNoteMutation,
	useUpdateTaskMutation,
	type WebTaskStatus,
} from './queries'

export function TaskDetailOverlay({
	projectId,
	taskId,
	open,
	onOpenChange,
	onOpenNote,
}: {
	projectId: string
	taskId: string | null
	open: boolean
	onOpenChange: (open: boolean) => void
	onOpenNote: (noteId: string) => void
}) {
	const queryClient = useQueryClient()
	const enabled = open && Boolean(taskId)

	const taskQuery = useQuery({
		...taskDetailQueryOptions(taskId ?? ''),
		enabled,
	})
	const allTasksQuery = useQuery({
		...projectTasksQueryOptions(projectId),
		enabled,
	})
	const linkedNotesQuery = useQuery({
		...taskNotesQueryOptions(taskId ?? ''),
		enabled,
	})
	const projectNotesQuery = useQuery({
		...projectNotesQueryOptions(projectId),
		enabled,
	})

	const updateTaskMutation = useUpdateTaskMutation(projectId)
	const createTaskMutation = useCreateTaskMutation(projectId)
	const duplicateTaskMutation = useDuplicateTaskMutation(projectId)
	const deleteTaskMutation = useDeleteTaskMutation(projectId)
	const createNoteFromTaskMutation = useCreateNoteFromTaskMutation(projectId)
	const linkTaskNoteMutation = useLinkTaskNoteMutation(projectId)
	const unlinkTaskNoteMutation = useUnlinkTaskNoteMutation(projectId)

	const [draftTitle, setDraftTitle] = React.useState('')
	const [draftDescription, setDraftDescription] = React.useState('')
	const [draftStatus, setDraftStatus] = React.useState<WebTaskStatus>('todo')
	const [draftColor, setDraftColor] = React.useState<CardColorValue>(null)
	const [subtaskTitle, setSubtaskTitle] = React.useState('')
	const [hasConflict, setHasConflict] = React.useState(false)

	const loadedTask = taskQuery.data
	const isWrongProject = Boolean(loadedTask && loadedTask.project_id !== projectId)
	const lastSyncedTaskIdRef = React.useRef<string | null>(null)
	const lastSyncedVersionRef = React.useRef<number | null>(null)

	const isDirty = Boolean(
		loadedTask &&
			(draftTitle !== loadedTask.title ||
				draftDescription !== loadedTask.description ||
				draftStatus !== loadedTask.status ||
				draftColor !== loadedTask.color),
	)

	React.useEffect(() => {
		if (!loadedTask || loadedTask.project_id !== projectId) {
			return
		}
		if (lastSyncedTaskIdRef.current !== loadedTask.id) {
			lastSyncedTaskIdRef.current = loadedTask.id
			lastSyncedVersionRef.current = loadedTask.version
			setDraftTitle(loadedTask.title)
			setDraftDescription(loadedTask.description)
			setDraftStatus(loadedTask.status)
			setDraftColor(loadedTask.color)
			setHasConflict(false)
			return
		}
		if (lastSyncedVersionRef.current !== loadedTask.version) {
			if (isDirty) {
				setHasConflict(true)
			} else {
				lastSyncedVersionRef.current = loadedTask.version
				setDraftTitle(loadedTask.title)
				setDraftDescription(loadedTask.description)
				setDraftStatus(loadedTask.status)
				setDraftColor(loadedTask.color)
				setHasConflict(false)
			}
		}
	}, [isDirty, loadedTask, projectId])

	const subtasks = React.useMemo(() => {
		if (!loadedTask || !allTasksQuery.data) {
			return []
		}
		return splitTopLevelAndSubtasks(allTasksQuery.data).subtasksByParent.get(loadedTask.id) ?? []
	}, [allTasksQuery.data, loadedTask])

	const linkedNoteIds = new Set((linkedNotesQuery.data ?? []).map((note) => note.id))
	const availableNotes = (projectNotesQuery.data ?? []).filter((note) => !linkedNoteIds.has(note.id))

	async function handleSave() {
		if (!loadedTask || !draftTitle.trim()) {
			return
		}
		try {
			await updateTaskMutation.mutateAsync({
				taskId: loadedTask.id,
				expected_version: loadedTask.version,
				title: draftTitle.trim(),
				description: draftDescription,
				status: draftStatus,
				color: draftColor,
				suppressConflictToast: true,
			})
			setHasConflict(false)
			toast.success(WEB_STRINGS.taskDetail.saved)
		} catch (error) {
			if (error instanceof ApiError && error.status === 409) {
				setHasConflict(true)
			}
		}
	}

	async function handleReloadLatest() {
		if (!taskId) {
			return
		}
		lastSyncedTaskIdRef.current = null
		lastSyncedVersionRef.current = null
		setHasConflict(false)
		await queryClient.invalidateQueries({ queryKey: queryKeys.tasks.detail(taskId) })
		await queryClient.invalidateQueries({ queryKey: queryKeys.tasks.byProject(projectId) })
	}

	function handleAddSubtask(event: React.FormEvent<HTMLFormElement>) {
		event.preventDefault()
		const trimmed = subtaskTitle.trim()
		if (!loadedTask || !trimmed) {
			return
		}
		createTaskMutation.mutate(
			{
				title: trimmed,
				parent_id: loadedTask.id,
				status: 'todo',
			},
			{
				onSuccess: () => setSubtaskTitle(''),
			},
		)
	}

	const footer = loadedTask ? (
		<div className="flex w-full flex-wrap items-center justify-between gap-2">
			<div className="flex items-center gap-2">
				<Button
					variant="outline"
					size="sm"
					onClick={() => duplicateTaskMutation.mutate(loadedTask.id)}
					disabled={duplicateTaskMutation.isPending}
				>
					<CopyIcon className="size-3.5" aria-hidden="true" />
					{WEB_STRINGS.taskDetail.duplicate}
				</Button>
				<AlertDialog>
					<AlertDialogTrigger render={<Button variant="destructive" size="sm" />}>
						<Trash2Icon className="size-3.5" aria-hidden="true" />
						{WEB_STRINGS.taskDetail.delete}
					</AlertDialogTrigger>
					<AlertDialogContent>
						<AlertDialogHeader>
							<AlertDialogTitle>{WEB_STRINGS.taskDetail.deleteConfirmTitle}</AlertDialogTitle>
							<AlertDialogDescription>
								{WEB_STRINGS.taskDetail.deleteConfirmDescription}
							</AlertDialogDescription>
						</AlertDialogHeader>
						<AlertDialogFooter>
							<AlertDialogCancel>{WEB_STRINGS.taskDetail.cancel}</AlertDialogCancel>
							<AlertDialogAction
								onClick={() => {
									deleteTaskMutation.mutate(
										{ taskId: loadedTask.id, expected_version: loadedTask.version },
										{ onSuccess: () => onOpenChange(false) },
									)
								}}
							>
								{WEB_STRINGS.taskDetail.confirmDelete}
							</AlertDialogAction>
						</AlertDialogFooter>
					</AlertDialogContent>
				</AlertDialog>
			</div>
			<Button
				onClick={() => void handleSave()}
				disabled={!isDirty || !draftTitle.trim() || updateTaskMutation.isPending}
			>
				{updateTaskMutation.isPending ? WEB_STRINGS.taskDetail.saving : WEB_STRINGS.taskDetail.saveChanges}
			</Button>
		</div>
	) : undefined

	return (
		<ResponsiveOverlay
			open={open}
			onOpenChange={onOpenChange}
			title={loadedTask?.title ?? WEB_STRINGS.board.openTask}
			footer={footer}
		>
			{taskQuery.isPending ? (
				<div className="flex flex-col gap-3 py-2">
					<Skeleton className="h-9 w-full" />
					<Skeleton className="h-24 w-full" />
					<Skeleton className="h-16 w-full" />
				</div>
			) : taskQuery.isError || !loadedTask || isWrongProject ? (
				<div className="flex flex-col gap-2 py-4">
					<p className="text-sm font-medium">{WEB_STRINGS.taskDetail.notFoundTitle}</p>
					<p className="text-xs text-muted-foreground">{WEB_STRINGS.taskDetail.notFoundDescription}</p>
				</div>
			) : (
				<div className="flex flex-col gap-5 py-1">
					{hasConflict ? (
						<Alert variant="destructive">
							<AlertTriangleIcon className="size-4" aria-hidden="true" />
							<AlertTitle>{WEB_STRINGS.taskDetail.conflictTitle}</AlertTitle>
							<AlertDescription>
								<div className="flex flex-col gap-2">
									<span>{WEB_STRINGS.taskDetail.conflictDescription}</span>
									<div>
										<Button variant="outline" size="xs" onClick={() => void handleReloadLatest()}>
											<RefreshCwIcon className="size-3" aria-hidden="true" />
											{WEB_STRINGS.taskDetail.reloadLatest}
										</Button>
									</div>
								</div>
							</AlertDescription>
						</Alert>
					) : null}

					<div className="flex flex-wrap items-center gap-2">
						<Badge variant="outline">
							<span className="tabular-nums">v{loadedTask.version}</span>
						</Badge>
						{loadedTask.created_by === 'agent' ? <AgentBadge label={loadedTask.created_by_label} /> : null}
					</div>

					<div className="flex flex-col gap-2">
						<Label htmlFor="task-detail-title">{WEB_STRINGS.taskDetail.titleLabel}</Label>
						<Input
							id="task-detail-title"
							value={draftTitle}
							onChange={(event) => setDraftTitle(event.target.value)}
						/>
					</div>

					<div className="flex flex-col gap-2">
						<Label>{WEB_STRINGS.taskDetail.statusLabel}</Label>
						<Select
							value={draftStatus}
							onValueChange={(nextValue) => {
								if (isTaskStatus(nextValue)) {
									setDraftStatus(nextValue)
								}
							}}
						>
							<SelectTrigger>
								<SelectValue />
							</SelectTrigger>
							<SelectContent>
								<SelectItem value="todo">{WEB_STRINGS.board.statusTodo}</SelectItem>
								<SelectItem value="doing">{WEB_STRINGS.board.statusDoing}</SelectItem>
								<SelectItem value="done">{WEB_STRINGS.board.statusDone}</SelectItem>
							</SelectContent>
						</Select>
					</div>

					<div className="flex flex-col gap-2">
						<Label>{WEB_STRINGS.taskDetail.colorLabel}</Label>
						<CardColorPicker value={draftColor} onChange={setDraftColor} />
					</div>

					<div className="flex flex-col gap-2">
						<Label htmlFor="task-detail-description">{WEB_STRINGS.taskDetail.descriptionLabel}</Label>
						<Textarea
							id="task-detail-description"
							rows={4}
							value={draftDescription}
							onChange={(event) => setDraftDescription(event.target.value)}
							placeholder={WEB_STRINGS.taskDetail.descriptionPlaceholder}
						/>
					</div>

					<Separator />

					<section className="flex flex-col gap-3">
						<div className="flex items-center justify-between gap-2">
							<h3 className="text-sm font-semibold">{WEB_STRINGS.taskDetail.subtasksHeading}</h3>
							<Badge variant="secondary">
								<span className="tabular-nums">
									{subtasks.filter((subtask) => subtask.status === 'done').length}/{subtasks.length}
								</span>
							</Badge>
						</div>

						{subtasks.length === 0 ? (
							<p className="text-xs text-muted-foreground">{WEB_STRINGS.taskDetail.noSubtasks}</p>
						) : (
							<div className="flex flex-col gap-2">
								{subtasks.map((subtask) => {
									const isDone = subtask.status === 'done'
									return (
										<div key={subtask.id} className="flex items-center justify-between gap-2">
											<div className="flex min-w-0 items-center gap-2.5">
												<Checkbox
													checked={isDone}
													onCheckedChange={(checked) => {
														updateTaskMutation.mutate({
															taskId: subtask.id,
															expected_version: subtask.version,
															status: checked ? 'done' : 'todo',
														})
													}}
												/>
												<span
													className={
														isDone
															? 'truncate text-sm text-muted-foreground line-through'
															: 'truncate text-sm'
													}
												>
													{subtask.title}
												</span>
											</div>
											<Button
												variant="ghost"
												size="icon-sm"
												aria-label={WEB_STRINGS.taskDetail.deleteSubtask}
												onClick={() =>
													deleteTaskMutation.mutate({
														taskId: subtask.id,
														expected_version: subtask.version,
													})
												}
											>
												<Trash2Icon className="size-3.5" aria-hidden="true" />
											</Button>
										</div>
									)
								})}
							</div>
						)}

						<form onSubmit={handleAddSubtask} className="flex items-center gap-2">
							<Input
								value={subtaskTitle}
								onChange={(event) => setSubtaskTitle(event.target.value)}
								placeholder={WEB_STRINGS.taskDetail.subtaskPlaceholder}
								aria-label={WEB_STRINGS.taskDetail.subtaskPlaceholder}
								disabled={createTaskMutation.isPending}
							/>
							<Button
								type="submit"
								variant="outline"
								size="sm"
								disabled={createTaskMutation.isPending || !subtaskTitle.trim()}
							>
								<PlusIcon className="size-3.5" aria-hidden="true" />
								{WEB_STRINGS.taskDetail.addSubtask}
							</Button>
						</form>
					</section>

					<Separator />

					<section className="flex flex-col gap-3">
						<div className="flex flex-wrap items-center justify-between gap-2">
							<h3 className="text-sm font-semibold">{WEB_STRINGS.taskDetail.linkedNotesHeading}</h3>
							<div className="flex items-center gap-1.5">
								<Button
									variant="outline"
									size="xs"
									disabled={createNoteFromTaskMutation.isPending}
									onClick={() =>
										createNoteFromTaskMutation.mutate(
											{
												taskId: loadedTask.id,
												title: loadedTask.title,
												body_markdown: loadedTask.description,
											},
											{
												onSuccess: (created) => onOpenNote(created.note.id),
											},
										)
									}
								>
									<PlusIcon className="size-3" aria-hidden="true" />
									{WEB_STRINGS.taskDetail.createNoteFromTask}
								</Button>
								{availableNotes.length > 0 ? (
									<DropdownMenu>
										<DropdownMenuTrigger render={<Button variant="outline" size="xs" />}>
											<Link2Icon className="size-3" aria-hidden="true" />
											{WEB_STRINGS.taskDetail.linkExistingNote}
										</DropdownMenuTrigger>
										<DropdownMenuContent align="end">
											{availableNotes.map((note) => (
												<DropdownMenuItem
													key={note.id}
													onClick={() =>
														linkTaskNoteMutation.mutate({
															task_id: loadedTask.id,
															note_id: note.id,
														})
													}
												>
													<FileTextIcon className="size-3.5" aria-hidden="true" />
													<span className="truncate">{note.title}</span>
												</DropdownMenuItem>
											))}
										</DropdownMenuContent>
									</DropdownMenu>
								) : null}
							</div>
						</div>

						{linkedNotesQuery.isPending ? (
							<Skeleton className="h-10 w-full" />
						) : (linkedNotesQuery.data ?? []).length === 0 ? (
							<p className="text-xs text-muted-foreground">{WEB_STRINGS.taskDetail.noLinkedNotes}</p>
						) : (
							<div className="flex flex-col gap-1.5">
								{(linkedNotesQuery.data ?? []).map((note) => (
									<div key={note.id} className="flex items-center justify-between gap-2">
										<Button variant="ghost" size="sm" onClick={() => onOpenNote(note.id)}>
											<FileTextIcon className="size-3.5" aria-hidden="true" />
											<span className="truncate">{note.title}</span>
										</Button>
										<Button
											variant="ghost"
											size="icon-sm"
											aria-label={`${WEB_STRINGS.taskDetail.unlinkNote}: ${note.title}`}
											disabled={unlinkTaskNoteMutation.isPending}
											onClick={() =>
												unlinkTaskNoteMutation.mutate({
													link_id: note.link_id,
													expected_version: note.link_version,
													task_id: loadedTask.id,
													note_id: note.id,
												})
											}
										>
											<XIcon className="size-3.5" aria-hidden="true" />
										</Button>
									</div>
								))}
							</div>
						)}
					</section>
				</div>
			)}
		</ResponsiveOverlay>
	)
}
