import { Button } from '@not/ui/components/button'
import { CheckIcon, CopyIcon } from 'lucide-react'
import * as React from 'react'
import ReactMarkdown from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { WEB_STRINGS } from '../../lib/strings'
import { DiagramView } from './diagram-view'
import {
	isSafeLinkHref,
	MISSING_NOTE_LINK,
	parseNoteLinkHref,
	transformNoteUrl,
	transformWikiLinksToMarkdown,
} from './wiki-links'

function CodeBlockWithCopy({ language, code }: { language: string; code: string }) {
	const [copied, setCopied] = React.useState(false)

	async function handleCopy() {
		try {
			await navigator.clipboard.writeText(code)
			setCopied(true)
			window.setTimeout(() => setCopied(false), 1500)
		} catch {
			setCopied(false)
		}
	}

	return (
		<div className="my-3 overflow-hidden rounded-xl border bg-muted/60">
			<div className="flex items-center justify-between border-b bg-muted px-3 py-1.5">
				<span className="font-mono text-xs text-muted-foreground">{language || 'text'}</span>
				<Button variant="ghost" size="xs" onClick={() => void handleCopy()}>
					{copied ? (
						<CheckIcon className="size-3.5" aria-hidden="true" />
					) : (
						<CopyIcon className="size-3.5" aria-hidden="true" />
					)}
					{copied ? WEB_STRINGS.notes.copiedCode : WEB_STRINGS.notes.copyCode}
				</Button>
			</div>
			<pre className="overflow-x-auto p-3 font-mono text-xs leading-relaxed">
				<code>{code}</code>
			</pre>
		</div>
	)
}

export function NotMarkdownView({
	markdown,
	projectNotes,
	onSelectNote,
}: {
	markdown: string
	projectNotes: readonly { id: string; title: string }[]
	onSelectNote: (noteId: string) => void
}) {
	const transformed = React.useMemo(
		() => transformWikiLinksToMarkdown(markdown, projectNotes),
		[markdown, projectNotes],
	)

	return (
		<div className="flex flex-col gap-3 text-sm leading-relaxed">
			<ReactMarkdown
				remarkPlugins={[remarkGfm]}
				urlTransform={transformNoteUrl}
				components={{
					h1: ({ children }) => <h1 className="mt-4 text-2xl font-semibold tracking-tight">{children}</h1>,
					h2: ({ children }) => <h2 className="mt-3 text-xl font-semibold tracking-tight">{children}</h2>,
					h3: ({ children }) => <h3 className="mt-2 text-base font-semibold tracking-tight">{children}</h3>,
					p: ({ children }) => <p className="text-sm leading-relaxed">{children}</p>,
					ul: ({ children }) => <ul className="list-disc space-y-1 pl-5">{children}</ul>,
					ol: ({ children }) => <ol className="list-decimal space-y-1 pl-5">{children}</ol>,
					blockquote: ({ children }) => (
						<blockquote className="border-l-2 border-primary/40 pl-3 text-muted-foreground italic">
							{children}
						</blockquote>
					),
					table: ({ children }) => (
						<div className="my-2 overflow-x-auto rounded-lg border">
							<table className="w-full border-collapse text-left text-xs">{children}</table>
						</div>
					),
					th: ({ children }) => <th className="border-b bg-muted px-3 py-2 font-semibold">{children}</th>,
					td: ({ children }) => <td className="border-b px-3 py-2">{children}</td>,
					pre: ({ children }) => {
						if (React.isValidElement<{ className?: string; children?: React.ReactNode }>(children)) {
							const codeProps = children.props
							const rawText = String(codeProps.children ?? '').replace(/\n$/, '')
							const languageMatch = codeProps.className?.match(/language-([\w-]+)/)
							const language = languageMatch?.[1] ?? 'text'
							if (language === 'mermaid') {
								return <DiagramView code={rawText} />
							}
							return <CodeBlockWithCopy language={language} code={rawText} />
						}
						return <CodeBlockWithCopy language="text" code={String(children ?? '')} />
					},
					code: ({ children }) => (
						<code className="rounded bg-muted px-1 py-0.5 font-mono text-xs">{children}</code>
					),
					a: ({ href, children }) => {
						const targetNoteId = parseNoteLinkHref(href)
						if (targetNoteId) {
							return (
								<Button variant="link" size="xs" onClick={() => onSelectNote(targetNoteId)}>
									{children}
								</Button>
							)
						}
						if (href === MISSING_NOTE_LINK) {
							return (
								<span
									className="rounded bg-muted px-1 py-0.5 text-muted-foreground line-through"
									title={WEB_STRINGS.notes.unresolvedWikiLink}
								>
									{children}
								</span>
							)
						}
						if (!isSafeLinkHref(href)) {
							return (
								<span className="text-muted-foreground" title={WEB_STRINGS.notes.unsafeLinkBlocked}>
									{children}
								</span>
							)
						}
						return (
							<a
								href={href}
								target="_blank"
								rel="noopener noreferrer"
								className="font-medium text-primary underline underline-offset-2"
							>
								{children}
							</a>
						)
					},
				}}
			>
				{transformed}
			</ReactMarkdown>
		</div>
	)
}
