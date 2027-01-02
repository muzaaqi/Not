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
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@not/ui/components/card'
import { Checkbox } from '@not/ui/components/checkbox'
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@not/ui/components/empty'
import { Input } from '@not/ui/components/input'
import { Label } from '@not/ui/components/label'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@not/ui/components/select'
import { Skeleton } from '@not/ui/components/skeleton'
import { toast } from '@not/ui/components/sonner'
import { useQuery } from '@tanstack/react-query'
import { CheckIcon, CopyIcon, KeyRoundIcon, PlusIcon, RefreshCwIcon, Trash2Icon } from 'lucide-react'
import * as React from 'react'
import { ResponsiveOverlay } from '../../components/responsive-overlay'
import { WEB_STRINGS } from '../../lib/strings'
import { projectsListQueryOptions } from '../projects/queries'
import {
	type AgentKeyScope,
	agentKeysQueryOptions,
	useCreateAgentKeyMutation,
	useRevokeAgentKeyMutation,
} from './agent-keys-queries'

const EXPIRY_OPTIONS = [
	{ value: '30', label: WEB_STRINGS.agentKeys.expiry30 },
	{ value: '90', label: WEB_STRINGS.agentKeys.expiry90 },
	{ value: '180', label: WEB_STRINGS.agentKeys.expiry180 },
	{ value: '365', label: WEB_STRINGS.agentKeys.expiry365 },
] as const

export function AgentKeysSection() {
	const keysQuery = useQuery(agentKeysQueryOptions())
	const projectsQuery = useQuery(projectsListQueryOptions({ includeArchived: false }))
	const createKeyMutation = useCreateAgentKeyMutation()
	const revokeKeyMutation = useRevokeAgentKeyMutation()

	const [createOpen, setCreateOpen] = React.useState(false)
	const [name, setName] = React.useState('')
	const [scope, setScope] = React.useState<AgentKeyScope>('read_only')
	const [expiresInDays, setExpiresInDays] = React.useState('90')
	const [selectedProjectIds, setSelectedProjectIds] = React.useState<string[]>([])
	const [revealedKey, setRevealedKey] = React.useState<string | null>(null)
	const [copied, setCopied] = React.useState(false)
	const copyTimerRef = React.useRef<number | null>(null)

	React.useEffect(() => {
		return () => {
			if (copyTimerRef.current !== null) {
				window.clearTimeout(copyTimerRef.current)
			}
		}
	}, [])

	function resetForm() {
		setName('')
		setScope('read_only')
		setExpiresInDays('90')
		setSelectedProjectIds([])
	}

	async function handleCreate() {
		const trimmed = name.trim()
		if (!trimmed) {
			return
		}
		try {
			const created = await createKeyMutation.mutateAsync({
				name: trimmed,
				scope,
				expires_in_days: Number(expiresInDays),
				...(selectedProjectIds.length > 0 ? { project_ids: selectedProjectIds } : {}),
			})
			setCreateOpen(false)
			resetForm()
			setRevealedKey(created.key)
		} catch {
			return
		}
	}

	async function handleCopyKey() {
		if (!revealedKey) {
			return
		}
		try {
			await navigator.clipboard.writeText(revealedKey)
			setCopied(true)
			if (copyTimerRef.current !== null) {
				window.clearTimeout(copyTimerRef.current)
			}
			copyTimerRef.current = window.setTimeout(() => setCopied(false), 1500)
		} catch {
			setCopied(false)
			toast.error(WEB_STRINGS.agentKeys.copyFailed)
		}
	}

	function toggleProject(projectId: string, checked: boolean) {
		setSelectedProjectIds((previous) =>
			checked ? [...previous, projectId] : previous.filter((id) => id !== projectId),
		)
	}

	const keys = keysQuery.data ?? []

	return (
		<Card>
			<CardHeader>
				<div className="flex flex-wrap items-center justify-between gap-3">
					<div className="flex flex-col gap-1">
						<CardTitle>{WEB_STRINGS.agentKeys.title}</CardTitle>
						<CardDescription>{WEB_STRINGS.agentKeys.description}</CardDescription>
					</div>
					<Button size="sm" onClick={() => setCreateOpen(true)}>
						<PlusIcon className="size-4" aria-hidden="true" />
						{WEB_STRINGS.agentKeys.createButton}
					</Button>
				</div>
			</CardHeader>
			<CardContent>
				{keysQuery.isPending ? (
					<div className="flex flex-col gap-2">
						<Skeleton className="h-14 w-full" />
						<Skeleton className="h-14 w-full" />
					</div>
				) : keysQuery.isError ? (
					<div className="flex flex-wrap items-center gap-3">
						<span className="text-sm text-muted-foreground">{WEB_STRINGS.agentKeys.errorTitle}</span>
						<Button variant="outline" size="sm" onClick={() => void keysQuery.refetch()}>
							<RefreshCwIcon className="size-3.5" aria-hidden="true" />
							{WEB_STRINGS.sidebar.retry}
						</Button>
					</div>
				) : keys.length === 0 ? (
					<Empty>
						<EmptyHeader>
							<EmptyMedia variant="icon">
								<KeyRoundIcon aria-hidden="true" />
							</EmptyMedia>
							<EmptyTitle>{WEB_STRINGS.agentKeys.emptyTitle}</EmptyTitle>
							<EmptyDescription>{WEB_STRINGS.agentKeys.emptyDescription}</EmptyDescription>
						</EmptyHeader>
					</Empty>
				) : (
					<div className="flex flex-col gap-3">
						{keys.map((apiKey) => (
							<div
								key={apiKey.id}
								className="flex flex-wrap items-center justify-between gap-3 rounded-xl border p-3"
							>
								<div className="flex min-w-0 flex-col gap-1">
									<div className="flex flex-wrap items-center gap-2">
										<span className="truncate text-sm font-medium">{apiKey.name}</span>
										<Badge variant="outline">
											<span className="font-mono">{apiKey.start}...</span>
										</Badge>
									</div>
									<div className="flex flex-wrap items-center gap-1.5">
										<Badge variant={apiKey.scope === 'read_write' ? 'agent' : 'secondary'}>
											{apiKey.scope === 'read_write'
												? WEB_STRINGS.agentKeys.scopeReadWrite
												: WEB_STRINGS.agentKeys.scopeReadOnly}
										</Badge>
										<Badge variant="outline">
											{apiKey.project_ids && apiKey.project_ids.length > 0
												? `${apiKey.project_ids.length} ${
														apiKey.project_ids.length === 1
															? WEB_STRINGS.agentKeys.projectCountSingular
															: WEB_STRINGS.agentKeys.projectsCountSuffix
													}`
												: WEB_STRINGS.agentKeys.allProjects}
										</Badge>
										{apiKey.expires_at ? (
											<span className="text-xs text-muted-foreground">
												{WEB_STRINGS.agentKeys.expiresPrefix}{' '}
												{new Date(apiKey.expires_at).toLocaleDateString('en-US')}
											</span>
										) : null}
									</div>
								</div>

								<AlertDialog>
									<AlertDialogTrigger render={<Button variant="destructive" size="sm" />}>
										<Trash2Icon className="size-3.5" aria-hidden="true" />
										{WEB_STRINGS.agentKeys.revokeAction}
									</AlertDialogTrigger>
									<AlertDialogContent>
										<AlertDialogHeader>
											<AlertDialogTitle>{WEB_STRINGS.agentKeys.revokeConfirmTitle}</AlertDialogTitle>
											<AlertDialogDescription>
												{WEB_STRINGS.agentKeys.revokeConfirmDescription}
											</AlertDialogDescription>
										</AlertDialogHeader>
										<AlertDialogFooter>
											<AlertDialogCancel>{WEB_STRINGS.agentKeys.cancel}</AlertDialogCancel>
											<AlertDialogAction onClick={() => revokeKeyMutation.mutate(apiKey.id)}>
												{WEB_STRINGS.agentKeys.confirmRevoke}
											</AlertDialogAction>
										</AlertDialogFooter>
									</AlertDialogContent>
								</AlertDialog>
							</div>
						))}
					</div>
				)}
			</CardContent>

			<ResponsiveOverlay
				open={createOpen}
				onOpenChange={(open) => {
					setCreateOpen(open)
					if (!open) {
						resetForm()
					}
				}}
				title={WEB_STRINGS.agentKeys.createButton}
				description={WEB_STRINGS.agentKeys.description}
				footer={
					<div className="flex w-full justify-end gap-2">
						<Button variant="outline" onClick={() => setCreateOpen(false)}>
							{WEB_STRINGS.agentKeys.cancel}
						</Button>
						<Button
							disabled={!name.trim() || createKeyMutation.isPending}
							onClick={() => void handleCreate()}
						>
							{createKeyMutation.isPending
								? WEB_STRINGS.agentKeys.creating
								: WEB_STRINGS.agentKeys.createAction}
						</Button>
					</div>
				}
			>
				<div className="flex flex-col gap-4 py-1">
					<div className="flex flex-col gap-2">
						<Label htmlFor="agent-key-name">{WEB_STRINGS.agentKeys.nameLabel}</Label>
						<Input
							id="agent-key-name"
							value={name}
							onChange={(event) => setName(event.target.value)}
							placeholder={WEB_STRINGS.agentKeys.namePlaceholder}
							maxLength={120}
						/>
					</div>

					<div className="flex flex-col gap-2">
						<Label htmlFor="agent-key-scope">{WEB_STRINGS.agentKeys.scopeLabel}</Label>
						<Select
							value={scope}
							onValueChange={(nextValue) => {
								if (nextValue === 'read_only' || nextValue === 'read_write') {
									setScope(nextValue)
								}
							}}
						>
							<SelectTrigger id="agent-key-scope" aria-label={WEB_STRINGS.agentKeys.scopeLabel}>
								<SelectValue />
							</SelectTrigger>
							<SelectContent>
								<SelectItem value="read_only">{WEB_STRINGS.agentKeys.scopeReadOnly}</SelectItem>
								<SelectItem value="read_write">{WEB_STRINGS.agentKeys.scopeReadWrite}</SelectItem>
							</SelectContent>
						</Select>
					</div>

					<div className="flex flex-col gap-2">
						<Label htmlFor="agent-key-expiry">{WEB_STRINGS.agentKeys.expiryLabel}</Label>
						<Select
							value={expiresInDays}
							onValueChange={(nextValue) => {
								if (nextValue) {
									setExpiresInDays(nextValue)
								}
							}}
						>
							<SelectTrigger id="agent-key-expiry" aria-label={WEB_STRINGS.agentKeys.expiryLabel}>
								<SelectValue />
							</SelectTrigger>
							<SelectContent>
								{EXPIRY_OPTIONS.map((option) => (
									<SelectItem key={option.value} value={option.value}>
										{option.label}
									</SelectItem>
								))}
							</SelectContent>
						</Select>
					</div>

					<div className="flex flex-col gap-2">
						<Label>{WEB_STRINGS.agentKeys.projectsLabel}</Label>
						<p className="text-xs text-muted-foreground">{WEB_STRINGS.agentKeys.projectsHint}</p>
						<div className="flex flex-col gap-2">
							{(projectsQuery.data ?? []).map((project) => {
								const checkboxId = `agent-key-project-${project.id}`
								return (
									<div key={project.id} className="flex items-center gap-2">
										<Checkbox
											id={checkboxId}
											checked={selectedProjectIds.includes(project.id)}
											onCheckedChange={(checked) => toggleProject(project.id, Boolean(checked))}
										/>
										<Label htmlFor={checkboxId}>
											<span className="truncate font-normal">{project.name}</span>
										</Label>
									</div>
								)
							})}
						</div>
					</div>
				</div>
			</ResponsiveOverlay>

			<ResponsiveOverlay
				open={revealedKey !== null}
				onOpenChange={(open) => {
					if (!open) {
						setRevealedKey(null)
						setCopied(false)
					}
				}}
				title={WEB_STRINGS.agentKeys.revealTitle}
				description={WEB_STRINGS.agentKeys.revealDescription}
				footer={
					<div className="flex w-full justify-end gap-2">
						<Button variant="outline" onClick={() => void handleCopyKey()}>
							{copied ? (
								<CheckIcon className="size-3.5" aria-hidden="true" />
							) : (
								<CopyIcon className="size-3.5" aria-hidden="true" />
							)}
							{copied ? WEB_STRINGS.agentKeys.copiedKey : WEB_STRINGS.agentKeys.copyKey}
						</Button>
						<Button
							onClick={() => {
								setRevealedKey(null)
								setCopied(false)
							}}
						>
							{WEB_STRINGS.agentKeys.done}
						</Button>
					</div>
				}
			>
				<div className="flex flex-col gap-3 py-1">
					<pre className="overflow-x-auto rounded-xl border bg-muted p-3 font-mono text-xs break-all">
						<code>{revealedKey ?? ''}</code>
					</pre>
				</div>
			</ResponsiveOverlay>
		</Card>
	)
}
