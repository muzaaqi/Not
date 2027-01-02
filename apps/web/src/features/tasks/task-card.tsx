import { useSortable } from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'
import { Badge } from '@not/ui/components/badge'
import { Button } from '@not/ui/components/button'
import { Card, CardHeader, CardTitle } from '@not/ui/components/card'
import {
	DropdownMenu,
	DropdownMenuContent,
	DropdownMenuItem,
	DropdownMenuSeparator,
	DropdownMenuTrigger,
} from '@not/ui/components/dropdown-menu'
import { ArrowRightIcon, CheckSquareIcon, CopyIcon, MoreHorizontalIcon, Trash2Icon } from 'lucide-react'
import { AgentBadge } from '../../components/entity-badges'
import { WEB_STRINGS } from '../../lib/strings'
import type { WebTask, WebTaskStatus } from './queries'

const STATUS_LABELS: Record<WebTaskStatus, string> = {
	todo: WEB_STRINGS.board.statusTodo,
	doing: WEB_STRINGS.board.statusDoing,
	done: WEB_STRINGS.board.statusDone,
}

export function TaskCard({
	task,
	subtasks,
	onOpen,
	onMoveStatus,
	onDuplicate,
	onDelete,
	isOverlay = false,
}: {
	task: WebTask
	subtasks: readonly WebTask[]
	onOpen: (taskId: string) => void
	onMoveStatus: (task: WebTask, status: WebTaskStatus) => void
	onDuplicate: (taskId: string) => void
	onDelete: (task: WebTask) => void
	isOverlay?: boolean
}) {
	const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({
		id: task.id,
		data: { status: task.status },
		disabled: isOverlay,
	})

	const completedSubtasks = subtasks.filter((subtask) => subtask.status === 'done').length
	const otherStatuses = (['todo', 'doing', 'done'] as const).filter((status) => status !== task.status)

	const style = isOverlay
		? undefined
		: ({
				'--dnd-transform': CSS.Transform.toString(transform) ?? 'none',
				'--dnd-transition': transition ?? 'none',
			} as React.CSSProperties)

	return (
		<div
			ref={isOverlay ? undefined : setNodeRef}
			style={style}
			className={isDragging ? 'dnd-sortable-item opacity-40' : 'dnd-sortable-item'}
			{...(isOverlay ? {} : attributes)}
			{...(isOverlay ? {} : listeners)}
		>
			<Card tone={task.color ?? 'default'} size="sm">
				<CardHeader>
					<div className="flex items-start justify-between gap-2">
						<div className="min-w-0 flex-1">
							<Button variant="ghost" size="sm" onClick={() => onOpen(task.id)}>
								<CardTitle>
									<span className="line-clamp-2 text-left">{task.title}</span>
								</CardTitle>
							</Button>
						</div>
						{!isOverlay ? (
							<DropdownMenu>
								<DropdownMenuTrigger
									render={
										<Button variant="ghost" size="icon-xs" aria-label={WEB_STRINGS.board.taskActions} />
									}
								>
									<MoreHorizontalIcon className="size-4" aria-hidden="true" />
								</DropdownMenuTrigger>
								<DropdownMenuContent align="end">
									<DropdownMenuItem onClick={() => onOpen(task.id)}>
										<span>{WEB_STRINGS.board.openTask}</span>
									</DropdownMenuItem>
									<DropdownMenuSeparator />
									{otherStatuses.map((status) => (
										<DropdownMenuItem key={status} onClick={() => onMoveStatus(task, status)}>
											<ArrowRightIcon className="size-3.5" aria-hidden="true" />
											<span>
												{WEB_STRINGS.board.moveToPrefix} {STATUS_LABELS[status]}
											</span>
										</DropdownMenuItem>
									))}
									<DropdownMenuSeparator />
									<DropdownMenuItem onClick={() => onDuplicate(task.id)}>
										<CopyIcon className="size-3.5" aria-hidden="true" />
										<span>{WEB_STRINGS.board.duplicateTask}</span>
									</DropdownMenuItem>
									<DropdownMenuItem variant="destructive" onClick={() => onDelete(task)}>
										<Trash2Icon className="size-3.5" aria-hidden="true" />
										<span>{WEB_STRINGS.board.deleteTask}</span>
									</DropdownMenuItem>
								</DropdownMenuContent>
							</DropdownMenu>
						) : null}
					</div>
					{subtasks.length > 0 || task.created_by === 'agent' ? (
						<div className="flex flex-wrap items-center gap-1.5 pt-1">
							{subtasks.length > 0 ? (
								<Badge variant="secondary">
									<CheckSquareIcon className="size-3" aria-hidden="true" />
									<span className="tabular-nums">
										{completedSubtasks}/{subtasks.length}
									</span>
								</Badge>
							) : null}
							{task.created_by === 'agent' ? <AgentBadge label={task.created_by_label} /> : null}
						</div>
					) : null}
				</CardHeader>
			</Card>
		</div>
	)
}
