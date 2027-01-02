import { Button } from '@not/ui/components/button'
import { CheckIcon } from 'lucide-react'
import { WEB_STRINGS } from '../lib/strings'

export const CARD_COLOR_OPTIONS = ['default', 'slate', 'lavender', 'sky', 'sage', 'amber', 'rose'] as const

export type CardColorValue = 'slate' | 'lavender' | 'sky' | 'sage' | 'amber' | 'rose' | null

const COLOR_SWATCH_CLASS: Record<(typeof CARD_COLOR_OPTIONS)[number], string> = {
	default: 'bg-card border border-border text-foreground',
	slate: 'bg-tile-1 border border-border/40 text-tile-foreground',
	lavender: 'bg-tile-2 border border-border/40 text-tile-foreground',
	sky: 'bg-tile-3 border border-border/40 text-tile-foreground',
	sage: 'bg-success-soft border border-border/40 text-success-soft-foreground',
	amber: 'bg-warning-soft border border-border/40 text-warning-soft-foreground',
	rose: 'bg-rose-soft border border-border/40 text-rose-soft-foreground',
}

export function CardColorPicker({
	value,
	onChange,
	disabled = false,
	ariaLabel = WEB_STRINGS.taskDetail.colorLabel,
}: {
	value: CardColorValue
	onChange: (nextColor: CardColorValue) => void
	disabled?: boolean
	ariaLabel?: string
}) {
	const selectedKey = value ?? 'default'

	return (
		<fieldset aria-label={ariaLabel} className="flex flex-wrap items-center gap-2.5 border-0 p-0">
			{CARD_COLOR_OPTIONS.map((option) => {
				const isSelected = selectedKey === option
				const label = WEB_STRINGS.colors[option]
				return (
					<div
						key={option}
						className={
							isSelected
								? 'rounded-full ring-2 ring-primary ring-offset-2 ring-offset-popover'
								: 'rounded-full'
						}
					>
						<Button
							type="button"
							variant="ghost"
							size="icon-sm"
							disabled={disabled}
							aria-label={label}
							aria-pressed={isSelected}
							title={label}
							onClick={() => onChange(option === 'default' ? null : option)}
						>
							<span
								className={`flex size-7 items-center justify-center rounded-full ${COLOR_SWATCH_CLASS[option]}`}
							>
								{isSelected ? <CheckIcon className="size-3.5" aria-hidden="true" /> : null}
							</span>
						</Button>
					</div>
				)
			})}
		</fieldset>
	)
}
