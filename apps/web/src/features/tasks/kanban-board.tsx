import {
	closestCorners,
	DndContext,
	type DragEndEvent,
	DragOverlay,
	type DragStartEvent,
	KeyboardSensor,
	PointerSensor,
	useDroppable,
	useSensor,
	useSensors,
} from '@dnd-kit/core'
import { SortableContext, sortableKeyboardCoordinates, verticalListSortingStrategy } from '@dnd-kit/sortable'
import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Input } from '@not/ui/components/input'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@not/ui/components/select'
import { Skeleton } from '@not/ui/components/skeleton'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { useQuery } from '@tanstack/react-query'
import { PlusIcon, RefreshCwIcon, SearchIcon } from 'lucide-react'
import * as React from 'react'
import { CARD_COLOR_OPTIONS } from '../../components/card-color-picker'
import { WEB_STRINGS } from '../../lib/strings'
import { isTaskStatus } from '../../lib/validation'
import {
	buildReorderPayload,
	computeInsertPosition,
	computeOptimisticMove,
	groupTasksByStatus,
	splitTopLevelAndSubtasks,
} from './board-utils'
import { type CardColorFilter, type CreatorFilter, filterBoardTasks } from './filter-utils'
import {
	projectTasksQueryOptions,
	useCreateTaskMutation,
	useDeleteTaskMutation,
	useDuplicateTaskMutation,
	useReorderTasksMutation,
	useUpdateTaskMutation,
	type WebTask,
	type WebTaskStatus,
} from './queries'
import { TaskCard } from './task-card'

const COLOR_FILTER_KEYS = new Set<string>([
	'all',
	...CARD_COLOR_OPTIONS.filter((option) => option !== 'default'),
])

function isCardColorFilter(value: string): value is CardColorFilter {
	return COLOR_FILTER_KEYS.has(value)
}

const COLUMNS: Array<{ status: WebTaskStatus; label: string }> = [
	{ status: 'todo', label: WEB_STRINGS.board.statusTodo },
	{ status: 'doing', label: WEB_STRINGS.board.statusDoing },
	{ status: 'done', label: WEB_STRINGS.board.statusDone },
]

function KanbanColumn({
	status,
	label,
	tasks,
	subtasksByParent,
	onSelectTask,
	onMoveStatus,
	onDuplicate,
	onDelete,
	onCreateTask,
	isCreating,
}: {
	status: WebTaskStatus
	label: string
	tasks: readonly WebTask[]
	subtasksByParent: ReadonlyMap<string, WebTask[]>
	onSelectTask: (taskId: string) => void
	onMoveStatus: (task: WebTask, targetStatus: WebTaskStatus) => void
	onDuplicate: (taskId: string) => void
	onDelete: (task: WebTask) => void
	onCreateTask: (status: WebTaskStatus, title: string) => void
	isCreating: boolean
}) {
	const [draftTitle, setDraftTitle] = React.useState('')
	const { setNodeRef, isOver } = useDroppable({ id: `column:${status}` })

	function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
		event.preventDefault()
		const trimmed = draftTitle.trim()
		if (!trimmed) {
			return
		}
		onCreateTask(status, trimmed)
		setDraftTitle('')
	}

	return (
		<section
			ref={setNodeRef}
			className={
				isOver
					? 'flex min-h-64 flex-col gap-3 rounded-4xl bg-accent/50 p-3 transition-colors'
					: 'flex min-h-64 flex-col gap-3 rounded-4xl bg-muted/50 p-3 transition-colors'
			}
		>
			<div className="flex items-center justify-between gap-2 px-1">
				<h2 className="text-sm font-semibold tracking-tight">{label}</h2>
				<Badge variant="secondary">
					<span className="tabular-nums">{tasks.length}</span>
				</Badge>
			</div>

			<SortableContext items={tasks.map((task) => task.id)} strategy={verticalListSortingStrategy}>
				<div className="flex flex-1 flex-col gap-2.5">
					{tasks.length === 0 ? (
						<p className="px-1 py-6 text-center text-xs text-muted-foreground">
							{WEB_STRINGS.board.emptyColumn}
						</p>
					) : (
						tasks.map((task) => (
							<TaskCard
								key={task.id}
								task={task}
								subtasks={subtasksByParent.get(task.id) ?? []}
								onOpen={onSelectTask}
								onMoveStatus={onMoveStatus}
								onDuplicate={onDuplicate}
								onDelete={onDelete}
							/>
						))
					)}
				</div>
			</SortableContext>

			<form onSubmit={handleSubmit} className="flex items-center gap-2 pt-1">
				<Input
					value={draftTitle}
					onChange={(event) => setDraftTitle(event.target.value)}
					placeholder={WEB_STRINGS.board.addTaskPlaceholder}
					aria-label={WEB_STRINGS.board.addTaskPlaceholder}
					disabled={isCreating}
				/>
				<Button type="submit" variant="outline" size="icon" disabled={isCreating || !draftTitle.trim()}>
					<PlusIcon className="size-4" aria-hidden="true" />
					<span className="sr-only">{WEB_STRINGS.board.addTaskAction}</span>
				</Button>
			</form>
		</section>
	)
}

export function KanbanBoard({
	projectId,
	onSelectTask,
}: {
	projectId: string
	onSelectTask: (taskId: string) => void
}) {
	const tasksQuery = useQuery(projectTasksQueryOptions(projectId))
	const createTaskMutation = useCreateTaskMutation(projectId)
	const updateTaskMutation = useUpdateTaskMutation(projectId)
	const reorderTasksMutation = useReorderTasksMutation(projectId)
	const duplicateTaskMutation = useDuplicateTaskMutation(projectId)
	const deleteTaskMutation = useDeleteTaskMutation(projectId)
	const [activeTaskId, setActiveTaskId] = React.useState<string | null>(null)
	const [filterQuery, setFilterQuery] = React.useState('')
	const [creatorFilter, setCreatorFilter] = React.useState<CreatorFilter>('all')
	const [colorFilter, setColorFilter] = React.useState<CardColorFilter>('all')

	const sensors = useSensors(
		useSensor(PointerSensor, { activationConstraint: { distance: 6 } }),
		useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
	)

	if (tasksQuery.isPending) {
		return (
			<div className="grid gap-4 lg:grid-cols-3">
				<Skeleton className="h-64 w-full" />
				<Skeleton className="h-64 w-full" />
				<Skeleton className="h-64 w-full" />
			</div>
		)
	}

	if (tasksQuery.isError) {
		return (
			<div className="flex flex-wrap items-center gap-3 py-6">
				<span className="text-sm text-muted-foreground">{WEB_STRINGS.board.errorTitle}</span>
				<Button variant="outline" size="sm" onClick={() => void tasksQuery.refetch()}>
					<RefreshCwIcon className="size-3.5" aria-hidden="true" />
					{WEB_STRINGS.sidebar.retry}
				</Button>
			</div>
		)
	}

	const allTasks = tasksQuery.data
	const { topLevel, subtasksByParent } = splitTopLevelAndSubtasks(allTasks)
	const filteredTopLevel = filterBoardTasks(topLevel, {
		query: filterQuery,
		creator: creatorFilter,
		color: colorFilter,
	})
	const hasActiveFilter = filterQuery.trim().length > 0 || creatorFilter !== 'all' || colorFilter !== 'all'
	const columns = groupTasksByStatus(filteredTopLevel)
	const fullColumns = groupTasksByStatus(allTasks)
	const activeTask = activeTaskId ? allTasks.find((task) => task.id === activeTaskId) : undefined

	function commitReorder(taskId: string, targetStatus: WebTaskStatus, targetIndex: number) {
		const movingTask = allTasks.find((task) => task.id === taskId && task.parent_id === null)
		if (!movingTask) {
			return
		}
		const nextColumns = computeOptimisticMove(fullColumns, taskId, targetStatus, targetIndex)
		const targetColumnTasks = nextColumns[targetStatus]
		const subtasks = allTasks.filter((task) => task.parent_id !== null)
		const optimisticTasks = [...nextColumns.todo, ...nextColumns.doing, ...nextColumns.done, ...subtasks]
		if (movingTask.status !== targetStatus) {
			const nextPosition = computeInsertPosition(fullColumns[targetStatus], targetIndex)
			updateTaskMutation.mutate({
				taskId: movingTask.id,
				expected_version: movingTask.version,
				status: targetStatus,
				position: nextPosition,
				optimisticTasks: optimisticTasks.map((task) =>
					task.id === movingTask.id ? { ...task, position: nextPosition } : task,
				),
			})
			return
		}
		const payload = buildReorderPayload(targetStatus, targetColumnTasks)
		reorderTasksMutation.mutate({
			...payload,
			optimisticTasks,
		})
	}

	function handleDragStart(event: DragStartEvent) {
		setActiveTaskId(String(event.active.id))
	}

	function handleDragEnd(event: DragEndEvent) {
		setActiveTaskId(null)
		const { active, over } = event
		if (!over) {
			return
		}
		const activeId = String(active.id)
		const overId = String(over.id)
		if (activeId === overId) {
			return
		}

		let targetStatus: WebTaskStatus | undefined
		let targetIndex = 0

		if (overId.startsWith('column:')) {
			const columnKey = overId.replace('column:', '')
			if (isTaskStatus(columnKey)) {
				targetStatus = columnKey
				targetIndex = fullColumns[columnKey].length
			}
		} else {
			const overTask = allTasks.find((task) => task.id === overId && task.parent_id === null)
			if (overTask) {
				targetStatus = overTask.status
				const indexInColumn = fullColumns[targetStatus].findIndex((task) => task.id === overId)
				targetIndex = indexInColumn >= 0 ? indexInColumn : fullColumns[targetStatus].length
			}
		}

		if (!targetStatus) {
			return
		}

		commitReorder(activeId, targetStatus, targetIndex)
	}

	function handleMoveStatus(task: WebTask, targetStatus: WebTaskStatus) {
		commitReorder(task.id, targetStatus, fullColumns[targetStatus].length)
	}

	return (
		<div className="flex flex-col gap-4">
			<div className="flex flex-wrap items-center gap-2">
				<div className="flex min-w-48 flex-1 items-center gap-2">
					<SearchIcon className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
					<Input
						value={filterQuery}
						onChange={(event) => setFilterQuery(event.target.value)}
						placeholder={WEB_STRINGS.filters.searchTasksPlaceholder}
						aria-label={WEB_STRINGS.filters.searchTasksPlaceholder}
					/>
				</div>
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
				<Select
					value={colorFilter}
					onValueChange={(nextValue) => {
						if (nextValue && isCardColorFilter(nextValue)) {
							setColorFilter(nextValue)
						}
					}}
				>
					<SelectTrigger aria-label={WEB_STRINGS.filters.colorAriaLabel}>
						<SelectValue />
					</SelectTrigger>
					<SelectContent>
						<SelectItem value="all">{WEB_STRINGS.filters.colorAll}</SelectItem>
						{CARD_COLOR_OPTIONS.filter((option) => option !== 'default').map((option) => (
							<SelectItem key={option} value={option}>
								{WEB_STRINGS.colors[option]}
							</SelectItem>
						))}
					</SelectContent>
				</Select>
				{hasActiveFilter ? (
					<Button
						variant="ghost"
						size="sm"
						onClick={() => {
							setFilterQuery('')
							setCreatorFilter('all')
							setColorFilter('all')
						}}
					>
						{WEB_STRINGS.filters.clear}
					</Button>
				) : null}
			</div>

			<DndContext
				sensors={sensors}
				collisionDetection={closestCorners}
				onDragStart={handleDragStart}
				onDragEnd={handleDragEnd}
			>
				<div className="grid gap-4 lg:grid-cols-3">
					{COLUMNS.map((column) => (
						<KanbanColumn
							key={column.status}
							status={column.status}
							label={column.label}
							tasks={columns[column.status]}
							subtasksByParent={subtasksByParent}
							onSelectTask={onSelectTask}
							onMoveStatus={handleMoveStatus}
							onDuplicate={(taskId) => duplicateTaskMutation.mutate(taskId)}
							onDelete={(task) =>
								deleteTaskMutation.mutate({ taskId: task.id, expected_version: task.version })
							}
							onCreateTask={(status, title) => createTaskMutation.mutate({ status, title })}
							isCreating={createTaskMutation.isPending}
						/>
					))}
				</div>
				<DragOverlay>
					{activeTask ? (
						<TaskCard
							task={activeTask}
							subtasks={subtasksByParent.get(activeTask.id) ?? []}
							onOpen={() => {}}
							onMoveStatus={() => {}}
							onDuplicate={() => {}}
							onDelete={() => {}}
							isOverlay
						/>
					) : null}
				</DragOverlay>
			</DndContext>
		</div>
	)
}
