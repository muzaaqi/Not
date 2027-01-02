import { ToggleGroup, ToggleGroupItem } from '@not/ui/components/toggle-group'
import { WEB_STRINGS } from '../lib/strings'

export const CARD_COLOR_OPTIONS = ['default', 'slate', 'lavender', 'sky', 'sage', 'amber', 'rose'] as const
const CARD_COLOR_KEYS = new Set<string>(CARD_COLOR_OPTIONS)

export type CardColorValue = 'slate' | 'lavender' | 'sky' | 'sage' | 'amber' | 'rose' | null

function isCardColorOption(value: string): value is (typeof CARD_COLOR_OPTIONS)[number] {
	return CARD_COLOR_KEYS.has(value)
}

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
	ariaLabel = WEB_STRINGS.taskDetail.colorLabel,
}: {
	value: CardColorValue
	onChange: (nextColor: CardColorValue) => void
	disabled?: boolean
	ariaLabel?: string
}) {
	const selectedKey = value ?? 'default'

	return (
		<ToggleGroup
			variant="outline"
			size="sm"
			aria-label={ariaLabel}
			value={[selectedKey]}
			disabled={disabled}
			onValueChange={(nextValues) => {
				const selected = nextValues[0]
				if (!selected || !isCardColorOption(selected)) {
					return
				}
				onChange(selected === 'default' ? null : selected)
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
