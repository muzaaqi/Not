import { Elysia } from 'elysia'
import { z } from 'zod'

const NOT_ICON_SVG = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64"><rect width="64" height="64" rx="14" fill="#3b5998"/><path d="M18 46V18h7l14 19V18h7v28h-7L25 27v19h-7z" fill="#ffffff"/></svg>`

function iconResponse(): Response {
	return new Response(NOT_ICON_SVG, {
		status: 200,
		headers: {
			'content-type': 'image/svg+xml; charset=utf-8',
			'cache-control': 'public, max-age=86400',
		},
	})
}

export const publicModule = () =>
	new Elysia()
		.get('/health', { response: z.object({ ok: z.boolean() }) }, () => ({ ok: true }))
		.get('/favicon.ico', () => iconResponse())
		.get('/favicon.svg', () => iconResponse())
		.get('/icon.svg', () => iconResponse())
