import { Badge } from '@not/ui/components/badge'
import {
	Command,
	CommandDialog,
	CommandEmpty,
	CommandGroup,
	CommandInput,
	CommandItem,
	CommandList,
} from '@not/ui/components/command'
import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { useQuery } from '@tanstack/react-query'
import { useNavigate } from '@tanstack/react-router'
import { FileTextIcon, KanbanSquareIcon } from 'lucide-react'
import * as React from 'react'
import { globalSearchQueryOptions, type SearchFilterType } from '../features/search/queries'
import { stripMarkdownPreview } from '../lib/markdown-preview'
import { WEB_STRINGS } from '../lib/strings'

const TASK_STATUS_LABEL = {
	todo: WEB_STRINGS.board.statusTodo,
	doing: WEB_STRINGS.board.statusDoing,
	done: WEB_STRINGS.board.statusDone,
} as const

export function GlobalSearchDialog({
	open,
	onOpenChange,
}: {
	open: boolean
	onOpenChange: (open: boolean) => void
}) {
	const navigate = useNavigate()
	const [inputValue, setInputValue] = React.useState('')
	const [debouncedQuery, setDebouncedQuery] = React.useState('')
	const [filterType, setFilterType] = React.useState<SearchFilterType>('all')

	React.useEffect(() => {
		const timerId = window.setTimeout(() => {
			setDebouncedQuery(inputValue.trim())
		}, 200)
		return () => window.clearTimeout(timerId)
	}, [inputValue])

	React.useEffect(() => {
		if (!open) {
			setInputValue('')
			setDebouncedQuery('')
			setFilterType('all')
		}
	}, [open])

	const searchQuery = useQuery(
		globalSearchQueryOptions({
			query: debouncedQuery,
			type: filterType,
		}),
	)

	const results = searchQuery.data ?? []
	const taskResults = results.filter((item) => item.entity_type === 'task')
	const noteResults = results.filter((item) => item.entity_type === 'note')

	return (
		<CommandDialog
			open={open}
			onOpenChange={onOpenChange}
			title={WEB_STRINGS.search.title}
			description={WEB_STRINGS.search.description}
		>
			<Command shouldFilter={false}>
				<CommandInput
					value={inputValue}
					onValueChange={setInputValue}
					placeholder={WEB_STRINGS.search.placeholder}
				/>
				<div className="border-b px-3 py-2">
					<ToggleGroup
						variant="outline"
						size="sm"
						aria-label={WEB_STRINGS.search.title}
						value={[filterType]}
						onValueChange={(nextValues) => {
							const nextType = nextValues[0]
							if (nextType === 'all' || nextType === 'tasks' || nextType === 'notes') {
								setFilterType(nextType)
							}
						}}
					>
						<ToggleGroupItem value="all">{WEB_STRINGS.search.typeAll}</ToggleGroupItem>
						<ToggleGroupItem value="tasks">{WEB_STRINGS.search.typeTasks}</ToggleGroupItem>
						<ToggleGroupItem value="notes">{WEB_STRINGS.search.typeNotes}</ToggleGroupItem>
					</ToggleGroup>
				</div>
				<CommandList>
					{!debouncedQuery ? (
						<CommandEmpty>{WEB_STRINGS.search.emptyIdle}</CommandEmpty>
					) : searchQuery.isPending ? (
						<CommandEmpty>{WEB_STRINGS.search.loading}</CommandEmpty>
					) : searchQuery.isError ? (
						<CommandEmpty>{WEB_STRINGS.search.errorMessage}</CommandEmpty>
					) : results.length === 0 ? (
						<CommandEmpty>{WEB_STRINGS.search.emptyResults}</CommandEmpty>
					) : null}

					{taskResults.length > 0 ? (
						<CommandGroup heading={WEB_STRINGS.search.tasksHeading}>
							{taskResults.map((task) => (
								<CommandItem
									key={`task-${task.id}`}
									value={`task-${task.id}`}
									onSelect={() => {
										onOpenChange(false)
										void navigate({
											to: '/app/projects/$projectId',
											params: { projectId: task.project_id },
											search: { tab: 'board', task: task.id },
										})
									}}
								>
									<KanbanSquareIcon className="size-4 shrink-0" aria-hidden="true" />
									<div className="flex min-w-0 flex-1 flex-col gap-0.5">
										<span className="truncate font-medium">{task.title}</span>
										<div className="flex flex-wrap items-center gap-1.5">
											<Badge variant="secondary">{task.project_name}</Badge>
											<Badge variant="outline">{TASK_STATUS_LABEL[task.status]}</Badge>
										</div>
									</div>
								</CommandItem>
							))}
						</CommandGroup>
					) : null}

					{noteResults.length > 0 ? (
						<CommandGroup heading={WEB_STRINGS.search.notesHeading}>
							{noteResults.map((note) => {
								const preview = stripMarkdownPreview(note.body_preview)
								return (
									<CommandItem
										key={`note-${note.id}`}
										value={`note-${note.id}`}
										onSelect={() => {
											onOpenChange(false)
											void navigate({
												to: '/app/projects/$projectId',
												params: { projectId: note.project_id },
												search: { tab: 'notes', note: note.id },
											})
										}}
									>
										<FileTextIcon className="size-4 shrink-0" aria-hidden="true" />
										<div className="flex min-w-0 flex-1 flex-col gap-0.5">
											<span className="truncate font-medium">{note.title}</span>
											{preview ? (
												<span className="line-clamp-1 text-xs text-muted-foreground">{preview}</span>
											) : null}
											<Badge variant="secondary">{note.project_name}</Badge>
										</div>
									</CommandItem>
								)
							})}
						</CommandGroup>
					) : null}
				</CommandList>
			</Command>
		</CommandDialog>
	)
}
