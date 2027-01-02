import { Alert, AlertDescription, AlertTitle } from '@not/ui/components/alert'
import { useTheme } from '@not/ui/components/theme-provider'
import { AlertTriangleIcon } from 'lucide-react'
import * as React from 'react'
import { WEB_STRINGS } from '../../lib/strings'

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
					theme: resolvedTheme === 'dark' ? 'dark' : 'default',
				})
				const { svg } = await mermaid.render(`not-mermaid-${diagramId}`, code)
				if (!cancelled && containerRef.current) {
					containerRef.current.innerHTML = svg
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
