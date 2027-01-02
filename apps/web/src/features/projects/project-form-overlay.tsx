import { Alert, AlertDescription, AlertTitle } from '@not/ui/components/alert'
import { Button } from '@not/ui/components/button'
import { Input } from '@not/ui/components/input'
import { Label } from '@not/ui/components/label'
import { toast } from '@not/ui/components/sonner'
import { useQueryClient } from '@tanstack/react-query'
import { AlertTriangleIcon, RefreshCwIcon } from 'lucide-react'
import * as React from 'react'
import { CardColorPicker, type CardColorValue } from '../../components/card-color-picker'
import { ResponsiveOverlay } from '../../components/responsive-overlay'
import { ApiError, type WebProject } from '../../lib/api-client'
import { queryKeys } from '../../lib/query-keys'
import { WEB_STRINGS } from '../../lib/strings'
import { useCreateProjectMutation, useUpdateProjectMutation } from './queries'

export function ProjectFormOverlay({
	mode,
	project,
	open,
	onOpenChange,
	onCreated,
}: {
	mode: 'create' | 'edit'
	project?: WebProject
	open: boolean
	onOpenChange: (open: boolean) => void
	onCreated?: (created: WebProject) => void
}) {
	const queryClient = useQueryClient()
	const createProjectMutation = useCreateProjectMutation()
	const updateProjectMutation = useUpdateProjectMutation()

	const [name, setName] = React.useState('')
	const [icon, setIcon] = React.useState('')
	const [color, setColor] = React.useState<CardColorValue>(null)
	const [hasConflict, setHasConflict] = React.useState(false)

	const isDirty =
		mode === 'edit' && project
			? name !== project.name || icon !== (project.icon ?? '') || color !== project.color
			: name.trim().length > 0 || icon.trim().length > 0 || color !== null

	const lastSyncedKeyRef = React.useRef<string | null>(null)

	const applyProjectToDraft = React.useCallback((source: WebProject) => {
		lastSyncedKeyRef.current = `${source.id}:${source.version}`
		setName(source.name)
		setIcon(source.icon ?? '')
		setColor(source.color)
		setHasConflict(false)
	}, [])

	React.useEffect(() => {
		if (!open) {
			lastSyncedKeyRef.current = null
			setHasConflict(false)
			return
		}
		if (mode === 'create') {
			if (lastSyncedKeyRef.current !== 'create') {
				lastSyncedKeyRef.current = 'create'
				setName('')
				setIcon('')
				setColor(null)
				setHasConflict(false)
			}
			return
		}
		if (!project) {
			return
		}
		const syncKey = `${project.id}:${project.version}`
		if (lastSyncedKeyRef.current === null) {
			applyProjectToDraft(project)
			return
		}
		if (lastSyncedKeyRef.current !== syncKey) {
			if (isDirty) {
				setHasConflict(true)
			} else {
				applyProjectToDraft(project)
			}
		}
	}, [applyProjectToDraft, isDirty, mode, open, project])

	const isSubmitting = createProjectMutation.isPending || updateProjectMutation.isPending

	async function handleSubmit() {
		const trimmedName = name.trim()
		if (!trimmedName) {
			return
		}
		const normalizedIcon = icon.trim() || null

		if (mode === 'create') {
			try {
				const created = await createProjectMutation.mutateAsync({
					name: trimmedName,
					icon: normalizedIcon,
					color,
				})
				onOpenChange(false)
				onCreated?.(created)
			} catch {
				return
			}
			return
		}

		if (!project) {
			return
		}

		try {
			await updateProjectMutation.mutateAsync({
				projectId: project.id,
				expected_version: project.version,
				name: trimmedName,
				icon: normalizedIcon,
				color,
				suppressConflictToast: true,
			})
			setHasConflict(false)
			toast.success(WEB_STRINGS.projectsManage.updated)
			onOpenChange(false)
		} catch (error) {
			if (error instanceof ApiError && error.status === 409) {
				setHasConflict(true)
			}
		}
	}

	async function handleReloadLatest() {
		if (!project) {
			return
		}
		lastSyncedKeyRef.current = null
		setHasConflict(false)
		await queryClient.invalidateQueries({ queryKey: queryKeys.projects.detail(project.id) })
		await queryClient.invalidateQueries({ queryKey: queryKeys.projects.all })
	}

	const footer = (
		<div className="flex w-full justify-end gap-2">
			<Button variant="outline" onClick={() => onOpenChange(false)}>
				{WEB_STRINGS.projectsManage.cancel}
			</Button>
			<Button disabled={isSubmitting || !name.trim()} onClick={() => void handleSubmit()}>
				{isSubmitting
					? WEB_STRINGS.projectsManage.saving
					: mode === 'create'
						? WEB_STRINGS.projectsManage.createAction
						: WEB_STRINGS.projectsManage.saveAction}
			</Button>
		</div>
	)

	return (
		<ResponsiveOverlay
			open={open}
			onOpenChange={onOpenChange}
			title={
				mode === 'create' ? WEB_STRINGS.projectsManage.createTitle : WEB_STRINGS.projectsManage.editTitle
			}
			footer={footer}
		>
			<div className="flex flex-col gap-4 py-1">
				{hasConflict ? (
					<Alert variant="destructive">
						<AlertTriangleIcon className="size-4" aria-hidden="true" />
						<AlertTitle>{WEB_STRINGS.projectsManage.conflictTitle}</AlertTitle>
						<AlertDescription>
							<div className="flex flex-col gap-2">
								<span>{WEB_STRINGS.projectsManage.conflictDescription}</span>
								<div>
									<Button variant="outline" size="xs" onClick={() => void handleReloadLatest()}>
										<RefreshCwIcon className="size-3" aria-hidden="true" />
										{WEB_STRINGS.projectsManage.reloadLatest}
									</Button>
								</div>
							</div>
						</AlertDescription>
					</Alert>
				) : null}

				<div className="flex flex-col gap-2">
					<Label htmlFor="project-form-name">{WEB_STRINGS.projectsManage.nameLabel}</Label>
					<Input
						id="project-form-name"
						value={name}
						onChange={(event) => setName(event.target.value)}
						placeholder={WEB_STRINGS.projectsManage.namePlaceholder}
						maxLength={120}
					/>
				</div>

				<div className="flex flex-col gap-2">
					<Label htmlFor="project-form-icon">{WEB_STRINGS.projectsManage.iconLabel}</Label>
					<Input
						id="project-form-icon"
						value={icon}
						onChange={(event) => setIcon(event.target.value)}
						placeholder={WEB_STRINGS.projectsManage.iconPlaceholder}
						maxLength={32}
					/>
				</div>

				<div className="flex flex-col gap-2">
					<Label>{WEB_STRINGS.projectsManage.colorLabel}</Label>
					<CardColorPicker
						value={color}
						onChange={setColor}
						disabled={isSubmitting}
						ariaLabel={WEB_STRINGS.projectsManage.colorLabel}
					/>
				</div>
			</div>
		</ResponsiveOverlay>
	)
}
