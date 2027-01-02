import { Alert, AlertDescription, AlertTitle } from '@not/ui/components/alert'
import { useTheme } from '@not/ui/components/theme-provider'
import DOMPurify from 'dompurify'
import { AlertTriangleIcon } from 'lucide-react'
import * as React from 'react'
import { WEB_STRINGS } from '../../lib/strings'

const NOT_MERMAID_LIGHT_THEME = {
	primaryColor: '#c8d3ea',
	primaryTextColor: '#0e141d',
	primaryBorderColor: '#485d87',
	lineColor: '#5c6678',
	secondaryColor: '#d6cee7',
	tertiaryColor: '#bdd8e5',
	background: '#ffffff',
	mainBkg: '#c8d3ea',
	textColor: '#0e141d',
}

const NOT_MERMAID_DARK_THEME = {
	primaryColor: '#232d45',
	primaryTextColor: '#f0f2f5',
	primaryBorderColor: '#c8d3ea',
	lineColor: '#98a6c4',
	secondaryColor: '#312941',
	tertiaryColor: '#123240',
	background: '#171c26',
	mainBkg: '#232d45',
	textColor: '#f0f2f5',
}

export function DiagramView({ code }: { code: string }) {
	const { resolvedTheme } = useTheme()
	const containerRef = React.useRef<HTMLDivElement | null>(null)
	const [errorMessage, setErrorMessage] = React.useState<string | null>(null)
	const diagramId = React.useId().replace(/[^a-zA-Z0-9_-]/g, '')

	React.useEffect(() => {
		let cancelled = false

		async function renderDiagram() {
			try {
				const mermaidModule = await import('mermaid')
				const mermaid = mermaidModule.default
				mermaid.initialize({
					startOnLoad: false,
					securityLevel: 'strict',
					theme: 'base',
					themeVariables: resolvedTheme === 'dark' ? NOT_MERMAID_DARK_THEME : NOT_MERMAID_LIGHT_THEME,
				})
				const { svg } = await mermaid.render(`not-mermaid-${diagramId}`, code)
				const sanitizedSvg = DOMPurify.sanitize(svg, { USE_PROFILES: { svg: true } })
				if (!cancelled && containerRef.current) {
					containerRef.current.innerHTML = sanitizedSvg
					setErrorMessage(null)
				}
			} catch (error) {
				if (!cancelled) {
					if (containerRef.current) {
						containerRef.current.innerHTML = ''
					}
					setErrorMessage(error instanceof Error ? error.message : WEB_STRINGS.notes.diagramErrorTitle)
				}
			}
		}

		void renderDiagram()
		return () => {
			cancelled = true
		}
	}, [code, diagramId, resolvedTheme])

	if (errorMessage) {
		return (
			<div className="my-3 flex flex-col gap-2">
				<Alert variant="destructive">
					<AlertTriangleIcon className="size-4" aria-hidden="true" />
					<AlertTitle>{WEB_STRINGS.notes.diagramErrorTitle}</AlertTitle>
					<AlertDescription>{errorMessage}</AlertDescription>
				</Alert>
				<pre className="overflow-x-auto rounded-lg border bg-muted p-3 font-mono text-xs">
					<code>{code}</code>
				</pre>
			</div>
		)
	}

	return (
		<div
			ref={containerRef}
			className="my-3 flex min-h-16 items-center justify-center overflow-x-auto rounded-xl border bg-card p-4"
		/>
	)
}
