import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { WEB_STRINGS } from '../lib/strings'

export const CARD_COLOR_OPTIONS = ['default', 'slate', 'lavender', 'sky', 'sage', 'amber', 'rose'] as const

export type CardColorValue = 'slate' | 'lavender' | 'sky' | 'sage' | 'amber' | 'rose' | null

const COLOR_SWATCH_CLASS: Record<(typeof CARD_COLOR_OPTIONS)[number], string> = {
	default: 'bg-card border border-border',
	slate: 'bg-tile-1',
	lavender: 'bg-tile-2',
	sky: 'bg-tile-3',
	sage: 'bg-success-soft',
	amber: 'bg-warning-soft',
	rose: 'bg-rose-soft',
}

export function CardColorPicker({
	value,
	onChange,
	disabled = false,
}: {
	value: CardColorValue
	onChange: (nextColor: CardColorValue) => void
	disabled?: boolean
}) {
	const selectedKey = value ?? 'default'

	return (
		<ToggleGroup
			variant="outline"
			size="sm"
			value={[selectedKey]}
			disabled={disabled}
			onValueChange={(nextValues) => {
				const selected = nextValues[0]
				if (!selected) {
					return
				}
				if (selected === 'default') {
					onChange(null)
					return
				}
				if (
					selected === 'slate' ||
					selected === 'lavender' ||
					selected === 'sky' ||
					selected === 'sage' ||
					selected === 'amber' ||
					selected === 'rose'
				) {
					onChange(selected)
				}
			}}
		>
			{CARD_COLOR_OPTIONS.map((option) => (
				<ToggleGroupItem key={option} value={option} aria-label={WEB_STRINGS.colors[option]}>
					<span
						className={`inline-block size-3 shrink-0 rounded-full ${COLOR_SWATCH_CLASS[option]}`}
						aria-hidden="true"
					/>
					<span>{WEB_STRINGS.colors[option]}</span>
				</ToggleGroupItem>
			))}
		</ToggleGroup>
	)
}
